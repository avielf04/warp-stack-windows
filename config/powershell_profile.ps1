$env:EDITOR="nvim"
Invoke-Expression (& { (zoxide init powershell | Out-String) })

function hermes {
    docker exec -it hermes /opt/hermes/.venv/bin/hermes $args
}

# --- Warp-style inline ghost-text suggestions ---
Import-Module PSReadLine
Import-Module PoshCodex

# History inline ghost-text (Warp-style; works without AI)
Set-PSReadLineOption -PredictionSource History
Set-PSReadLineOption -PredictionViewStyle InlineView
Set-PSReadLineKeyHandler -Chord "RightArrow" -Function ForwardWord
Set-PSReadLineKeyHandler -Chord "End" -Function AcceptSuggestion

# --- AI error correction ---
# Swap endpoint/key here to point at ai-services.net/v1 later
$global:_AI = @{
    Endpoint = 'https://api.deepseek.com/v1/chat/completions'
    ApiKeyEnv = 'DEEPSEEK_API_KEY'
    Model     = 'deepseek-chat'
}
$global:_LastCmd = @{ Text = ''; ExitCode = 0 }
$global:_LLMJob  = $null

# Capture the command text the moment the user presses Enter
Set-PSReadLineKeyHandler -Chord Enter -ScriptBlock {
    $line = $null; $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    $global:_LastCmd.Text = $line
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}

function Invoke-AICorrection {
    param([string]$Command, [int]$ExitCode, [string]$PSError, [string]$Pwd)

    $key = [System.Environment]::GetEnvironmentVariable($global:_AI.ApiKeyEnv)
    if (-not $key) { return $null }

    $body = @{
        model    = $global:_AI.Model
        messages = @(
            @{
                role    = 'system'
                content = 'You are a PowerShell expert on Windows. Given a failed command and its error, reply with EXACTLY two lines — no markdown, no fences: Line 1: the corrected command. Line 2: one short sentence explaining the fix.'
            }
            @{
                role    = 'user'
                content = "Command: $Command`nExit code: $ExitCode`nError: $PSError`nDirectory: $Pwd"
            }
        )
        max_tokens = 120
        stream     = $false
    } | ConvertTo-Json -Depth 4

    try {
        $r = Invoke-RestMethod `
            -Uri         $global:_AI.Endpoint `
            -Method      Post `
            -Headers     @{ Authorization = "Bearer $key" } `
            -ContentType 'application/json' `
            -Body        $body `
            -TimeoutSec  8
        return $r.choices[0].message.content.Trim()
    } catch { return $null }
}

function prompt {
    # Save immediately — posh-git/oh-my-posh mangle $LASTEXITCODE
    $exitCode = $global:LASTEXITCODE
    $psErr    = if ($global:Error.Count -gt 0) { $global:Error[0].Exception.Message } else { '' }

    # Print suggestion from the PREVIOUS command's job (safe — main thread only)
    if ($global:_LLMJob -and $global:_LLMJob.State -in 'Completed', 'Failed') {
        $suggestion = Receive-Job $global:_LLMJob -ErrorAction SilentlyContinue
        Remove-Job  $global:_LLMJob -Force -ErrorAction SilentlyContinue
        $global:_LLMJob = $null
        if ($suggestion) {
            $lines = $suggestion -split "`n", 2
            Write-Host ""
            Write-Host "  fix> " -ForegroundColor Cyan -NoNewline
            Write-Host $lines[0].Trim() -ForegroundColor Yellow
            if ($lines.Count -gt 1) {
                Write-Host "  why: $($lines[1].Trim())" -ForegroundColor DarkGray
            }
            Write-Host ""
        }
    }

    # Fire async job if this command failed
    if ($exitCode -ne 0 -and $global:_LastCmd.Text -ne '') {
        $cmd = $global:_LastCmd.Text
        $err = $psErr
        $pwd = $PWD.Path
        $ai  = $global:_AI

        $global:_LLMJob = Start-ThreadJob -ScriptBlock {
            param($c, $e, $err, $p, $ai)
            $key = [System.Environment]::GetEnvironmentVariable($ai.ApiKeyEnv)
            if (-not $key) { return $null }
            $body = @{
                model    = $ai.Model
                messages = @(
                    @{ role='system'; content='You are a PowerShell expert on Windows. Given a failed command and its error, reply with EXACTLY two lines — no markdown, no fences: Line 1: the corrected command. Line 2: one short sentence explaining the fix.' }
                    @{ role='user';   content="Command: $c`nExit code: $e`nError: $err`nDirectory: $p" }
                )
                max_tokens = 120
                stream     = $false
            } | ConvertTo-Json -Depth 4
            try {
                $r = Invoke-RestMethod -Uri $ai.Endpoint -Method Post `
                    -Headers @{ Authorization="Bearer $key" } `
                    -ContentType 'application/json' -Body $body -TimeoutSec 8
                return $r.choices[0].message.content.Trim()
            } catch { return $null }
        } -ArgumentList $cmd, $exitCode, $err, $pwd, $ai
    }

    $global:LASTEXITCODE = $exitCode
    "PS $($PWD.Path)> "
}
