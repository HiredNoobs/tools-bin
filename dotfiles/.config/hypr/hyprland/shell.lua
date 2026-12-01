-------------------------------------------------------
-- For the shell
-------------------------------------------------------

-- What Quickshell asks of Hyprland through `hyprctl eval` (`require("hyprland.shell").focus(…)`),
-- here rather than in the shell's code so it's checked when the config loads. Windows are given
-- by address ("0x…"), workspaces as dispatchers take them (an id, or "name:games").

local M = {}

-- Runs `fn` with some of a config section's options set, and puts their values back afterwards,
-- even if `fn` fails (its error is raised after that)
local function with_config(section, options, fn)
    local before = {}
    for key in pairs(options) do
        before[key] = hl.get_config(section .. "." .. key)
    end
    hl.config({ [section] = options })
    local ok, err = pcall(fn)
    hl.config({ [section] = before })
    if not ok then
        error(err, 0)
    end
end

-- Runs `fn` without the cursor warping to what it focuses
function M.without_warps(fn)
    with_config("cursor", { no_warps = true }, fn)
end

-- Focuses a window, leaving the cursor where it is (on the shell, where the window was picked)
function M.focus(address)
    M.without_warps(function()
        hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
    end)
end

-- Runs `fn`, which moves focus around, then gives each screen back the workspace it showed and
-- refocuses the window that had focus, unless that's `moved` (the window `fn` moved away); the
-- cursor doesn't warp throughout
local function keeping_view(moved, fn)
    local previous = hl.get_active_window()
    -- Named workspaces have no id here, so they go by name
    local function selector(workspace)
        return workspace.id and workspace.id >= 1 and workspace.id or "name:" .. workspace.name
    end
    local shown, focused = {}, nil
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.active_workspace then
            if monitor.focused then
                focused = selector(monitor.active_workspace)
            else
                table.insert(shown, selector(monitor.active_workspace))
            end
        end
    end

    M.without_warps(function()
        fn()
        for _, workspace in ipairs(shown) do
            hl.dispatch(hl.dsp.focus({ workspace = workspace }))
        end
        if focused then
            hl.dispatch(hl.dsp.focus({ workspace = focused }))
        end
        if previous and previous.address ~= moved then
            hl.dispatch(hl.dsp.focus({ window = "address:" .. previous.address }))
        end
    end)
end

-- Moves a window to a workspace without following it. With `beside` (a window there) and `side`
-- ("l", "r", "t" or "b"), it lands next to that window, on that side: dwindle splits the focused
-- window, on the side force_split says (1 = left or top, 2 = right or bottom), so that window is
-- focused for the move.
function M.move_window(address, workspace, beside, side)
    local function move()
        hl.dispatch(hl.dsp.window.move({ workspace = workspace, window = "address:" .. address, follow = false }))
    end
    if not beside then
        move()
        return
    end
    keeping_view(address, function()
        hl.dispatch(hl.dsp.focus({ window = "address:" .. beside }))
        with_config("dwindle", { force_split = (side == "l" or side == "t") and 1 or 2 }, move)
    end)
end

-- Swaps two windows' places
function M.swap_windows(address, other)
    keeping_view(address, function()
        hl.dispatch(hl.dsp.window.swap({ window = "address:" .. address, with = "address:" .. other }))
    end)
end

return M
