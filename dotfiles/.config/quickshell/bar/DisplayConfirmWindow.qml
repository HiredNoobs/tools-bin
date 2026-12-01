import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// The display confirmation for a screen whose bar is hidden or covered by a fullscreen window:
// in the overlay layer, where the bar's would be
PanelWindow {
    id: root

    required property ShellScreen modelData

    screen: modelData
    visible: confirm.shown || confirm.opacity > 0
    anchors.top: true
    margins.top: Theme.barTopMargin + Theme.barHeight + Theme.panelGap
    implicitWidth: confirm.width
    implicitHeight: Math.max(1, confirm.height)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-display-confirm"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    DisplayConfirm {
        id: confirm
        screenName: root.modelData.name
        floating: true
    }
}
