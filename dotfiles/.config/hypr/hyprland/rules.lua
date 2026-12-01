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
-- alone they centre themselves on XWayland's desktop, which has the screens side by side, and
-- land on the edge of one. Its menus are untitled windows and stay where Steam puts them.
hl.window_rule({
    match = {
        class = "steam",
        initial_title = ".+"
    },
    center = true
})

-- The updater (the only floating window titled just "Steam") does that again once it's open, so
-- it can't move or resize itself
hl.window_rule({
    match = {
        class = "steam",
        initial_title = "Steam",
        float = true
    },
    suppress_event = "x11configurerequest"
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

-- Tiled windows on the games workspace are fullscreen: when they open there or are moved there,
-- and again whenever they leave it (Super+Return, Super+F11 to maximise, or the app asking).
-- Fullscreening one puts it in front; closing it brings back the one before. Moved to another
-- workspace, a window leaves fullscreen. Floating windows (dialogs, launchers' pop-ups) are left
-- as they are.

-- All by address: windows on the games workspace; fullscreen ones being closed, as their leaving
-- fullscreen is expected; and the timers for windows moved off it, held until they've fired
local on_games, closing, leaving = {}, {}, {}

-- Fullscreen, with the app told so too, or not
local function set_fullscreen(address, on)
    local window = "address:" .. address
    if on then
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 2, client = 2, action = "set", window = window }))
    else
        -- Unlike fullscreen_state 0 0 straight after a move, this leaves the app no longer maximised
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "unset", window = window }))
    end
end

local function games_fullscreen(window)
    local address = window.address
    if closing[address] then
        closing[address] = nil
        return
    end

    local was_here = on_games[address]
    local here = window.workspace ~= nil and window.workspace.name == "games"
    on_games[address] = here or nil

    if here and not window.floating and window.fullscreen ~= 2 then
        set_fullscreen(address, true)
    elseif was_here and not here then
        -- A move takes fullscreen off and puts it back afterwards, so this waits until it's done
        leaving[address] = hl.timer(function()
            leaving[address] = nil
            local moved = hl.get_window("address:" .. address)
            if moved and not on_games[address] and moved.fullscreen ~= 0 then
                set_fullscreen(address, false)
            end
        end, { timeout = 1, type = "oneshot" })
    end
end

hl.on("window.open", games_fullscreen)
hl.on("window.move_to_workspace", games_fullscreen)
hl.on("window.fullscreen", games_fullscreen)
hl.on("window.close", function(window)
    on_games[window.address] = nil
    if window.fullscreen ~= 0 then
        closing[window.address] = true
    end
end)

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
