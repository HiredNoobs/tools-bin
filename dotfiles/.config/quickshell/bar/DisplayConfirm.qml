import QtQuick
import qs
import qs.components
import qs.services

// "Keep these display settings?" under the clock on every screen, after a change that could
// blank one (Monitors.guard) from the settings window or the display panel. Going back happens
// by itself when the count runs out. Each bar has one; where the bar is hidden or covered by a
// fullscreen window, a `floating` one in a window of its own (DisplayConfirmWindow) shows
// instead, in the same place.
Rectangle {
    id: root

    required property string screenName
    property bool floating: false
    readonly property bool shown: Monitors.confirming && Screens.barSeen(screenName) !== floating

    x: (parent.width - width) / 2
    y: floating ? 0 : Theme.barHeight + Theme.panelGap
    width: row.implicitWidth + 32
    // Full height while it fades out, and 0 once hidden so the bar's input mask lets clicks
    // through where it was
    height: visible ? row.implicitHeight + 24 : 0
    radius: Theme.radius
    color: Theme.panelBackground
    border.width: 2
    border.color: Theme.warning
    opacity: shown ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        NumberAnimation { duration: Theme.panelAnimDuration }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 12

        PanelText {
            anchors.verticalCenter: parent.verticalCenter
            text: `${Theme.displayIcon}  Keep these display settings? Going back in ${Monitors.revertIn} s`
        }

        PanelButton {
            anchors.verticalCenter: parent.verticalCenter
            label: "Go back"
            onClicked: Monitors.revert()
        }

        PanelButton {
            anchors.verticalCenter: parent.verticalCenter
            label: "Keep"
            highlighted: true
            onClicked: Monitors.keep()
        }
    }
}
