# Plan: LLM-Powered Error Correction for PowerShell

**Status: IMPLEMENTED** — AI correction now shows as true inline PSReadLine ghost text.

When a command fails, the LLM (DeepSeek / `ai-services.net/v1`) is queried async.
The corrected command appears as PSReadLine inline ghost text on the next prompt:

---

## How It Looks

```
PS C:\repos\myapp> git pus origin main
git: 'pus' is not a git command. See 'git --help'.

PS C:\repos\myapp> git push origin main_   ← ghost text (gray), accept with End or →
```

- `End` — accept the full corrected command
- `→` (RightArrow) — accept word by word
- Start typing anything — ghost text disappears, prediction source reverts to History
- Silently skipped if LLM is unreachable or API key is absent

---

## Architecture

```
Command runs → exits with code ≠ 0
      ↓
prompt() fires (every prompt draw)
      ↓
PSReadLine Enter-intercept captured the command text
      ↓
Start-ThreadJob → POST api.deepseek.com/v1  (or ai-services.net/v1)
      ↓
NEXT prompt() fires — job result injected into AICorrector.Suggestion
      ↓
Set-PSReadLineOption -PredictionSource Plugin
      ↓
PSReadLine renders AICorrector's suggestion as inline ghost text
      ↓
User presses End/→ to accept, or types anything to dismiss
      ↓
AICorrector.OnCommandLineAccepted fires → clears Suggestion, sets Consumed=true
      ↓
Next prompt() sees Consumed=true → reverts PredictionSource to History
```

**Key constraints:**
- Never write to stdout from a background thread inside psmux/ConPTY — corrupts terminal
- Always save/restore `$LASTEXITCODE` at the very top of `prompt` (posh-git etc. mangle it)
- Use `Start-ThreadJob` (5ms startup) not `Start-Job` (500ms process spawn)
- Always `-TimeoutSec` on HTTP calls — default is 100s which would freeze the prompt
- `Add-Type` guard (`if (-not ('AICorrector' -as [type]))`) prevents re-compilation on profile reload
- Toggle `PredictionSource` between `Plugin` (AI fix ready) and `History` (normal state)
- LLM prompt asks for ONE line only (the corrected command) — cleaner ghost text

---

## Implementation (live in `Microsoft.PowerShell_profile.ps1`)

The implementation has three parts, all in the profile:

### Part 1 — ICommandPredictor C# plugin (compiled once via Add-Type)

**Key implementation note:** `SuggestionPackage` has `List<>` overloads in its public API.
Roslyn (used by Add-Type) needs `System.Private.CoreLib` to resolve those, but it's not a
proper reference assembly in the PowerShell runtime directory. Fix: use reflection to invoke
the `SuggestionPackage(string)` constructor at runtime — no transitive dependency at compile time.

```powershell
if (-not ('AICorrector' -as [type])) {
    $_smaAsm = [System.Management.Automation.Subsystem.SubsystemManager].Assembly.Location
    $_psDir  = [System.IO.Path]::GetDirectoryName($_smaAsm)
    $_colAsm = [System.IO.Path]::Combine($_psDir, 'System.Collections.dll')

    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Management.Automation.Subsystem;
using System.Management.Automation.Subsystem.Prediction;
using System.Reflection;
using System.Threading;

public sealed class AICorrector : ICommandPredictor {
    public static string Suggestion = string.Empty;
    public static bool   Consumed   = false;

    private static readonly Guid _id = new Guid("a3b1c2d4-e5f6-7890-abcd-ef1234567890");
    public Guid   Id          => _id;
    public string Name        => "AICorrector";
    public string Description => "AI fix for last failed command";

    public bool CanAcceptFeedback(PredictionClient client, PredictorFeedbackKind feedbackKind) => false;

    public SuggestionPackage GetSuggestion(PredictionClient client, PredictionContext context, CancellationToken ct) {
        var s = Suggestion;
        if (string.IsNullOrWhiteSpace(s)) return default;
        var ctor = typeof(SuggestionPackage).GetConstructor(new Type[] { typeof(string) });
        if (ctor == null) return default;
        return (SuggestionPackage)ctor.Invoke(new object[] { s });
    }

    public void OnCommandLineAccepted(PredictionClient client, IReadOnlyList<string> history) {
        Suggestion = string.Empty; Consumed = true;
    }
    public void OnCommandLineExecuted(PredictionClient client, string commandLine, bool success) { }
    public void OnSuggestionAccepted(PredictionClient client, uint session, string acceptedSuggestion) {
        Suggestion = string.Empty; Consumed = true;
    }
    public void OnSuggestionDisplayed(PredictionClient client, uint session, int countOrIndex) { }
}
'@ -ReferencedAssemblies @($_smaAsm, $_colAsm)

    [System.Management.Automation.Subsystem.SubsystemManager]::RegisterSubsystem(
        [System.Management.Automation.Subsystem.SubsystemKind]::CommandPredictor,
        [AICorrector]::new()
    )
}
```

### Part 2 — Enter-key intercept + async LLM call inside prompt()

See `config/powershell_profile.ps1` for the full `prompt` function. Key points:
- `Set-PSReadLineKeyHandler -Chord Enter` captures `$global:_LastCmd.Text` before running
- `Start-ThreadJob` fires the LLM call async; result collected on next `prompt()` call
- When result arrives: `[AICorrector]::Suggestion = $fix` + `PredictionSource Plugin`
- When user accepts/dismisses: `PredictionSource` reverts to `History`

---

## Connecting to ai-services.net/v1

To switch from DeepSeek to your internal LiteLLM server, edit this block in the profile:

```powershell
$global:_AI = @{
    Endpoint  = 'https://ai-services.net/v1/chat/completions'
    ApiKeyEnv = 'AI_SERVICES_API_KEY'   # set $env:AI_SERVICES_API_KEY or leave key blank
    Model     = 'gpt-4o-mini'           # discover: Invoke-RestMethod https://ai-services.net/v1/models
}
```

To discover available models:
```powershell
Invoke-RestMethod "https://ai-services.net/v1/models" | Select-Object -Expand data | Select-Object id
```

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
