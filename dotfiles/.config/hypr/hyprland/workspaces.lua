-------------------------------------------------------
-- Per-monitor workspaces
-------------------------------------------------------

-- Each monitor has its own workspaces 1-10. Internally the main monitor uses ids 1-10, the
-- second 11-20 and so on. Binds address a monitor directly (Super+N main, Super+Ctrl+N second)
-- and the bar shows each monitor's own 1-10.
--
-- Monitors get roles (main, second, ...). Main is the screen chosen in Settings › Displays while
-- it's connected, otherwise a laptop's own screen; the others take the free roles, a laptop's own
-- screen first, then left to right (top to bottom where they line up). Apps can be placed on a
-- role's workspace with place(); when that role's screen isn't connected (e.g. the laptop away from
-- home) they go to the same number on the main monitor instead. Everything is re-applied when
-- screens are plugged in or out.

local M = {}

-- The screen chosen as main, by name (monitors.lua sets it, saved from Settings › Displays)
M.main_screen = nil

local role_order = { "main", "second", "third", "fourth" }
local role_index = {} -- Role -> its place in role_order
for index, role in ipairs(role_order) do
    role_index[role] = index
end

local placements = {}
-- Rules made by the last apply(), switched off before new ones are made
local active_rules = {}

-- A laptop's own screen, by its connector: eDP, or LVDS (older) or DSI (some thin ones)
local function built_in(monitor)
    local name = monitor.name
    return name:find("^eDP") ~= nil or name:find("^LVDS") ~= nil or name:find("^DSI") ~= nil
end

-- Who comes first for the roles: the chosen main, then a laptop's own screen, then the rest
local function rank(monitor)
    if monitor.name == M.main_screen then
        return 0
    end
    return built_in(monitor) and 1 or 2
end

-- Role -> monitor name, for the screens connected right now
local function assign()
    local monitors = hl.get_monitors()
    table.sort(monitors, function(a, b)
        if rank(a) ~= rank(b) then
            return rank(a) < rank(b)
        end
        return a.x < b.x or (a.x == b.x and a.y < b.y)
    end)

    local assigned = {}
    for index, monitor in ipairs(monitors) do
        local role = role_order[index]
        if role then
            assigned[role] = monitor.name
        end
    end
    return assigned
end

-- Workspace id for "N on the monitor with `role`": main has 1-10, second 11-20 and so on
local function workspace_id(role, n)
    return (role_index[role] - 1) * 10 + n
end

-- Workspace id for "N on the main monitor"
function M.main(n)
    return workspace_id("main", n)
end

-- Workspace id for "N on the second monitor". While it's unplugged its workspaces sit on the
-- main monitor, and anything sent there goes back when it's plugged in again.
function M.second(n)
    return workspace_id("second", n)
end

-- Shows the second monitor's workspace N. Normally that focuses it (the cursor moves over);
-- with a game focused, the game keeps focus and the cursor stays put.
function M.show_second(n)
    local window = hl.get_active_window()
    if not window or window.content_type ~= "game" then
        hl.dispatch(hl.dsp.focus({ workspace = M.second(n) }))
        return
    end

    -- Switching shows the workspace but focuses it, so hand focus straight back to the game,
    -- with cursor warping off throughout
    local warps_off = hl.get_config("cursor.no_warps")
    hl.config({ cursor = { no_warps = true } })
    hl.dispatch(hl.dsp.focus({ workspace = M.second(n) }))
    hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
    hl.config({ cursor = { no_warps = warps_off } })
end

-- Put windows matching `match` on workspace `workspace` of the monitor with `role`
function M.place(match, role, workspace)
    table.insert(placements, { match = match, role = role, workspace = workspace })
end

-- move_back: also move workspaces to their own monitor; only when a screen is plugged in or the
-- main screen changes, so a config reload never shuffles windows around
local function apply(move_back)
    for _, rule in ipairs(active_rules) do
        rule:set_enabled(false)
    end
    active_rules = {}

    local assigned = assign()
    local function keep(rule)
        table.insert(active_rules, rule)
    end

    -- Each connected monitor's range lives on it
    for role, name in pairs(assigned) do
        for n = 1, 10 do
            keep(hl.workspace_rule({ workspace = tostring(workspace_id(role, n)), monitor = name }))
        end
    end

    -- Games always on the main monitor
    if assigned.main then
        keep(hl.workspace_rule({ workspace = "name:games", monitor = assigned.main }))
    end

    -- Apps on their role's monitor, or the same number on main when it isn't connected
    for _, placement in ipairs(placements) do
        local target = placement.workspace
        if assigned[placement.role] then
            target = workspace_id(placement.role, placement.workspace)
        end
        keep(hl.window_rule({ match = placement.match, workspace = target .. " silent" }))
    end

    -- A screen coming back gets its workspaces back (they moved to another while it was gone), and
    -- games follows main
    if not move_back then
        return
    end
    for _, workspace in ipairs(hl.get_workspaces()) do
        -- Named workspaces have no id here, so games is moved by its name
        local target, home
        if workspace.name == "games" then
            target, home = "name:games", assigned.main
        elseif workspace.id and workspace.id > 0 then
            target, home = workspace.id, assigned[role_order[math.floor((workspace.id - 1) / 10) + 1] or ""]
        end
        if home and workspace.monitor and workspace.monitor.name ~= home then
            hl.dispatch(hl.dsp.workspace.move({ workspace = target, monitor = home }))
        end
    end
end

-- Makes the screen called `name` main now (Settings › Displays), and moves every workspace to
-- its screen
function M.set_main(name)
    M.main_screen = name
    apply(true)
end

-- Called from hyprland.lua once the rules have placed their apps
function M.setup()
    apply(false)
    hl.on("monitor.added", function() apply(true) end)
    hl.on("monitor.removed", function() apply(false) end)
end

return M
