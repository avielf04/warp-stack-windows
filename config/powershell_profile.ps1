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
