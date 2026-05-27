# Warp-Style Terminal Stack — Full Knowledge Base

## Status: FULLY WORKING ✅

Screenshot evidence: WezTerm opens cleanly → psmux status bar visible → `[1] 0:pwsh*` in status bar → `PS C:\Users\Aviel>` prompt → no error dialogs.

---

## Repository

```
C:\Users\Aviel\psmux_warpCopy_terminal_suggestions\
```

Git initialized. Two commits:
```
8272a07  Initial commit: Warp-style terminal stack for Windows
a1ad857  Add air-gapped packages, smart correction plan, and install guides
```

Distributable ZIP (includes all offline installers):
```
C:\Users\Aviel\warp-stack-windows-full.zip   (371.9 MB)
```

---

## Architecture

```
WezTerm (GPU terminal)
  └─ psmux.exe  [owns the ConPTY — critical]
       └─ pwsh.exe (7.6.0-rc.1 preview)
            └─ profile.ps1 loads
                 └─ PSReadLine: History InlineView ghost-text ✅
                 └─ PoshCodex: Ctrl+Shift+O AI completion (Ollama, local) ✅
                 └─ [PLANNED] Smart error correction → ai-services.net/v1
```

---

## What's Installed

| Component | Version | Location |
|-----------|---------|----------|
| WezTerm | 20240203 | `C:\Program Files\WezTerm\wezterm.exe` |
| psmux | 3.3.4 | `C:\Users\Aviel\AppData\Local\Microsoft\WinGet\Packages\marlocarlo.psmux_Microsoft.Winget.Source_8wekyb3d8bbwe\psmux.exe` |
| PowerShell | 7.6.0-rc.1 | `C:\Program Files\PowerShell\7-preview\pwsh.exe` |
| PSReadLine | 2.4.5 | Built-in to PowerShell 7 |
| PoshCodex | 1.0.8 | `C:\Users\Aviel\Documents\PowerShell\Modules\PoshCodex\1.0.8\` |
| Ollama | 0.24.0 | `C:\Users\Aviel\AppData\Local\Programs\Ollama\ollama.exe` |
| posh_codex_model | latest (3.8 GB) | Ollama model store |

---

## Repo File Structure

```
psmux_warpCopy_terminal_suggestions/
  README.md                    ← end-user usage guide (keybinds, features)
  INSTALL.md                   ← standard install guide (internet-connected)
  AIRGAP.md                    ← offline install guide (no winget/internet)
  HANDOFF.md                   ← this file — full technical knowledge base
  PLAN-smart-correction.md     ← architecture + ready-to-paste code for LLM error correction
  .gitignore
  config/
    wezterm.lua                ← copy to ~/.wezterm.lua
    tmux.conf                  ← copy to ~/.tmux.conf
    powershell_profile.ps1     ← append to $PROFILE
  packages/
    installers/
      WezTerm-setup.exe        (40 MB)
      psmux-v3.3.4-win-x64.zip (6 MB)
      PowerShell-7.6.2.msixbundle (328 MB)
    ps-modules/
      PSReadLine/2.4.5/        ← offline PowerShell module
      PoshCodex/1.0.8/         ← offline PowerShell module
```

---

## Config Files

### `C:\Users\Aviel\.wezterm.lua`
```lua
local wezterm = require 'wezterm'
local config = wezterm.config_builder()

local psmux = 'C:\\Users\\Aviel\\AppData\\Local\\Microsoft\\WinGet\\Packages\\marlocarlo.psmux_Microsoft.Winget.Source_8wekyb3d8bbwe\\psmux.exe'
config.default_prog = { psmux }
config.exit_behavior = 'Close'

config.font = wezterm.font('JetBrains Mono', { weight = 'Regular' })
config.font_size = 12.0
config.color_scheme = 'Tokyo Night'
config.window_background_opacity = 0.97
config.enable_tab_bar = false
config.front_end = 'WebGpu'

return config
```

**Critical:** `default_prog` must be psmux directly — NOT via `pwsh -Command psmux`. See root cause section.

### `C:\Users\Aviel\.tmux.conf`
```
set-option -g default-shell "C:/Program Files/PowerShell/7-preview/pwsh.exe"
```

Sets the shell psmux spawns inside sessions. Without this, psmux uses cmd.exe.

### `C:\Users\Aviel\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`
```powershell
$env:EDITOR="nvim"
Invoke-Expression (& { (zoxide init powershell | Out-String) })

function hermes {
    docker exec -it hermes /opt/hermes/.venv/bin/hermes $args
}

# --- Warp-style inline ghost-text suggestions ---
Import-Module PSReadLine
Import-Module PoshCodex

