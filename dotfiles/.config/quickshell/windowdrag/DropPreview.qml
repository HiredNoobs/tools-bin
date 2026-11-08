import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// Where a tiled window being dragged will land, outlined on the screen it's on and click-through.
// Hyprland's drop_preview.lua sends the box: `custom>>droppreview>>x,y,w,h`, or no box to clear it.
Scope {
    id: root

    // In layout coordinates, kept while the outline fades out
    property rect box
    property bool shown: false

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            const prefix = "droppreview>>";
            if (event.name !== "custom" || !event.data.startsWith(prefix))
                return;
            const values = event.data.slice(prefix.length).split(",").map(Number);
            root.shown = values.length === 4;
            if (root.shown)
                root.box = Qt.rect(...values);
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window

            required property ShellScreen modelData
            readonly property bool holdsBox: {
                const x = root.box.x + root.box.width / 2 - modelData.x;
                const y = root.box.y + root.box.height / 2 - modelData.y;
                return x >= 0 && x < modelData.width && y >= 0 && y < modelData.height;
            }

            screen: modelData
            visible: outline.opacity > 0
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-drop-preview"

            Rectangle {
                id: outline

                property rect area: Qt.rect(root.box.x - window.modelData.x, root.box.y - window.modelData.y, root.box.width, root.box.height)

                x: area.x
                y: area.y
                width: area.width
                height: area.height
                radius: Theme.radius
                color: Qt.alpha(Theme.accent, 0.15)
                border.color: Theme.accent
                border.width: 2
                opacity: root.shown && window.holdsBox ? 1 : 0

                // Glides between spots, but appears where it is
                Behavior on area {
                    enabled: outline.opacity > 0
                    PropertyAnimation {
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 120
                    }
                }
            }
        }
    }
}
