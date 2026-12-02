-------------------------------------------------------
-- Drop preview
-------------------------------------------------------

-- While a tiled window is dragged, Quickshell outlines where it will land.
--
-- Hyprland floats a tiled window for the drag and tiles it again when it's dropped, on the
-- workspace under the window's centre: beside the tiled window nearest the cursor, in the half
-- of it the cursor is over (left or right when it's wider than tall, otherwise top or bottom),
-- or filling the workspace when it has no tiled windows. That's dwindle's default splitting
-- (use_active_for_splits on, smart_split and precise_mouse_move off) with binds.drag_threshold
-- 0, so the window is picked up as the button goes down.
--
-- The outline goes out as `custom>>droppreview>>x,y,w,h` on Hyprland's event socket, in the same
-- coordinates as a window's `at` and `size` (inside its border); `custom>>droppreview>>` clears it.

local M = {}

-- How often the cursor is followed during a drag (ms)
local INTERVAL = 16

-- Boxes are kept as their four edges; this is the direction each side faces outward
local OUTWARD = { left = -1, top = -1, right = 1, bottom = 1 }

-- The address of the tiled window being dragged
local dragged = nil
-- The last outline sent, so only changes go out
local sent = ""
local timer = nil

-- Half away from zero, as Hyprland rounds
local function round(value)
    return value < 0 and -math.floor(-value + 0.5) or math.floor(value + 0.5)
end

local function window_box(window)
    return {
        left = window.at.x,
        top = window.at.y,
        right = window.at.x + window.size.x,
        bottom = window.at.y + window.size.y
    }
end

-- How a monitor's tiled windows are laid out. Dwindle divides the work area (inside the reserved
-- space, such as the bar, and gaps_out) into cells. A window sits inside its cell's border, and
-- in by gaps_in on the sides that face other cells.
local function layout_of(monitor)
    local width, height = monitor.width / monitor.scale, monitor.height / monitor.scale
    if monitor.transform % 2 == 1 then
        width, height = height, width
    end
    local reserved, gaps_out = monitor.reserved, hl.get_config("general.gaps_out")
    return {
        area = {
            left = monitor.x + reserved.left + gaps_out.left,
            top = monitor.y + reserved.top + gaps_out.top,
            right = monitor.x + width - reserved.right - gaps_out.right,
            bottom = monitor.y + height - reserved.bottom - gaps_out.bottom
        },
        border = hl.get_config("general.border_size"),
        gaps = hl.get_config("general.gaps_in")
    }
end

-- Whether a cell's side lies on the work area's edge, where it has no gap
local function on_edge(layout, side, value)
    return math.abs(value - layout.area[side]) < 2
end

local function cell_around(window, layout)
    local cell = {}
    for side, out in pairs(OUTWARD) do
        local edge = window[side] + out * layout.border
        cell[side] = on_edge(layout, side, edge) and edge or edge + out * layout.gaps[side]
    end
    return cell
end

local function window_in(cell, layout)
    -- Hyprland rounds the cell's position and size
    local left, top = round(cell.left), round(cell.top)
    local rounded = {
        left = left,
        top = top,
        right = left + round(cell.right - cell.left),
        bottom = top + round(cell.bottom - cell.top)
    }
    local window = {}
    for side, out in pairs(OUTWARD) do
        local inset = layout.border + (on_edge(layout, side, cell[side]) and 0 or layout.gaps[side])
        window[side] = rounded[side] - out * inset
    end
    return window
end

-- Whether `point` is on `window`, its border included
local function is_under(point, window, border)
    local box = window_box(window)
    return point.x >= box.left - border and point.x < box.right + border
        and point.y >= box.top - border and point.y < box.bottom + border
end

-- Whether two workspaces are the same one: by name, as named workspaces (games) have no id here
local function same_workspace(a, b)
    return a ~= nil and b ~= nil and a.name == b.name
end