Set-PSReadLineOption -PredictionSource History
Set-PSReadLineOption -PredictionViewStyle InlineView
Set-PSReadLineKeyHandler -Chord "RightArrow" -Function ForwardWord
Set-PSReadLineKeyHandler -Chord "End" -Function AcceptSuggestion
```

**Note:** `PredictionSource` must be `History`, NOT `Plugin`. PoshCodex is not a PSReadLine IPredictor — it only binds a hotkey (`Ctrl+Shift+O`).

---

## Root Cause of "exit code 1" Error (Solved)

**Symptom:** Every attempt to launch psmux from inside a PowerShell profile caused:
> ⚠️ Process "pwsh.exe" in domain "local" didn't exit cleanly. Exited with code 1.

**Root cause discovered via stderr capture:**
```
psmux: The handle is invalid. (os error 6)
```

Windows error 6 = `ERROR_INVALID_HANDLE`. Psmux needs to own the ConPTY handles (raw stdin/stdout/stderr). When launched as a child of PowerShell, it inherits file descriptors already wrapped by pwsh — not the raw terminal handles it needs.

**Failed approaches (do not retry):**
- `config.default_prog = { 'pwsh.exe', '-NoExit', '-Command', 'psmux attach || psmux' }` → exit code 1
- `config.default_prog = { 'pwsh.exe', '-Command', psmux_path }` → same invalid handle error
- Adding `& $psmux` to the PowerShell profile (auto-launch) → same invalid handle error
- `exit 0` after `& $psmux` in profile → still code 1 because psmux crashes before `exit 0` runs

**Working fix:** Run psmux directly as `default_prog`. WezTerm gives psmux the raw ConPTY handles. Psmux then spawns pwsh.exe as its child (configured via `.tmux.conf`), which loads the profile normally with `$env:TMUX` set.

---

## How Features Work

### Inline ghost-text (history-based, always on)
- Powered by PSReadLine `PredictionSource History` + `InlineView`
- As you type, previous commands appear as gray ghost text
- `→` (RightArrow) accepts one word at a time
- `End` accepts the entire suggestion
- No internet/AI required — uses shell history only
- **Note:** Only renders on real keystrokes from the user — `psmux send-keys` bypasses PSReadLine rendering, so screenshots via automation won't show ghost text

### AI completions (on-demand, Ollama — local machine only)
- Powered by PoshCodex + Ollama + `rishi255/posh_codex_model` (3.8 GB, CodeLlama-based)
- Press `Ctrl+Shift+O` to send current line to Ollama
- AI-generated completion is inserted below the cursor (does NOT auto-execute)
- Ollama starts automatically when PoshCodex is imported
- Ollama endpoint: `http://localhost:11434`
- Model: `rishi255/posh_codex_model:latest`
- **Not available in air-gapped environment** — replaced by `ai-services.net/v1` plan below

### psmux session management (tmux-compatible keybinds)
- `Ctrl+b %` — split pane vertically
- `Ctrl+b "` — split pane horizontally
- `Ctrl+b d` — detach session (session stays alive in background)
- `Ctrl+b c` — new window
- `Ctrl+b [0-9]` — switch to window by number
- Run `psmux ls` to list sessions; `psmux attach` to reattach after detach

---

## Smart Error Correction — IMPLEMENTED ✅

See `PLAN-smart-correction.md` for full details.

### What it does
When a command fails (exit code ≠ 0), the LLM is queried asynchronously.
On the NEXT prompt the corrected command appears as **inline PSReadLine ghost text**:

```
PS C:\repos\myapp> git pus origin main
git: 'pus' is not a git command.

PS C:\repos\myapp> git push origin main_   ← gray ghost text; End to accept
```

### Architecture
- `AICorrector : ICommandPredictor` — C# class compiled once via `Add-Type`, registered with `SubsystemManager`
- `prompt()` override — saves `$LASTEXITCODE` first, collects LLM job result, sets `[AICorrector]::Suggestion`
- PSReadLine `Enter` key intercept — captures the command text before execution
- `Start-ThreadJob` — fires the LLM call async (5ms overhead, non-blocking)
- `PredictionSource Plugin` when AI fix ready; reverts to `History` after acceptance/dismissal
- **Never calls `Write-Host` from a thread** — corrupts ConPTY

### LLM Endpoint (current: DeepSeek)
- **URL:** `https://api.deepseek.com/v1/chat/completions`
- **Model:** `deepseek-chat`
- **Key env var:** `DEEPSEEK_API_KEY`
- **To switch to air-gapped:** update `$global:_AI` to `ai-services.net/v1` — one line change

### What was ruled out
| Approach | Why not |
|----------|---------|
| `Write-Host fix>` above prompt | Replaced — inline ghost text is the Warp-style experience |
| `CommandValidationHandler` | Fires before execution, not after |
| `Register-EngineEvent` | Unpredictable inside psmux ConPTY |
| `Start-Job` | Spawns a process (~500ms), too slow |
| `thefuck` (Python) | Rules are bash-oriented, friction on Windows |
| `pay-respects` | Pre-built rules, AI module not configurable to custom endpoint |

