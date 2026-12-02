# Hyprland

For Arch only, installed with ``setup hypr``.

Hyprland with a Quickshell desktop shell (``dotfiles/.config/quickshell``): the bar and its panels, notifications, launcher, lock screen, a matching SDDM login theme, and a settings window (``Super`` + ``I``) for sound, network, Bluetooth, displays, input, power, default apps, appearance and the shell itself.

The initial configuration was based on:

- Hyprland: [gaurav23b's simple-hyprland](https://github.com/gaurav23b/simple-hyprland)
- Wallpapers: [nordic-wallpapers](https://github.com/linuxdotexe/nordic-wallpapers)

## Keybinds

``Super`` + ``H`` lists every keybind. The main ones:

- ``Super`` + ``Space`` = Application launcher
- ``Super`` + ``I`` = Settings
- ``Super`` + ``Esc`` = Power menu
- ``Super`` + ``L`` = Lock
- ``Super`` + ``Tab`` = Workspace overview
- ``Alt`` + ``Tab`` = Previous workspace (hold ``Alt`` to pick one, ``Shift`` for backwards)
- ``Super`` + ``V`` = Clipboard history
- ``Super`` + ``B`` = Wallpaper
- ``Print`` = Screenshot menu
- ``Super`` + ``Print`` / ``Alt`` + ``Print`` = Screenshot of an area / the whole screen, straight away
- ``Super`` + ``Q`` = Close window
- ``Super`` + ``1``-``0`` = Workspace on the main monitor (``Ctrl`` for the second, ``Alt`` to move the window there)
- ``Super`` + ``G`` = Games workspace, on the main monitor (Steam games open there; its tiled windows are fullscreen)
- ``Super`` + ``T`` / ``W`` / ``E`` = Terminal / browser / files

The main monitor is the one picked in Settings › Displays (Main display), otherwise a laptop's own screen; the others are second, third and so on, a laptop's own screen first, then from left to right.

## Machine-local files

These are written from the settings window and kept out of the setup's rsync, so each machine keeps its own:

- ``~/.config/hypr/monitors.lua`` = the saved monitor layout and main display (Settings › Displays)
- ``~/.config/hypr/input.lua`` = keyboard, mouse and touchpad (Settings › Keyboard and mouse)
- ``~/.config/hypr/appearance.lua`` = the cursor and the shell's icon theme (Settings › Appearance)
- ``~/.config/hypr/hypridle.local.conf`` = idle timeouts (Settings › Power and idle)

Delete one to go back to the repo's defaults.

Hyprland doesn't reload its config when these or the repo's files change: ``setup hypr`` reloads it, otherwise run ``hyprctl reload``.

## Login screen

The SDDM theme (``system/usr/share/sddm/themes/quickshell-lock``) looks like the lock screen because it is the same ``lock/LockLayout.qml``, copied in by setup: changes to that file reach SDDM only after ``setup hypr`` runs again. The shell shares the wallpaper, colours and avatar in ``/var/lib/quickshell-lock``, and a NetworkManager dispatcher script (``system/etc/NetworkManager/dispatcher.d/90-quickshell-lock``) keeps the Wi-Fi name in ``/run/quickshell-lock``.

## If the lock screen dies

If Quickshell crashes while locked, it locks again when it restarts. If it can't start at all, switch to a TTY (``Ctrl`` + ``Alt`` + ``F2``), log in and run:

```bash
hyprctl --instance 0 dispatch 'hl.dsp.exec_cmd("hyprlock")'
```

Then switch back (``Ctrl`` + ``Alt`` + ``F1``) and unlock with hyprlock.