-- The tiled window a drag starting now picks up: the one under the cursor, unless a floating
-- window is over it (floating windows are always on top), on the shown workspace or an open
-- special workspace over it
local function tiled_under_cursor()
    local cursor = hl.get_cursor_pos()
    local monitor = cursor and hl.get_monitor_at(cursor.x, cursor.y)
    if not monitor then
        return nil
    end

    local workspace, special = monitor.active_workspace, monitor.active_special_workspace
    local border = hl.get_config("general.border_size")
    local tiled = nil
    for _, window in ipairs(hl.get_windows({ mapped = true })) do
        local on = window.workspace
        local shown = window.pinned or same_workspace(on, workspace) or same_workspace(on, special)
        if shown and not window.hidden and is_under(cursor, window, border) then
            if window.floating then
                return nil
            end
            -- The special workspace's windows cover the ones beneath
            if not tiled or not same_workspace(on, workspace) then
                tiled = window
            end
        end
    end
    return tiled
end

local function distance_squared(point, box)
    local dx = math.max(box.left - point.x, 0, point.x - box.right)
    local dy = math.max(box.top - point.y, 0, point.y - box.bottom)
    return dx * dx + dy * dy
end

-- The half of `cell` that `point` is over: left or right when it's wider than tall
local function half(cell, point)
    local result = { left = cell.left, top = cell.top, right = cell.right, bottom = cell.bottom }
    if cell.right - cell.left > cell.bottom - cell.top then
        local middle = (cell.left + cell.right) / 2
        result[point.x < middle and "right" or "left"] = middle
    else
        local middle = (cell.top + cell.bottom) / 2
        result[point.y < middle and "bottom" or "top"] = middle
    end
    return result
end

-- The box `window` would take if it were dropped now, or nil off every monitor
local function landing(window)
    local box = window_box(window)
    local monitor = hl.get_monitor_at((box.left + box.right) / 2, (box.top + box.bottom) / 2)
    if not monitor then
        return nil
    end

    local workspace = monitor.active_special_workspace or monitor.active_workspace
    local layout = layout_of(monitor)
    local cursor = hl.get_cursor_pos()

    local nearest, nearest_distance = nil, math.huge
    for _, other in ipairs(hl.get_windows({ mapped = true })) do
        if same_workspace(other.workspace, workspace) and not other.floating and not other.hidden
            and other.address ~= window.address then
            local cell = cell_around(window_box(other), layout)
            local distance = distance_squared(cursor, cell)
            if distance < nearest_distance then
                nearest, nearest_distance = cell, distance
            end
        end
    end

    return window_in(nearest and half(nearest, cursor) or layout.area, layout)
end

local function stop()
    dragged = nil
    timer:set_enabled(false)
    sent = ""
    hl.dispatch(hl.dsp.event("droppreview>>"))
end

local function follow()
    -- Dropped (tiled again) or closed
    local window = hl.get_window("address:" .. dragged)
    if not window or not window.floating then
        stop()
        return
    end

    local box = landing(window)
    local outline = box
        and string.format("%d,%d,%d,%d", box.left, box.top, box.right - box.left, box.bottom - box.top) or ""
    if outline ~= sent then
        sent = outline
        hl.dispatch(hl.dsp.event("droppreview>>" .. outline))
    end
end

local function pressed()
    local window = tiled_under_cursor()
    if not window then
        return
    end

    dragged = window.address
    if timer then
        timer:set_enabled(true)
    else
        timer = hl.timer(follow, { timeout = INTERVAL, type = "repeat" })
    end
end

-- The drag is over, whatever became of the window: floating it mid-drag ends the drag and
-- leaves it floating, so it's never tiled again
local function drag_over()
    if dragged then
        stop()
    end
end

-- Binds `key` to drag windows, with the preview. Binds on one key run in the order they're
-- made, so the preview's goes first, to see the window under the cursor before the drag floats it.
-- A release matches the modifiers held at the press, so letting go of them first doesn't stop it.
function M.bind_drag(key, options)
    hl.bind(key, pressed, { non_consuming = true })
    hl.bind(key, hl.dsp.window.drag(), options)
    hl.bind(key, drag_over, { release = true, non_consuming = true })
end

-- Binds `key` to `dispatcher`, ending the preview first: for actions that end a drag without
-- tiling the window again, such as floating it
function M.bind_drag_ending(key, dispatcher, options)
    hl.bind(key, function()
        drag_over()
        hl.dispatch(dispatcher)
    end, options)
end

return M
