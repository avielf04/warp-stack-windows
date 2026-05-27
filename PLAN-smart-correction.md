# Plan: LLM-Powered Error Correction for PowerShell

When a command fails, automatically send the failed command + error to the LLM
at `ai-services.net/v1` and display a corrected command above the next prompt.

---

## How It Will Look

```
PS C:\repos\myapp> git pus origin main
git: 'pus' is not a git command. See 'git --help'.

  💡 Suggestion:  git push origin main
  Why: 'pus' is a typo for 'push'

PS C:\repos\myapp> _
```

The suggestion appears above the next prompt — non-blocking, never interrupts
the current command, silently skipped if the LLM is unreachable.

---

## Architecture

```
Command runs → exits with code ≠ 0
      ↓
prompt() fires (every prompt draw)
      ↓
PSReadLine Enter-intercept already captured the command text
      ↓
Start-ThreadJob → POST ai-services.net/v1/chat/completions
      ↓
NEXT prompt() fires — job result printed above the prompt
```

**Key constraints from research:**
- Never write to stdout from a background thread inside psmux/ConPTY — corrupts terminal
- Always save/restore `$LASTEXITCODE` at the very top of `prompt` (posh-git etc. mangle it)
- Use `Start-ThreadJob` (5ms startup) not `Start-Job` (500ms process spawn)
- Always `-TimeoutSec` on HTTP calls — default is 100s which would freeze the prompt

---

## Implementation (add to `Microsoft.PowerShell_profile.ps1`)

### Part 1 — Capture the command text via PSReadLine

```powershell
# --- Smart error correction ---
$global:_LastCmd = @{ Command = ''; ExitCode = 0; Error = '' }
$global:_LLMJob  = $null

# Intercept Enter to record what command was submitted
Set-PSReadLineKeyHandler -Chord Enter -ScriptBlock {
    $line = $null; $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    $global:_LastCmd.Command = $line
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}
```

### Part 2 — The LLM call (OpenAI-compatible, works with ai-services.net/v1)

```powershell
function Invoke-ErrorCorrection {
    param([string]$Command, [int]$ExitCode, [string]$PSError, [string]$Pwd)

    $body = @{
        model    = "gpt-4o-mini"   # or whatever model name LiteLLM exposes
        messages = @(
            @{
                role    = "system"
                content = "You are a PowerShell expert on Windows. When given a failed command and its error, respond with EXACTLY two lines: Line 1: the corrected command only. Line 2: one short sentence explaining what was wrong. No markdown, no code fences."
            }
            @{
                role    = "user"
                content = "Failed command: $Command`nExit code: $ExitCode`nError: $PSError`nDirectory: $Pwd"
            }
        )
        max_tokens = 120
    } | ConvertTo-Json -Depth 4

    $response = Invoke-RestMethod `
        -Uri    "https://ai-services.net/v1/chat/completions" `
        -Method Post `
        -Headers     @{ Authorization = "Bearer $env:AI_SERVICES_API_KEY" } `
        -ContentType "application/json" `
        -Body        $body `
        -TimeoutSec  10

    return $response.choices[0].message.content.Trim()
}
```

> **Note:** If `ai-services.net` is on your internal network with no auth required, remove the
> `Authorization` header. If it needs a key, add to your profile:
> `$env:AI_SERVICES_API_KEY = "your-key-here"`

### Part 3 — The prompt override (two-phase async display)

```powershell
function prompt {
    # Save FIRST — oh-my-posh / posh-git mangle $LASTEXITCODE
    $exitCode = $global:LASTEXITCODE
    $psError  = if ($global:Error.Count -gt 0) { $global:Error[0].Exception.Message } else { '' }

    # Phase A: print result of the PREVIOUS command's LLM job
    if ($global:_LLMJob -and $global:_LLMJob.State -in 'Completed', 'Failed') {
        $suggestion = Receive-Job $global:_LLMJob -ErrorAction SilentlyContinue
        Remove-Job  $global:_LLMJob -Force
        $global:_LLMJob = $null

        if ($suggestion) {
            $lines = $suggestion -split "`n", 2
            Write-Host ""
            Write-Host "  💡 Suggestion: " -ForegroundColor Cyan -NoNewline
            Write-Host $lines[0].Trim()    -ForegroundColor Yellow
            if ($lines.Count -gt 1) {
                Write-Host "  Why: $($lines[1].Trim())" -ForegroundColor DarkGray
            }
            Write-Host ""
        }
    }

    # Phase B: if THIS command failed, fire a new LLM job
    if ($exitCode -ne 0 -and $global:_LastCmd.Command -ne '') {
        $cmd = $global:_LastCmd.Command
        $err = $psError
        $pwd = $PWD.Path

        $global:_LLMJob = Start-ThreadJob -ScriptBlock {
            param($c, $e, $err, $p)
            # Import the function into the thread's scope
            . ([scriptblock]::Create((Get-Content Function:\Invoke-ErrorCorrection | Out-String)))
            Invoke-ErrorCorrection -Command $c -ExitCode $e -PSError $err -Pwd $p
        } -ArgumentList $cmd, $exitCode, $err, $pwd
    }

    # Restore so the rest of the prompt sees the real exit code
    $global:LASTEXITCODE = $exitCode
    "PS $($PWD.Path)> "
}
```

---

## Connecting to ai-services.net/v1

Since LiteLLM exposes an OpenAI-compatible API, the only things to configure are:

| Setting | Value |
|---------|-------|
| Base URL | `https://ai-services.net/v1` |
| Auth header | `Authorization: Bearer <key>` (or none if internal network) |
| Model name | Whatever name LiteLLM exposes (e.g. `gpt-4o-mini`, `llama3`, etc.) |

