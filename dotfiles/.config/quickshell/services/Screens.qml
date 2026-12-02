pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// Screens by Hyprland's monitor name, for pop-ups that open on the focused monitor and stay
// there (taken when they open, as focus can move while they're up), and whether each one's bar
// can be seen.
Singleton {
    id: root

    // The bars are shown (`qs ipc call bar toggle` hides them)
    property bool barsShown: true
    // The monitors whose bar has a panel open under its middle (the calendar, an attached
    // launcher), which a volume pop-up hanging there would cover (set by shell.qml)
    property var middleTaken: []

    // The monitors whose shown workspace has a window fullscreen proper (mode 2, or 3 for one
    // maximised and then made fullscreen: the modes are bits), drawn over the bar's layer; a
    // maximised window (mode 1) leaves the bar in sight
    readonly property var fullscreenOn: Hyprland.toplevels.values
        .filter(window => ((window.lastIpcObject?.fullscreen ?? 0) & 2) !== 0 && window.workspace && window.workspace === window.workspace.monitor?.activeWorkspace)
        .map(window => window.workspace.monitor.name)

    // The focused monitor's name ("" before Hyprland has said)
    function focusedName(): string {
        return Hyprland.focusedMonitor?.name ?? "";
    }

    // The screen with that name, or the first one
    function byName(name: string): ShellScreen {
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
    }

    // Whether that monitor's bar is up and nothing covers it, so what hangs from it shows
    function barSeen(name: string): bool {
        return barsShown && !fullscreenOn.includes(name);
    }

    // Whether the volume/brightness pop-up can hang under that monitor's bar (when it's
    // attached), rather than float
    function osdHangs(name: string): bool {
        return Theme.osdAttached && barSeen(name) && !middleTaken.includes(name);
    }

    // A window's fullscreen mode is in its IPC object, which is only read again when asked
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "fullscreen")
                Hyprland.refreshToplevels();
        }
    }
}
