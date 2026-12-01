pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// The power modes (power-profiles-daemon) for the system panel and Settings › Power and idle:
// whether there are any (going by powerprofilesctl), and the ones this machine has, each with
// its glyph and name
Singleton {
    id: root

    property bool available: false

    readonly property var modes: [
        { profile: PowerProfile.PowerSaver, icon: "\u{F032A}", name: "Saver" },
        { profile: PowerProfile.Balanced, icon: "\u{F0A9F}", name: "Balanced" },
        { profile: PowerProfile.Performance, icon: "\u{F04C5}", name: "Performance" }
    ].filter(mode => mode.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)

    function nameOf(profile: int): string {
        return modes.find(mode => mode.profile === profile)?.name ?? "";
    }

    Process {
        command: ["sh", "-c", "command -v powerprofilesctl"]
        running: true
        onExited: code => root.available = code === 0
    }
}
