import QtQuick
import qs

// The search box at the top of the launcher's menus, the overview and the settings window: a
// magnifier, the text and a placeholder. Esc clears the text first, then (empty) emits `escaped`,
// which closes whatever it's in; Enter emits `accepted` (with Shift held or not). With `columns`
// set it also moves a selection through a grid of that many columns (1 for a list): Up/Down by a
// row, Tab/Backtab by one, Left/Right by one in a grid while the text is empty (they edit it
// otherwise), PageUp/PageDown by `pageRows` rows; each emits `moved`, and `stepped()` keeps the
// owner's index within its list. Other keys go to `keyPressed` first, for anything else the box
// needs (accept the event to keep it).
Rectangle {
    id: root

    property alias text: input.text
    property string placeholder: ""
    // 0: no movement keys of its own
    property int columns: 0
    property int pageRows: 0
    property alias pixelSize: input.font.pixelSize
    // An accent border while typing (the overview's, on its darker background)
    property bool focusBorder: false
    readonly property alias inputFocus: input.activeFocus
    // Typing goes here when its window first shows (the settings window's)
    property alias startFocused: input.focus

    signal accepted(bool shift)
    signal escaped
    signal moved(int delta)
    signal keyPressed(var event)

    function focusInput(): void {
        input.forceActiveFocus();
    }

    function selectAll(): void {
        input.selectAll();
    }

    // The index `delta` on from `index`, kept within a list of `count`
    function stepped(index: int, delta: int, count: int): int {
        return Math.max(0, Math.min(count - 1, index + delta));
    }

    // How far a key moves the selection, 0 for a key that doesn't move it here
    function stepFor(key: int): int {
        if (columns === 0)
            return 0;
        // In a list, or with text to edit, Left and Right edit it
        const sideways = columns > 1 && input.text === "";
        switch (key) {
        case Qt.Key_Up:
            return -columns;
        case Qt.Key_Down:
            return columns;
        case Qt.Key_Backtab:
            return -1;
        case Qt.Key_Tab:
            return 1;
        case Qt.Key_Left:
            return sideways ? -1 : 0;
        case Qt.Key_Right:
            return sideways ? 1 : 0;
        case Qt.Key_PageUp:
            return -columns * pageRows;
        case Qt.Key_PageDown:
            return columns * pageRows;
        }
        return 0;
    }

    implicitWidth: 320
    implicitHeight: 44
    radius: 12
    color: Theme.surface
    border.width: focusBorder && input.activeFocus ? 2 : 0
    border.color: Theme.accent

    PanelText {
        anchors.verticalCenter: parent.verticalCenter
        x: 16
        text: "\u{F002}"
        dim: true
    }

    TextInput {
        id: input
        anchors.verticalCenter: parent.verticalCenter
        x: 44
        width: parent.width - 60
        color: Theme.text
        selectionColor: Theme.accent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        clip: true

        PanelText {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: root.placeholder
            dim: true
        }

        Keys.onPressed: event => {
            const step = root.stepFor(event.key);
            if (step !== 0) {
                root.moved(step);
            } else if (event.key === Qt.Key_Escape) {
                if (input.text !== "")
                    input.text = "";
                else
                    root.escaped();
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.accepted((event.modifiers & Qt.ShiftModifier) !== 0);
            } else {
                event.accepted = false;
                root.keyPressed(event);
                return;
            }
            event.accepted = true;
        }
    }
}
