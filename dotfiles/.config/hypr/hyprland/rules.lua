local workspaces = require("hyprland.workspaces")

-------------------------------------------------------
-- Window rules
-------------------------------------------------------

-- Firefox, Steam and Discord don't take focus, either when a window opens or when one asks for
-- attention
for _, class in ipairs({ "firefox", "steam", "discord" }) do
    hl.window_rule({
        match = { class = class },
        no_initial_focus = true,
        focus_on_activate = false
    })
end

-- Firefox's private windows are hidden from screen shares
hl.window_rule({
    match = {
        class = "firefox",
        -- Rules match the whole title: "… — Mozilla Firefox Private Browsing"
        title = ".*[Pp]rivate [Bb]rowsing.*"
    },
    no_screen_share = true
})

-- Browser modals
local modal_titles = {
    "[Ss]ave [Ii]mage",
    "[Ss]ave [Aa]s",
    "[Ss]ave [Tt]o",
    "[Ff]ile [Uu]pload",
}

for _, modal_title in ipairs(modal_titles) do
    local match = {
        class = "xdg-desktop-portal-gtk",
        title = ".*" .. modal_title .. ".*"
    }

    hl.window_rule({
        match = match,
        float = true,
        center = true,
        size = { "monitor_w*0.5", "monitor_h*0.5" }
    })
end

-- Steam's floating windows (the updater, dialogs) are centred on the screen they open on; left
-- alone they place themselves on XWayland's whole desktop, i.e. across both screens. Its menus
-- are untitled windows and stay where Steam puts them.
hl.window_rule({
    match = {
        class = "steam",
        initial_title = ".+"
    },
    center = true
})

hl.window_rule({
    match = {
        initial_class = "steam",
        initial_title = "negative:^([Ss]team|steamapp.*|steam_app.*)$"
    },
    float = true
})

-- Steam games
hl.window_rule({
    match = { initial_class = "^(steam_app_.*)" },
    workspace = "name:games silent",
    content = "game", -- Enables the "game" auto modes for vrr, direct_scanout and no_break_fs_vrr
    float = false,
    no_initial_focus = true,
    focus_on_activate = false,
    fullscreen_state = "2 2",
    idle_inhibit = "focus", -- "always" stops the screen locking while a game is left running in the background
    render_unfocused = true,
    no_anim = true,
    no_blur = true,
    no_dim = true,
    no_shadow = true,
    opaque = true,
    immediate = true,
})

-- Quickshell's settings window (Super+I)
hl.window_rule({
    match = {
        class = "org.quickshell",
        title = "Settings"
    },
    float = true,
    center = true,
    size = { 1000, 680 }
})

-- Quickshell's lockscreen preview (`qs ipc call lock preview`)
hl.window_rule({
    match = {
        class = "org.quickshell",
        title = "Lockscreen preview"
    },
    float = true,
    center = true,
    size = { 1280, 720 }
})

-- Quickshell's Bluetooth pairing requests
hl.window_rule({
    match = {
        class = "org.quickshell",
        title = "Bluetooth pairing"
    },
    float = true,
    center = true
})

-------------------------------------------------------
-- Layer rules
-------------------------------------------------------

-- The shell's clipboard history (Super+V) shows as a black box to anyone watching a screen share
hl.layer_rule({
    match = { namespace = "quickshell-clipboard" },
    no_screen_share = true
})

-- The drop preview fades itself in and out as it follows the cursor
hl.layer_rule({
    match = { namespace = "quickshell-drop-preview" },
    no_anim = true
})

-------------------------------------------------------
-- Workspace placement
-------------------------------------------------------

-- Which monitor (role) and workspace apps open on; with no second screen connected they use
-- the same workspace on the main one (see workspaces.lua)
workspaces.place({ class = "steam" }, "main", 1)
workspaces.place({ class = "firefox" }, "second", 1)
workspaces.place({ class = "discord" }, "second", 2)
workspaces.place({ class = "^([Tt]eam[Ss]peak.*|ts3client.*)$" }, "second", 2)
