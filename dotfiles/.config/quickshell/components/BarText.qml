import QtQuick
import qs

// A bar label with the bar's shared padding, colours and hover behaviour
Text {
    id: root

    // Its panel is open
    property bool active: false
    readonly property alias hovered: mouse.containsMouse

    signal leftClicked

    // Fixed width with the glyph centred (0 = fit the text), so an icon that changes glyph
    // (e.g. the bell during Do Not Disturb) can't shift its neighbours
    property int slotWidth: 0

    width: slotWidth > 0 ? slotWidth : implicitWidth
    height: parent ? parent.height : Theme.barHeight
    leftPadding: slotWidth > 0 ? 0 : 5
    rightPadding: slotWidth > 0 ? 0 : 5
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    // Colour when not open or hovered (e.g. the Arch logo showing low battery)
    property color restingColour: Theme.text

    color: active || hovered ? Theme.accent : restingColour

    Behavior on color {
        ColorAnimation { duration: Theme.animDuration }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.leftClicked()
    }
}
