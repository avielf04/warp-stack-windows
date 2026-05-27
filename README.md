# Warp-Style Terminal on Windows — Usage Guide

Your terminal stack: **WezTerm** + **psmux** + **PowerShell 7** with inline ghost-text and AI completions.

---

## Starting the Terminal

Open **WezTerm** from the Start menu or taskbar.

That's it. It automatically drops you into a psmux session with PowerShell ready.

---

## Inline Ghost-Text (Always On)

As you type any command, your shell history appears as **gray ghost text** to the right of your cursor.

```
PS C:\Users\Aviel> docker                    ← you type this
                         run -it ubuntu bash  ← ghost text from history
```

| Key | Action |
|-----|--------|
| `→` (RightArrow) | Accept **one word** of the suggestion |
| `End` | Accept the **entire** suggestion |
| Keep typing | Dismiss and refine |

The suggestions come from your command history — no internet needed. The more you use the terminal, the better the suggestions get.

---

## AI Completions (On Demand)

Press **`Ctrl+Shift+O`** at any point while typing to ask the local AI to complete your command.

```
PS C:\Users\Aviel> list all running docker containers  ← natural language or partial command
                                                        ← press Ctrl+Shift+O
PS C:\Users\Aviel> list all running docker containers
docker ps --format "table {{.Names}}\t{{.Status}}"    ← AI inserts this below, press Enter to run
```

- The AI completion appears on the **next line** — it does **not** execute automatically
- Review it, then press `Enter` to run or `Ctrl+C` to discard
- Powered by **Ollama** running locally (`rishi255/posh_codex_model`, 3.8 GB)
- Ollama starts automatically in the background when you open a terminal — first completion may take a few seconds

---

## Psmux (Session & Pane Management)

Psmux works exactly like tmux. All keybinds start with `Ctrl+b`.

### Panes (splits inside one window)

| Keys | Action |
|------|--------|
| `Ctrl+b %` | Split pane **vertically** (side by side) |
| `Ctrl+b "` | Split pane **horizontally** (top and bottom) |
| `Ctrl+b Arrow` | Move focus to pane in that direction |
| `Ctrl+b x` | Close current pane |

### Windows (tabs)

| Keys | Action |
|------|--------|
| `Ctrl+b c` | New window |
| `Ctrl+b 0–9` | Switch to window by number |
| `Ctrl+b n` | Next window |
| `Ctrl+b p` | Previous window |
| `Ctrl+b ,` | Rename current window |

### Sessions (persistent workspaces)

| Command | Action |
|---------|--------|
| `Ctrl+b d` | **Detach** — close WezTerm but keep everything running |
| `psmux attach` | Re-attach from any terminal |
| `psmux ls` | List all active sessions |
| `psmux new-session -s myproject` | Start a named session |
| `psmux kill-session -t myproject` | Kill a session |

> **Tip:** Closing the WezTerm window is like unplugging your monitor — your processes keep running. Reopen WezTerm and everything is exactly where you left it.

---

## Changing the AI Completion Hotkey

The default is `Ctrl+Shift+O`. To change it, run inside a terminal:

```powershell
Enter-CompletionKeybind
```

Then press your desired key combination. The new binding is saved permanently.

---

## Troubleshooting

**Ollama is slow on first completion**
Normal — the model loads into memory on first use. Subsequent completions are fast.

**`Ctrl+Shift+O` does nothing**
Ollama may not be running. Start it manually:
```powershell
Start-Process ollama -ArgumentList 'serve' -WindowStyle Hidden
```

**WezTerm closes immediately**
Check that psmux hasn't crashed. Open a plain PowerShell window and run:
```powershell
psmux ls
```
If that errors, restart psmux by just opening WezTerm again.

**Ghost-text suggestions are irrelevant**
They're based on shell history. The more commands you run, the better they become. History is stored at:
`C:\Users\Aviel\AppData\Roaming\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt`

---

## File Locations

| File | Purpose |
|------|---------|
| `C:\Users\Aviel\.wezterm.lua` | WezTerm config (font, color scheme, psmux launch) |
| `C:\Users\Aviel\.tmux.conf` | Psmux config (sets pwsh as default shell) |
| `C:\Users\Aviel\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` | PowerShell profile (PSReadLine + PoshCodex) |