---

## Air-Gapped Environment

See `AIRGAP.md` for the full offline install guide.

**Key differences from standard install:**
- No Ollama needed — AI provided by `ai-services.net/v1` (internal LiteLLM)
- All installers bundled in `packages/installers/`
- PowerShell modules bundled in `packages/ps-modules/`
- psmux installs by extracting ZIP + adding to PATH manually (no winget)

**Offline install steps (summary):**
```powershell
# 1. PowerShell 7 (if needed)
Add-AppxPackage .\packages\installers\PowerShell-7.6.2.msixbundle

# 2. WezTerm
.\packages\installers\WezTerm-setup.exe

# 3. psmux
Expand-Archive .\packages\installers\psmux-v3.3.4-win-x64.zip -DestinationPath "$env:LOCALAPPDATA\psmux"
# Add $env:LOCALAPPDATA\psmux to user PATH

# 4. PS modules
Copy-Item .\packages\ps-modules\PSReadLine "$env:USERPROFILE\Documents\PowerShell\Modules\PSReadLine" -Recurse -Force
Copy-Item .\packages\ps-modules\PoshCodex  "$env:USERPROFILE\Documents\PowerShell\Modules\PoshCodex"  -Recurse -Force

# 5. Config files (update paths inside each file to match your username)
Copy-Item .\config\wezterm.lua "$env:USERPROFILE\.wezterm.lua" -Force
Copy-Item .\config\tmux.conf   "$env:USERPROFILE\.tmux.conf"   -Force
Add-Content $PROFILE (Get-Content .\config\powershell_profile.ps1 -Raw)
```

---

## Environment Variables Set by Psmux (Inside Sessions)

```
TMUX=/tmp/psmux-<pid>/default,<n>,0   ← key: used to detect "inside psmux"
TMUX_PANE=%1
PSMUX_SESSION=<name>
PSMUX_TARGET_SESSION=<name>
```

---

## Known Remaining Items

### Smart error correction — DONE (ICommandPredictor inline ghost text)
Implemented in the live profile and `config/powershell_profile.ps1`.
- Uses `Add-Type` to compile `AICorrector : ICommandPredictor` in C# (compiled once per session)
- Registered with `SubsystemManager.RegisterSubsystem`
- Failed command → async DeepSeek call → fix appears as inline PSReadLine ghost text
- `End` / `→` to accept; typing anything dismisses it
- `PredictionSource` toggles `Plugin` ↔ `History` automatically
- To switch to `ai-services.net/v1`: update `$global:_AI` block in profile (see `PLAN-smart-correction.md`)

### JetBrains Mono font
WezTerm config references JetBrains Mono. If not installed, WezTerm falls back silently.
Install: `winget install DEVCOM.JetBrainsMonoNerdFont`

### WezTerm version is Feb 2024
Nightly has many fixes: `winget install wez.wezterm.nightly`

### PoshCodex AI key binding
Default is `Ctrl+Shift+O`. To change: run `Enter-CompletionKeybind` inside a psmux shell.

### PoshCodex in air-gapped env
PoshCodex uses Ollama locally. In air-gapped environments it will warn on startup.
Either suppress the warning or replace PoshCodex with a custom function that calls `ai-services.net/v1` directly (the `Invoke-ErrorCorrection` function in `PLAN-smart-correction.md` can be adapted for this).

---

## Verification Results

```
WezTerm opens without error:          ✅
psmux process running:                ✅  (confirmed via Get-Process)
psmux status bar visible:             ✅  [1] 0:pwsh* in status bar
PowerShell prompt in session:         ✅  PS C:\Users\Aviel>
$env:TMUX set inside session:         ✅  /tmp/psmux-.../default,...
PredictionSource inside session:      ✅  History
PredictionViewStyle inside session:   ✅  InlineView
PSReadLine version:                   ✅  2.4.5
PoshCodex loaded:                     ✅  1.0.8
Ollama model installed:               ✅  rishi255/posh_codex_model 3.8 GB
Git repo initialized:                 ✅  multiple commits on feature/ai-error-correction
Offline packages bundled:             ✅  WezTerm + psmux + PS7 + PS modules
Full ZIP created:                     ✅  371.9 MB at C:\Users\Aviel\warp-stack-windows-full.zip
AICorrector ICommandPredictor:        ✅  compiles, registers, injects ghost text
AI correction (DeepSeek) tested:      ✅
  git pus origin main     → git push origin main
  ls C:\Nonexistent\Folder → ls C:\
  npm install expresss    → npm install express
  docker run -v /badpath  → windows-corrected path suggestion
```
