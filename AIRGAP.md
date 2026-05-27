# Air-Gapped Installation Guide

For environments without internet access or WinGet.
All installers are in the `packages/` directory of this repo.

**No Ollama required** — AI features connect to your internal LiteLLM server
at `https://ai-services.net/v1` instead.

---

## Package Inventory

```
packages/
  installers/
    WezTerm-setup.exe            (~40 MB)   — GPU terminal emulator
    psmux-v3.3.4-win-x64.zip    (~6 MB)    — Windows-native tmux
    PowerShell-7.6.2.msixbundle (~328 MB)  — PowerShell 7 (if not installed)
  ps-modules/
    PSReadLine/                             — Inline ghost-text engine
    PoshCodex/                             — AI completion keybind (Ctrl+Shift+O)
```

---

## Step 1 — PowerShell 7 (skip if already installed)

```powershell
# Install from the bundled package
Add-AppxPackage .\packages\installers\PowerShell-7.6.2.msixbundle
```

Or run the MSI if your environment doesn't support MSIX — download the `.msi`
variant from the same PowerShell GitHub release page.

---

## Step 2 — WezTerm

Run the installer:
```
packages\installers\WezTerm-setup.exe
```

Follow the wizard — all defaults are fine. WezTerm will be placed in
`C:\Program Files\WezTerm\`.

---

## Step 3 — psmux

Psmux ships as a ZIP — extract and place manually:

```powershell
# Extract
Expand-Archive .\packages\installers\psmux-v3.3.4-win-x64.zip -DestinationPath "$env:LOCALAPPDATA\psmux"

# Add to user PATH permanently
$current = [Environment]::GetEnvironmentVariable("PATH","User")
[Environment]::SetEnvironmentVariable("PATH", "$current;$env:LOCALAPPDATA\psmux", "User")

# Verify
psmux --version   # open a new terminal first to pick up PATH
```

> **Note:** Update `$env:LOCALAPPDATA\psmux` to the actual directory containing
> `psmux.exe` after extraction.

---

## Step 4 — PowerShell Modules (offline)

Install PSReadLine and PoshCodex from the bundled local files:

```powershell
# Install into current user modules — no internet needed
$modulesDir = "$env:USERPROFILE\Documents\PowerShell\Modules"
Copy-Item .\packages\ps-modules\PSReadLine  "$modulesDir\PSReadLine"  -Recurse -Force
Copy-Item .\packages\ps-modules\PoshCodex  "$modulesDir\PoshCodex"   -Recurse -Force

# Verify
Get-Module PSReadLine, PoshCodex -ListAvailable | Select-Object Name, Version
```

---

## Step 5 — Apply Config Files

### WezTerm config
```powershell
Copy-Item .\config\wezterm.lua "$env:USERPROFILE\.wezterm.lua" -Force
```

Open `~\.wezterm.lua` and update the psmux path to wherever you installed it:
```lua
local psmux = 'C:\\Users\\<YOU>\\AppData\\Local\\psmux\\psmux.exe'
```

### Psmux shell config
```powershell
Copy-Item .\config\tmux.conf "$env:USERPROFILE\.tmux.conf" -Force
```

Open `~\.tmux.conf` and verify the PowerShell path:
```
set-option -g default-shell "C:/Program Files/PowerShell/7/pwsh.exe"
```

### PowerShell profile
```powershell
# View your profile path
$PROFILE

# Append the warp-style section
$warpSection = Get-Content .\config\powershell_profile.ps1 -Raw
Add-Content $PROFILE "`n$warpSection"
```

---

## Step 6 — Configure AI Correction (ai-services.net/v1)

The smart error correction feature (see `PLAN-smart-correction.md`) uses your
internal LiteLLM server. No Ollama or external internet needed.

Add to your PowerShell profile (`notepad $PROFILE`):

```powershell
# Internal LiteLLM endpoint — set your API key if required
$env:AI_SERVICES_API_KEY = "your-key-here"   # omit if no auth required
```

Discover which models are available on your server:
```powershell
Invoke-RestMethod "https://ai-services.net/v1/models" | Select-Object -Expand data | Select-Object id
```

Then update the `model` field in `Invoke-ErrorCorrection` inside the profile.

---

## Dependency Summary

| Component | Source in this package | Notes |
|-----------|----------------------|-------|
| WezTerm | `packages/installers/WezTerm-setup.exe` | Run installer |
| psmux | `packages/installers/psmux-v3.3.4-win-x64.zip` | Extract + add to PATH |
| PowerShell 7 | `packages/installers/PowerShell-7.6.2.msixbundle` | Skip if installed |
| PSReadLine | `packages/ps-modules/PSReadLine/` | Copy to Modules dir |
| PoshCodex | `packages/ps-modules/PoshCodex/` | Copy to Modules dir |
| Ollama | **Not needed** | Replaced by ai-services.net/v1 |
| LLM model | **Not needed** | Hosted on your internal server |
