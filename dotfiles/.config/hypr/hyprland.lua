require("hyprland.env")
require("hyprland.autostart")
require("hyprland.general")
require("hyprland.keybinds")
require("hyprland.rules")

-- Loads a module if it exists, but still surfaces errors from inside one that does
local function require_optional(name)
    local ok, err = pcall(require, name)
    if not ok and not err:find("module '" .. name .. "' not found", 1, true) then
        error(err)
    end
end

-- This chassis type's machine file (machines/desktop.lua, machines/laptop.lua), if it has one
local handle = io.popen("hostnamectl chassis")
local chassis = handle:read("*a"):gsub("%s+$", "")
handle:close()
require_optional("machines." .. chassis)

-- Settings saved from Quickshell, if there are any. They're this machine's own: not in the repo,
-- and the setup script's rsync leaves them in place
require_optional("monitors") -- Monitor layout (the display panel)
require_optional("input") -- Keyboard, mouse and touchpad (Settings › Input)
require_optional("appearance") -- Cursor and the shell's icons (Settings › Appearance)

-- Per-monitor workspaces and app placement, once the machine file has set the monitor roles
require("hyprland.workspaces").setup()
