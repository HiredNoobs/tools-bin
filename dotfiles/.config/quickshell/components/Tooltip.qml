import QtQuick
import Quickshell
import qs

// Popup below `target` showing `text`
PopupWindow {
    id: root

    required property Item target
    property string text: ""

    anchor.item: target
    anchor.rect.width: target.width
    anchor.rect.height: target.height + 6
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom

    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 12
    color: "transparent"
    visible: true

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: Theme.background

        Text {
            id: label
            anchors.centerIn: parent
            text: root.text
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
        }
    }
}
