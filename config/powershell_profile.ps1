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

# --- AI error correction (inline ghost-text via ICommandPredictor) ---
# Swap endpoint/key here to point at ai-services.net/v1 later
$global:_AI = @{
    Endpoint  = 'https://api.deepseek.com/v1/chat/completions'
    ApiKeyEnv = 'DEEPSEEK_API_KEY'
    Model     = 'deepseek-chat'
}
$global:_LastCmd = @{ Text = ''; ExitCode = 0 }
$global:_LLMJob  = $null

# Compile the ICommandPredictor plugin once per session.
# SuggestionPackage is instantiated via reflection to avoid needing System.Private.CoreLib
# as a compile-time reference assembly (it has List<> in its public API).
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

# Capture the command text the moment the user presses Enter
Set-PSReadLineKeyHandler -Chord Enter -ScriptBlock {
    $line = $null; $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    $global:_LastCmd.Text = $line
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}

function prompt {
    # Save immediately — posh-git/oh-my-posh mangle $LASTEXITCODE
    $exitCode = $global:LASTEXITCODE
    $psErr    = if ($global:Error.Count -gt 0) { $global:Error[0].Exception.Message } else { '' }

    # If AICorrector was consumed (user accepted or ran a new command), revert to History
    if ([AICorrector]::Consumed) {
        [AICorrector]::Consumed = $false
        Set-PSReadLineOption -PredictionSource History
    }

    # Collect result from previous LLM job and inject into the predictor
    if ($global:_LLMJob -and $global:_LLMJob.State -in 'Completed', 'Failed') {
        $raw = Receive-Job $global:_LLMJob -ErrorAction SilentlyContinue
        Remove-Job $global:_LLMJob -Force -ErrorAction SilentlyContinue
        $global:_LLMJob = $null

        if ($raw) {
            # Only take Line 1 (the corrected command); Line 2 is the explanation
            $fix = ($raw -split "`n", 2)[0].Trim()
            if ($fix) {
                [AICorrector]::Suggestion = $fix
                Set-PSReadLineOption -PredictionSource Plugin
            }
        }
    }

    # Fire async LLM job if this command failed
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
                    @{ role='system'; content='You are a PowerShell expert on Windows. Given a failed command and its error, reply with EXACTLY one line — no markdown, no fences, no explanation: just the corrected command.' }
                    @{ role='user';   content="Command: $c`nExit code: $e`nError: $err`nDirectory: $p" }
                )
                max_tokens = 80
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
