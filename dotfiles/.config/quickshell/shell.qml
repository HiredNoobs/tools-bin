import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.bar
import qs.launcher
import qs.lock
import qs.osd
import qs.overview
import qs.polkit
import qs.services
import qs.settings
import qs.switcher
import qs.wallpaper
import qs.windowdrag

ShellRoot {
    id: root

    // The bar on the focused monitor
    function focusedBar(): var {
        const monitor = Screens.focusedName();
        return bars.instances.find(bar => bar.modelData.name === monitor);
    }

    // Singletons are only made when first used; these are made at start, as each has work to do
    // before anything opens it
    Component.onCompleted: {
        // Checks for updates on schedule
        Updates.available;
        // Remembers stream titles before the panels first open
        StreamTitles.titles;
        // Starts the Bluetooth pairing agent before anything pairs
        BluetoothAgent.ready;
        // Runs nightlight's schedule
        Nightlight.enabled;
        // Handles the lid and a low battery
        Lid.hasLid;
        LowBattery.warned;
        // Gives the login screen the current wallpaper, colours and avatar
        LockShare.shared;
        // Has the colour scheme follow the wallpaper, if it's set to
        ColourScheme.current;
        // Mounts drives as they're plugged in
        Drives.drives;
        // Reads back what was on screen before a restart the shell did itself
        RestartState.restored;
        // Starts the clipboard history
        Clipboard.entries;
        // Keeps the shell's icons the same as Appearance's
        Appearance.loaded;
        // Keeps a local hypridle config's general block and commands in step with hypridle.conf
        IdleSettings.defaultLoaded;
    }

    // A window for Bluetooth pairing requests, one after another, there until answered (or
    // closed, which rejects all of them) or cancelled by the device
    LazyLoader {
        active: BluetoothAgent.request !== null

        PairingWindow {
            onClosed: BluetoothAgent.rejectAll()
        }
    }

    // The wallpaper, under everything on each monitor
    Variants {
        id: backgrounds
        model: Quickshell.screens

        Background {}
    }

    // `qs ipc call appearance preset <name>`, as picking a preset in Settings › Appearance
    IpcHandler {
        target: "appearance"

        function preset(name: string): void {
            const preset = Presets.presets.find(p => p.label.toLowerCase() === name.toLowerCase());
            if (preset)
                Presets.apply(preset);
        }
    }

    // `qs ipc call wallpaper set <file>`, as picking it in the wallpaper menu
    IpcHandler {
        target: "wallpaper"

        function set(file: string): void {
            Wallpaper.set(file);
        }
    }

    // One bar per monitor
    Variants {
        id: bars
        model: Quickshell.screens

        Bar {
            visible: Screens.barsShown
            covered: Screens.fullscreenOn.includes(modelData.name)
        }
    }

    Binding {
        target: Screens
        property: "middleTaken"
        value: bars.instances.filter(bar => bar.middleOpen).map(bar => bar.modelData.name)
    }

    // "Keep these display settings?" where a bar is hidden or covered
    Variants {
        model: Quickshell.screens

        DisplayConfirmWindow {}
    }

    // The system panel's Keep awake: inhibits idle (hypridle) while on, through the first
    // wallpaper window (always there, unlike the bar, which can be hidden)
    IdleInhibitor {
        window: backgrounds.instances[0] ?? null
        enabled: ShellSettings.keepAwake
    }

    // Password prompts for admin actions (the authentication agent)
    PolkitPrompt {}

    // Super+Tab
    Overview {
        id: overview
    }

    // `qs ipc call overview toggle`
    IpcHandler {
        target: "overview"

        function toggle(): void {
            overview.toggle();
        }
    }

    // The lockscreen (see LockScreen for what happens if the shell dies while locked)
    LockScreen {
        id: lockScreen
    }

    // Plugged-in drives wait to be mounted while the screen is locked
    Binding {
        target: Drives
        property: "locked"
        value: lockScreen.locked
    }

    // `qs ipc call lock lock`, `secure` for whether it holds the lock, or `preview` to see it
    // in a window without locking
    IpcHandler {
        target: "lock"

        function lock(): void {
            lockScreen.lock();
        }

        function secure(): bool {
            return lockScreen.secure;
        }

        function preview(): void {
            lockScreen.preview();
        }
    }

    // Super+Space
    Launcher {
        id: launcher
    }

    ClipboardWindow {
        id: clipboardWindow
    }

    // `qs ipc call launcher toggle` (Super+Space), `screenshot` (Print), `clipboard` (Super+V),
    // `wallpaper`
    IpcHandler {
        target: "launcher"

        // Under the focused monitor's bar, or the centred popup (also while the bar is hidden or a
        // fullscreen window covers it)
        function show(name: string): void {
            if (Theme.launcherAttached && Screens.barSeen(Screens.focusedName()))
                root.focusedBar()?.togglePanelByName(name);
            else
                launcher.toggle(name);
        }

        function toggle(): void {
            show("launcher");
        }

        function screenshot(): void {
            show("screenshot");
        }

        function wallpaper(): void {
            show("wallpaper");
        }

        // Always its own layer, to keep it out of screen sharing (ClipboardWindow)
        function clipboard(): void {
            clipboardWindow.toggle();
        }
    }

    // Super+I: the settings window, made when opened and gone once closed
    property string settingsPage: "shell"

    LazyLoader {
        id: settingsWindow

        SettingsWindow {
            page: root.settingsPage
            onPageRequested: name => root.settingsPage = name
            onClosed: settingsWindow.active = false
            onVisibleChanged: {
                if (!visible)
                    settingsWindow.active = false;
            }
        }
    }

    // Opens it at `section`, or where it was left for ""
    function openSettings(section: string): void {
        if (section !== "")
            root.settingsPage = section;
        if (settingsWindow.active)
            Windows.focusApp(["org.quickshell"], "Settings");
        else
            settingsWindow.active = true;
    }

    // Panels' links to their settings section
    Connections {
        target: Settings

        function onOpenRequested(section: string): void {
            root.openSettings(section);
        }
    }

    // `qs ipc call settings open [section]` (Super+I opens it where it was left), `close`
    IpcHandler {
        target: "settings"

        function open(section: string): void {
            root.openSettings(section);
        }

        function close(): void {
            settingsWindow.active = false;
        }

        // After a restart the shell did itself: the window back as it was, if it was open
        function restore(): void {
            const state = RestartState.restored;
            if (!state?.windowOpen) {
                RestartState.restored = null;
                return;
            }
            root.openSettings(state.page ?? "");
        }
    }

    // The volume, mic and brightness pop-up when it can't hang from the bar (Screens.osdHangs)
    Osd {}

    // `qs ipc call osd volume up|down|mute`, `mic` and `brightness up|down`; keybinds.lua calls
    // volume and mic, and brightnessHold/brightnessRelease below for the brightness keys
    IpcHandler {
        target: "osd"

        function volume(direction: string): void {
            OsdState.volume(direction);
        }

        function mic(): void {
            OsdState.mic();
        }

        function brightness(direction: string): void {
            OsdState.brightness(direction);
        }

        // Brightness keys held down: `brightnessHold up|down` on press, `brightnessRelease`
        function brightnessHold(direction: string): void {
            OsdState.holdBrightness(direction);
        }

        function brightnessRelease(): void {
            OsdState.releaseBrightness();
        }
    }

    // Hyprland's lid switch binds: `qs ipc call lid closed|opened`
    IpcHandler {
        target: "lid"

        function closed(): void {
            Lid.closed();
        }

        function opened(): void {
            Lid.opened();
        }
    }

    // `qs ipc call cheatsheet toggle` (Super+H, Super+F1): always the centred popup, too wide for the bar
    IpcHandler {
        target: "cheatsheet"

        function toggle(): void {
            launcher.toggle("cheatsheet");
        }
    }

    // Where a tiled window being dragged will land (Hyprland's drop_preview.lua)
    DropPreview {}

    // Alt+Tab
    AltTab {
        id: switcher
    }

    // Driven by the Alt+Tab binds: `qs ipc call switcher next <session>`, `prev`, `commit`, and
    // `cancel` (closes it without switching)
    IpcHandler {
        target: "switcher"

        function next(session: int): void {
            switcher.step(session, 1);
        }

        function prev(session: int): void {
            switcher.step(session, -1);
        }

        function commit(session: int): void {
            switcher.commit(session);
        }

        function cancel(): void {
            switcher.close();
        }
    }

    // `qs ipc call bar toggle` / `qs ipc call bar panel calendar`
    IpcHandler {
        target: "bar"

        function toggle(): void {
            Screens.barsShown = !Screens.barsShown;
        }

        // Toggle a panel on the focused monitor's bar, bringing the bar back if it's hidden and
        // over a fullscreen window if one covers it
        function panel(name: string): void {
            Screens.barsShown = true;
            root.focusedBar()?.togglePanelByName(name);
        }
    }

    // `qs ipc call updates check`, after pacman -Syu from the system panel
    IpcHandler {
        target: "updates"

        function check(): void {
            Updates.check();
        }
    }

    // `qs ipc call notifications dnd` / `qs ipc call notifications clear`
    IpcHandler {
        target: "notifications"

        function dnd(): void {
            Notifications.dnd = !Notifications.dnd;
        }

        function clear(): void {
            Notifications.clearAll();
        }
    }
}
