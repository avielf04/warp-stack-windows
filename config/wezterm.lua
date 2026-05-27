local wezterm = require 'wezterm'
local config = wezterm.config_builder()

-- Run psmux directly so it owns the terminal (running it via pwsh causes invalid handle errors)
local psmux = 'C:\\Users\\Aviel\\AppData\\Local\\Microsoft\\WinGet\\Packages\\marlocarlo.psmux_Microsoft.Winget.Source_8wekyb3d8bbwe\\psmux.exe'
config.default_prog = { psmux }
config.exit_behavior = 'Close'

-- Visual tweaks for comfort
config.font = wezterm.font('JetBrains Mono', { weight = 'Regular' })
config.font_size = 12.0
config.color_scheme = 'Tokyo Night'
config.window_background_opacity = 0.97
config.enable_tab_bar = false

-- GPU rendering
config.front_end = 'WebGpu'

return config
