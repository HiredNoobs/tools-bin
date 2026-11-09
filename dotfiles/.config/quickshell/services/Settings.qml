pragma Singleton

import Quickshell

// Opens the settings window at a section from inside the shell (shell.qml has the window, and
// `qs ipc call settings open` reaches the same place from outside)
Singleton {
    signal openRequested(string section)

    function open(section: string): void {
        openRequested(section);
    }
}
