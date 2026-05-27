# Warp-Style Terminal Stack — Full Knowledge Base

## Status: FULLY WORKING ✅

Screenshot evidence: WezTerm opens cleanly → psmux status bar visible → `[1] 0:pwsh*` in status bar → `PS C:\Users\Aviel>` prompt → no error dialogs.

---

## Architecture

```
WezTerm (GPU terminal)
  └─ psmux.exe  [owns the ConPTY — critical]
       └─ pwsh.exe (7.6.0-rc.1 preview)
            └─ profile.ps1 loads
                 └─ PSReadLine: History InlineView ghost-text ✅
                 └─ PoshCodex: Ctrl+Shift+O AI completion (Ollama) ✅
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

**Critical:** `default_prog` must be psmux directly — NOT via `pwsh -Command psmux`. See root cause section below.

### `C:\Users\Aviel\.tmux.conf`
```
set-option -g default-shell "C:/Program Files/PowerShell/7-preview/pwsh.exe"
```

Sets the shell psmux spawns inside sessions. Without this, psmux uses cmd.exe.

### `C:\Users\Aviel\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`
Full content (relevant additions at the bottom):
```powershell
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
```

**Note:** `PredictionSource` must be `History`, NOT `Plugin`. PoshCodex is not a PSReadLine IPredictor plugin — it works via a keybinding only.

---

## Root Cause of "exit code 1" Error (Solved)

**Symptom:** Every attempt to launch psmux from inside a PowerShell profile caused WezTerm to show:
> ⚠️ Process "pwsh.exe" in domain "local" didn't exit cleanly. Exited with code 1.

**Root cause discovered via stderr capture:**
```
psmux: The handle is invalid. (os error 6)
```

Windows error 6 = `ERROR_INVALID_HANDLE`. Psmux is a terminal multiplexer that needs to own the ConPTY handles (stdin/stdout/stderr as raw terminal). When launched as a child process of PowerShell, it inherits file descriptors that are already wrapped by pwsh — not the raw terminal handles it needs.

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

### AI completions (on-demand, Ollama)
- Powered by PoshCodex + Ollama + `rishi255/posh_codex_model` (3.8 GB, CodeLlama-based)
- Press `Ctrl+Shift+O` to send current line to Ollama
- AI-generated completion is inserted below the cursor (does NOT auto-execute)
- Ollama starts automatically when PoshCodex is imported (runs as a background process)
- Ollama endpoint: `http://localhost:11434`
- Model: `rishi255/posh_codex_model:latest`

### psmux session management (tmux-compatible keybinds)
- `Ctrl+b %` — split pane vertically
- `Ctrl+b "` — split pane horizontally
- `Ctrl+b d` — detach session (session stays alive)
- `Ctrl+b c` — new window
- `Ctrl+b [0-9]` — switch to window by number
- Run `psmux ls` to list sessions; `psmux attach` to reattach after detach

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

### JetBrains Mono font
WezTerm config references JetBrains Mono. If not installed, WezTerm falls back silently.
Install: `winget install DEVCOM.JetBrainsMonoNerdFont`

### WezTerm version is Feb 2024
The stable release is old. Nightly has many fixes:
`winget install wez.wezterm.nightly`

### PoshCodex AI key binding
The key `Ctrl+Shift+O` was auto-set as default. To change it, run `Enter-CompletionKeybind` inside a psmux shell and press your desired key combo.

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
```
