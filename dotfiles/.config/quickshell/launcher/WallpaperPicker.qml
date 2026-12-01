import QtQuick
import Quickshell.Io
import qs
import qs.components
import qs.services

// Opened with Super+B or from Settings › Appearance: thumbnails of ~/Pictures/wallpapers, with
// the current one marked. Type to filter by name; arrows or Tab/Shift+Tab move, Enter or a
// click sets it (see Wallpaper), Esc clears the search and then closes.
Item {
    id: root

    signal closeRequested

    readonly property string folder: `${Exec.home}/Pictures/wallpapers`
    // [{ name, path, current }], by name; `current` for the one the wallpaper is a copy of
    property var wallpapers: []
    property int selected: 0

    readonly property int columns: 3
    readonly property int cellHeight: 150

    readonly property string query: search.text.trim().toLowerCase()
    readonly property var results: query === "" ? wallpapers : wallpapers.filter(w => w.name.toLowerCase().includes(query))

    onResultsChanged: selected = 0
    onSelectedChanged: grid.positionViewAtIndex(selected, GridView.Contain)

    function apply(wallpaper): void {
        if (!wallpaper)
            return;
        closeRequested();
        Wallpaper.set(wallpaper.path);
    }

    implicitWidth: 612
    implicitHeight: body.implicitHeight

    // After the panel host has taken focus for itself, so typing goes to the search
    Component.onCompleted: Qt.callLater(search.focusInput)

    // One image per line, with a "*" before the one the current wallpaper (a copy in ~/.cache)
    // was copied from: the same size, then the same bytes
    Process {
        running: true
        command: ["sh", "-c", `size=$(stat -c %s "$1" 2>/dev/null); find "$2" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) \\( -size "\${size:-0}c" -exec cmp -s "$1" {} \\; -printf '*' -o -true \\) -printf '%p\\n'`, "sh", Wallpaper.path, root.folder]
        stdout: StdioCollector {
            onStreamFinished: {
                root.wallpapers = text.split("\n")
                    .filter(line => line !== "")
                    .map(line => {
                        const path = line.replace(/^\*/, "");
                        return { name: path.split("/").pop(), path: path, current: line.startsWith("*") };
                    })
                    .sort((a, b) => a.name.localeCompare(b.name));
                const current = root.wallpapers.findIndex(w => w.current);
                if (current >= 0)
                    root.selected = current;
            }
        }
    }

    Column {
        id: body
        width: parent.width
        spacing: 10

        SearchField {
            id: search
            width: parent.width
            placeholder: "Search wallpapers…"
            columns: root.columns
            onAccepted: root.apply(root.results[root.selected])
            onEscaped: root.closeRequested()
            onMoved: delta => root.selected = search.stepped(root.selected, delta, root.results.length)
        }

        GridView {
            id: grid
            width: parent.width
            // Up to three rows, shrinking for fewer wallpapers
            height: Math.max(1, Math.min(3, Math.ceil(root.results.length / root.columns))) * root.cellHeight
            cellWidth: width / root.columns
            cellHeight: root.cellHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.results

            PanelText {
                anchors.centerIn: parent
                visible: root.results.length === 0
                text: root.wallpapers.length === 0 ? `No images in ${root.folder}` : "No matching wallpapers"
                dim: true
            }

            delegate: Item {
                id: cell

                required property var modelData
                required property int index
                readonly property bool isSelected: index === root.selected
                readonly property bool isCurrent: modelData.current

                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 12
                    color: cell.isSelected || mouse.containsMouse ? Theme.surfaceHover : "transparent"

                    Rectangle {
                        id: frame
                        x: 6
                        y: 6
                        width: parent.width - 12
                        height: width * 9 / 16
                        radius: 8
                        color: Theme.surface
                        border.width: cell.isSelected ? 2 : 0
                        border.color: Theme.accent
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: frame.border.width
                            source: "file://" + cell.modelData.path
                            // Decode small, so big wallpapers don't load at full size
                            sourceSize.width: 400
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    PanelText {
                        anchors.top: frame.bottom
                        anchors.topMargin: 6
                        x: 8
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        // Check mark on the current one
                        text: (cell.isCurrent ? "\u{F012C} " : "") + cell.modelData.name.replace(/\.[^.]+$/, "")
                        color: cell.isSelected || cell.isCurrent ? Theme.accent : Theme.text
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.apply(cell.modelData)
                }
            }
        }
    }
}