To discover available models on your LiteLLM server:
```powershell
Invoke-RestMethod "https://ai-services.net/v1/models" | Select-Object -Expand data | Select-Object id
```

Update the `model` field in `Invoke-ErrorCorrection` to match.

---

## On-Demand Trigger (Optional)

Add this keybind so you can re-trigger the suggestion manually (`Ctrl+X, Ctrl+F`):

```powershell
Set-PSReadLineKeyHandler -Chord "Ctrl+x,Ctrl+f" -ScriptBlock {
    if ($global:_LastCmd.Command -ne '') {
        $suggestion = Invoke-ErrorCorrection `
            -Command  $global:_LastCmd.Command `
            -ExitCode $global:_LastCmd.ExitCode `
            -PSError  ($global:Error[0]?.Exception?.Message ?? '') `
            -Pwd      $PWD.Path
        if ($suggestion) {
            [Microsoft.PowerShell.PSConsoleReadLine]::RevertLine()
            [Microsoft.PowerShell.PSConsoleReadLine]::Insert($suggestion.Split("`n")[0].Trim())
        }
    }
}
```

This inserts the corrected command directly into the line buffer — press `Enter` to run.

---

## Files to Change

| File | Change |
|------|--------|
| `config/powershell_profile.ps1` | Add all three parts above after the PSReadLine section |
| `~\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` | Same — the live profile |

---

## What Was Ruled Out (from research)

| Approach | Why not |
|----------|---------|
| `CommandValidationHandler` | Fires before execution, not after — wrong timing |
| `Register-EngineEvent` | Less predictable inside psmux/ConPTY PTY layer |
| `Start-Job` | Spawns a new process (~500ms), too slow for prompt use |
| Runspaces directly | More code, same result as Start-ThreadJob |
| Write-Host from thread | Corrupts ConPTY terminal buffer in psmux |
| `thefuck` (Python) | Most rules are bash-oriented, friction on Windows |
| `pay-respects` | Pre-built rules engine, AI module not configurable to custom endpoint |
