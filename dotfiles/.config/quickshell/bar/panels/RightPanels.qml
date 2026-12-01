pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import qs
import qs.services

// The bar's right-hand icons, in order, each opening its own panel or, with Theme.controlCentre,
// its tab of the control centre: the panel's name, the icon's file in bar/modules, the tab's
// label and glyph, whether it's there (Apps and Drives only with something in them, Sound with a
// sound server), and whether the tab has a dot
Singleton {
    readonly property var all: [
        { name: "apps", module: "Apps", label: "Apps", icon: Theme.appsIcon, shown: SystemTray.items.values.length > 0 },
        { name: "drives", module: "Drives", label: "Drives", icon: Theme.drivesIcon, shown: Drives.drives.length > 0 },
        { name: "audio", module: "Audio", label: "Sound", icon: Theme.audioIcon(false, false), shown: Pipewire.defaultAudioSink !== null },
        { name: "connectivity", module: "Connectivity", label: "Network", icon: Theme.wifiIcon(1), shown: true },
        { name: "display", module: "Backlight", label: "Display", icon: Theme.displayIcon, shown: true },
        { name: "notifications", module: "Notifications", label: "Notifications", icon: Notifications.icon, shown: true, dot: Notifications.unread > 0 }
    ]
    readonly property var names: all.map(panel => panel.name)
    readonly property var shown: all.filter(panel => panel.shown)
}
