# Installation & Configuration Guide

This guide sets up the full Warp-style terminal stack on Windows from scratch.
Estimated time: ~10 minutes + model download (~3.8 GB).

---

## Prerequisites

- Windows 10/11
- PowerShell 7+ (`winget install Microsoft.PowerShell`)
- [WinGet](https://aka.ms/getwinget) (built into Windows 11)

---

## Step 1 — Install Core Tools

Open any terminal and run:

```powershell
winget install wez.wezterm          --accept-source-agreements --accept-package-agreements
winget install marlocarlo.psmux     --accept-source-agreements --accept-package-agreements
winget install Ollama.Ollama        --accept-source-agreements --accept-package-agreements
```

Install the PowerShell module:

```powershell
Install-Module -Name PoshCodex -Scope CurrentUser -Force
```

---

## Step 2 — Pull the AI Model

This downloads the 3.8 GB CodeLlama-based model used for `Ctrl+Shift+O` completions:

```powershell
ollama pull rishi255/posh_codex_model
```

---

## Step 3 — Apply Config Files

### WezTerm config
Copy `config\wezterm.lua` to `~\.wezterm.lua`:

```powershell
Copy-Item config\wezterm.lua "$env:USERPROFILE\.wezterm.lua"
```

> **Important:** Open the file and replace `C:\\Users\\Aviel\\` with your own username path.
> Find the line with `marlocarlo.psmux` and update it to match your actual WinGet packages path:
> `C:\Users\<YOU>\AppData\Local\Microsoft\WinGet\Packages\marlocarlo.psmux_...\psmux.exe`

### Psmux shell config
Copy `config\tmux.conf` to `~\.tmux.conf`:

```powershell
Copy-Item config\tmux.conf "$env:USERPROFILE\.tmux.conf"
```

> Open the file and verify the PowerShell path matches your install:
> `C:/Program Files/PowerShell/7/pwsh.exe` (stable) or `7-preview/pwsh.exe` (preview).

### PowerShell profile
Append `config\powershell_profile.ps1` to your existing profile:

```powershell
# View your current profile path
$PROFILE

# Append the warp-style section (safe — won't overwrite existing content)
$content = Get-Content config\powershell_profile.ps1 -Raw
Add-Content $PROFILE "`n$content"
```

Or open `$PROFILE` in an editor and manually paste the section marked
`# --- Warp-style inline ghost-text suggestions ---` from `config\powershell_profile.ps1`.

---

## Step 4 — Verify the Install

Find your psmux path:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\marlocarlo.psmux*" -Filter psmux.exe -Recurse | Select-Object FullName
```

Then open WezTerm. You should see:
- Title bar: `psmux.exe`
- Status bar at bottom: `[1] 0:pwsh*`
- Prompt: `PS C:\Users\<you>>`
- No error dialogs

---

## Step 5 — Test Features

**History ghost-text:** Type any partial command you've run before (e.g. `doc`) and a gray suggestion appears. Press `→` to accept word by word, `End` to accept all.

**AI completion:** Type any command or describe what you want in plain English, then press `Ctrl+Shift+O`. The AI inserts a suggestion on the next line. Press `Enter` to run it.

---

## Troubleshooting

| Problem | Fix |
|---------|-----|
| WezTerm shows "exit code 1" | psmux path in `.wezterm.lua` is wrong — update it to your username |
| No ghost text | Run `. $PROFILE` to reload, then check `(Get-PSReadLineOption).PredictionSource` is `History` |
| `Ctrl+Shift+O` does nothing | Run `Start-Process ollama -ArgumentList 'serve' -WindowStyle Hidden` |
| psmux uses cmd.exe not PowerShell | Check `~\.tmux.conf` has the correct `default-shell` path |
