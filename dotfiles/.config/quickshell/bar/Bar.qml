import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.bar.modules
import qs.bar.panels
import qs.components
import qs.launcher

// The bar plus the drop-down panel area below it. The window is taller than the bar, but only
// the bar, the open panel, notification popups and the display confirmation take input (see
// `mask`).
PanelWindow {
    id: root

    required property ShellScreen modelData

    // A fullscreen window is drawn over the bar (Screens.fullscreenOn)
    property bool covered: false

    // The open panel's name, "" when closed
    property string openPanel: ""
    // A panel hanging under the middle of the bar is open
    readonly property bool middleOpen: ["calendar", "launcher", "screenshot", "wallpaper"].includes(openPanel)

    function togglePanel(name: string, item: Item): void {
        if (openPanel === name) {
            closePanel();
            return;
        }
        panelHost.anchorItem = item;
        openPanel = name;
    }

    function closePanel(): void {
        openPanel = "";
    }

    // Hidden (`qs ipc call bar toggle`): its panel closes, so it isn't open when the bar is back
    onVisibleChanged: {
        if (!visible)
            closePanel();
    }

    // The tabbed panels' tabs, kept while the shell runs: `systemTab` for the system panel and
    // `controlTab` for the control centre. The Arch button opens the system panel on the last
    // tab used, Super+Esc on Power.
    property string systemTab: "system"
    property string controlTab: "notifications"

    // Shows `tab` of a tabbed panel (`<panel>Tab` above), opening the panel from `item` if it's
    // closed. It closes instead when that tab is already showing, or with `toggle` on any tab.
    function toggleTab(panel: string, tab: string, item: Item, toggle: bool): void {
        const tabProperty = `${panel}Tab`;
        if (openPanel === panel && (toggle || root[tabProperty] === tab)) {
            closePanel();
            return;
        }
        root[tabProperty] = tab;
        if (openPanel !== panel)
            togglePanel(panel, item);
    }

    // The right-hand icons open their own panel, or with Theme.controlCentre their tab of the
    // control centre, which hangs from the whole icon group so it doesn't shift between icons
    function openRight(name: string, item: Item): void {
        if (Theme.controlCentre)
            toggleTab("control", name, rightGroup, false);
        else
            togglePanel(name, item);
    }

    // Whether a right-hand icon's panel or tab is showing
    function isOpen(name: string): bool {
        return Theme.controlCentre ? openPanel === "control" && controlTab === name : openPanel === name;
    }

    // Every panel by name: what it shows, and the bar item it hangs from (the right-hand icons'
    // panels, listed in RightPanels, from their icons)
    readonly property var panels: ({
            "system": { anchor: arch, component: systemPanel },
            "media": { anchor: nowPlaying, component: mediaPanel },
            "calendar": { anchor: clock, component: calendarPanel },
            "launcher": { anchor: clock, component: launcherPanel },
            "screenshot": { anchor: clock, component: screenshotPanel },
            "wallpaper": { anchor: clock, component: wallpaperPanel },
            "control": { anchor: rightGroup, component: controlPanel },
            "apps": { component: appsPanel },
            "drives": { component: drivesPanel },
            "audio": { component: audioPanel },
            "connectivity": { component: connectivityPanel },
            "display": { component: displayPanel },
            "notifications": { component: notificationsPanel }
        })

    function rightIcon(name: string): Item {
        return rightIcons.itemAt(RightPanels.names.indexOf(name));
    }

    // For opening a panel without clicking (IPC)
    function togglePanelByName(name: string): void {
        if (name === "system")
            toggleTab("system", systemTab, arch, true);
        else if (name === "power")
            toggleTab("system", "power", arch, false);
        else if (RightPanels.names.includes(name))
            openRight(name, rightIcon(name));
        else if (panels[name])
            togglePanel(name, panels[name].anchor);
    }

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        top: Theme.barTopMargin
        left: 10
        right: 10
    }
    // The most a panel may be on this screen: Theme.panelMaxHeight, or less on a short screen
    // (e.g. 1080p at 1.5×), so a panel never runs off the bottom where it can't scroll to
    readonly property real panelMaxHeight: Math.max(200, Math.min(Theme.panelMaxHeight, screen.height - margins.top - Theme.barHeight - Theme.panelGap - 12))

    implicitHeight: Theme.barHeight + Theme.panelGap + panelMaxHeight
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: Theme.barHeight
    color: "transparent"

    // Keyboard only while a panel is open (Esc to close, text fields)
    WlrLayershell.keyboardFocus: openPanel !== "" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Above a fullscreen window covering the bar while a panel is open (only a key or IPC can open
    // one then), so the panel isn't hidden beneath it
    WlrLayershell.layer: covered && openPanel !== "" ? WlrLayer.Overlay : WlrLayer.Top

    mask: Region {
        item: barBackground

        Region {
            item: panelHost
        }

        Region {
            item: popups
        }

        Region {
            item: displayConfirm
        }
    }

    // Close when clicking outside the bar and panel
    HyprlandFocusGrab {
        windows: [root]
        active: root.openPanel !== ""
        onCleared: root.closePanel()
    }

    Item {
        id: barBackground
        width: parent.width
        height: Theme.barHeight

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: Theme.panelBackground
        }

        Row {
            anchors.left: parent.left
            height: parent.height
            spacing: 6

            Arch {
                id: arch
                active: root.openPanel === "system"
                onLeftClicked: root.toggleTab("system", root.systemTab, arch, true)
            }

            Workspaces {
                height: parent.height
                screen: root.screen
            }

            NowPlaying {
                id: nowPlaying
                active: root.openPanel === "media"
                onLeftClicked: root.togglePanel("media", nowPlaying)
            }
        }

        Clock {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            active: root.openPanel === "calendar"
            onLeftClicked: root.togglePanel("calendar", clock)
        }

        // Apps, drives, sound, connectivity, display, notifications (RightPanels)
        Row {
            id: rightGroup
            anchors.right: parent.right
            height: parent.height
            rightPadding: 10

            Repeater {
                id: rightIcons
                model: RightPanels.names

                Loader {
                    id: iconLoader

                    required property string modelData
                    readonly property var panel: RightPanels.all.find(p => p.name === modelData)

                    visible: panel.shown
                    height: parent.height
                    source: `modules/${panel.module}.qml`

                    Binding {
                        target: iconLoader.item
                        property: "slotWidth"
                        value: 30
                    }

                    Binding {
                        target: iconLoader.item
                        property: "active"
                        value: root.isOpen(iconLoader.modelData)
                    }

                    Connections {
                        target: iconLoader.item

                        function onLeftClicked(): void {
                            root.openRight(iconLoader.modelData, iconLoader);
                        }
                    }
                }
            }
        }
    }

    PanelHost {
        id: panelHost
        current: root.openPanel
        maxHeight: root.panelMaxHeight
        // The launcher's menus are only here while they're attached; the rest follow the
        // panels' setting
        attached: ["launcher", "screenshot", "wallpaper"].includes(current || shown) ? Theme.launcherAttached : Theme.panelsAttached
        panels: {
            const components = {};
            for (const [name, panel] of Object.entries(root.panels))
                components[name] = panel.component;
            return components;
        }
        onCloseRequested: root.closePanel()
    }

    // On the focused monitor only, and waiting while any panel is open
    NotificationPopups {
        id: popups
        shown: root.openPanel === "" && Hyprland.focusedMonitor?.name === root.screen.name
    }

    // After a display change, on every screen in case one has gone blank
    DisplayConfirm {
        id: displayConfirm
        screenName: root.screen.name
    }

    // The volume/brightness pop-up, when attached to the bar
    OsdBar {
        screenName: root.screen.name
    }

    // The panels, each made when it opens; a panel's own closeRequested comes through PanelHost
    Component {
        id: calendarPanel
        CalendarPanel {}
    }

    Component {
        id: systemPanel

        SystemPanel {
            tab: root.systemTab
            onTabRequested: name => root.systemTab = name
        }
    }

    Component {
        id: audioPanel
        AudioPanel {}
    }

    Component {
        id: connectivityPanel
        ConnectivityPanel {}
    }

    Component {
        id: mediaPanel
        MediaPanel {}
    }

    Component {
        id: controlPanel

        ControlCentrePanel {
            maxHeight: root.panelMaxHeight
            tab: root.controlTab
            onTabRequested: name => root.controlTab = name
        }
    }

    Component {
        id: notificationsPanel
        NotificationsPanel {}
    }

    Component {
        id: drivesPanel
        DrivesPanel {}
    }

    Component {
        id: appsPanel
        AppsPanel {}
    }

    // With Theme.launcherAttached, hanging under the clock: Super+Space, Print and the wallpaper
    // picker (Super+B, or Settings › Appearance)
    Component {
        id: launcherPanel
        LauncherContent {}
    }

    Component {
        id: screenshotPanel
        ScreenshotMenu {}
    }

    Component {
        id: wallpaperPanel
        WallpaperPicker {}
    }

    Component {
        id: displayPanel
        DisplayPanel {}
    }
}
