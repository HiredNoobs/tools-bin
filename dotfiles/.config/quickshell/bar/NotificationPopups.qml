import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.components
import qs.services

// Notification popups under the right end of the bar, attached like the panels.
// New ones slide in at the top; Notifications decides when each one goes.
Item {
    id: root

    // Set by the bar: the focused monitor's bar, with no panel open
    property bool shown: true

    readonly property bool attached: Theme.popupsAttached
    // The curves joining it to the bar. It also stays this far in from the bar's end, so the
    // right-hand curve meets the bar's straight edge rather than its rounded corner.
    readonly property real fillet: attached ? Theme.radius : 0
    readonly property bool open: shown && Notifications.popups.length > 0
    // Actually on screen: the bar is up, and no fullscreen window covers it (the popups are in
    // the bar's layer). While none is, Notifications holds their timeouts.
    readonly property bool seen: open && (QsWindow.window?.visible ?? false) && !(Hyprland.focusedMonitor?.activeWorkspace?.hasFullscreen ?? false)
    readonly property int padding: 10
    // Notification id -> notification for each card in the list, including the ones fading out
    property var held: ({})

    // Keeps a ListModel in step with Notifications.popups, so only the popups that come and go
    // animate (replacing a plain array model would rebuild every card)
    function sync(): void {
        const popups = Notifications.popups;
        // The last popup going: the cards stay while the stack closes around them, as the
        // panels' content does, and are cleared once it has
        if (popups.length === 0) {
            clearAfterClose.restart();
            return;
        }
        clearAfterClose.stop();
        const ids = popups.map(n => n.id);
        const listed = [];
        for (let i = 0; i < popupModel.count; i++)
            listed.push(popupModel.get(i).nid);
        // A card removed below fades out still showing its notification, so `held` keeps the
        // listed ones until the next sync, and drops the ones removed last time
        const kept = {};
        for (const id of listed)
            kept[id] = held[id];
        for (const notification of popups) {
            if (!listed.includes(notification.id))
                kept[notification.id] = notification;
        }
        held = kept;
        for (let i = listed.length - 1; i >= 0; i--) {
            if (!ids.includes(listed[i]))
                popupModel.remove(i);
        }
        ids.forEach((id, index) => {
            if (!listed.includes(id))
                popupModel.insert(index, { nid: id });
        });
    }

    x: parent.width - width - fillet
    y: Theme.barHeight + (attached ? 0 : Theme.panelGap)
    width: 400 + 2 * fillet
    height: open ? list.contentHeight + 2 * padding : 0
    opacity: open ? 1 : 0

    Behavior on height {
        NumberAnimation { duration: Theme.panelAnimDuration; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: Theme.panelAnimDuration }
    }

    Component.onCompleted: sync()

    // Tells Notifications the popups are on screen: as soon as they are, then four times a second
    Timer {
        interval: 250
        repeat: true
        running: root.seen
        triggeredOnStart: true
        onTriggered: Notifications.popupsSeenAt = Date.now()
    }

    Connections {
        target: Notifications
        function onPopupsChanged() {
            root.sync();
        }
    }

    ListModel {
        id: popupModel
    }

    Timer {
        id: clearAfterClose
        interval: Theme.panelAnimDuration
        onTriggered: {
            popupModel.clear();
            root.held = {};
        }
    }

    PanelBackground {
        anchors.fill: parent
        attached: root.attached
    }

    Item {
        x: root.fillet
        width: parent.width - 2 * root.fillet
        height: parent.height
        clip: true

        ListView {
            id: list

            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            height: contentHeight
            interactive: false
            spacing: 8
            model: popupModel

            delegate: NotificationCard {
                required property int nid

                width: list.width
                notification: root.held[nid] ?? null
                maxBodyLines: 4
                onHoveredChanged: {
                    if (hovered)
                        Notifications.hovered = notification;
                    else if (Notifications.hovered === notification)
                        Notifications.hovered = null;
                }
                // Destroyed under the mouse (e.g. its screen unplugged): let its timeout run
                Component.onDestruction: {
                    if (hovered && Notifications.hovered === notification)
                        Notifications.hovered = null;
                }
            }

            add: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
                    NumberAnimation { property: "x"; from: 40; to: 0; duration: 250; easing.type: Easing.OutCubic }
                }
            }
            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: 150 }
            }
            // Also finishes any slide-in that a newer popup interrupted, which would otherwise
            // leave that card half faded
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; to: 1; duration: 200 }
                NumberAnimation { property: "x"; to: 0; duration: 200 }
            }
        }
    }
}
