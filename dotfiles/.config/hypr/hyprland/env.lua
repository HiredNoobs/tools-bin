-------------------------------------------------------
-- Defaults
-------------------------------------------------------

hl.env("TERMINAL", "kitty")
-- The shell's icons, until Settings › Appearance chooses (appearance.lua, loaded after this)
hl.env("QS_ICON_THEME", "Papirus-Dark")

-------------------------------------------------------
-- Compatibility and performance
-------------------------------------------------------

-- QT
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_STYLE_OVERRIDE", "kvantum")

-- Toolkit backend variables
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")

-- XDG specifications
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")

-- Mozilla
hl.env("MOZ_ENABLE_WAYLAND", "1")

-------------------------------------------------------
-- Theme
-------------------------------------------------------

-- The cursor for hyprcursor and XCursor apps, until Settings › Appearance chooses (appearance.lua)
local cursor, cursor_size = "catppuccin-latte-red-cursors", "32"

hl.env("HYPRCURSOR_THEME", cursor)
hl.env("HYPRCURSOR_SIZE", cursor_size)

hl.env("XCURSOR_THEME", cursor)
hl.env("XCURSOR_SIZE", cursor_size)
