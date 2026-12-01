import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components
import qs.services

// Super+Tab: every monitor's workspaces as live miniatures (Main row, Second row), shown on the
// focused monitor. Click a workspace to go there or a window to focus it; drag a window onto
// another workspace (either row) to move it there, to the left or right of the window it's
// dropped on, or onto another window of its own workspace to swap them (the overview stays
// open). Keyboard: arrows move the selection (Tab/Shift+Tab through every workspace in turn),
// Enter goes there, 1-9/0 jump within the selected row, typing searches windows (then the arrows
// step through the matches and Enter focuses the selected one), Esc clears the search and then
// closes.
PanelWindow {
    id: root

    property bool open: false
    property string targetScreen: ""
    property int selectedRow: 0
    property int selectedIndex: 0

    readonly property string filter: search.text.trim()
    // While searching: the matching windows in row and tile order, and which one is selected
    readonly property var matches: {
        if (filter === "")
            return [];
        const text = filter.toLowerCase();
        const found = [];
        for (const row of rows) {
            for (const entry of row.entries) {
                for (const t of entry.workspace?.toplevels.values ?? []) {
                    if (Windows.matches(t, text))
                        found.push(t);
                }
            }
        }
        return found;
    }
    property int selectedMatch: 0
    readonly property var selectedWindow: matches[Math.min(selectedMatch, matches.length - 1)] ?? null

    onFilterChanged: selectedMatch = 0

    // Window being dragged, where the pointer is, and the workspace miniature it's over
    property HyprlandToplevel draggedWindow: null
    property point dragPosition
    property var dropTarget: null

    // One per monitor by role:
    // [{ title, monitor, offset, entries: [{ id, label, workspace, foreign }] }]
    readonly property var rows: {
        const offsets = WorkspaceRanges.offsets;
        const monitors = Hyprland.monitors.values;
        let named = Object.entries(offsets).map(([name, offset]) => ({ name: name, offset: offset }));
        // No workspace rules: just number the monitors in order
        if (named.length === 0)
            named = monitors.map((m, index) => ({ name: m.name, offset: index * 10 }));
        named.sort((a, b) => a.offset - b.offset);

        const existing = Hyprland.workspaces.values.filter(ws => !ws.name.startsWith("special:"));

        return named.map(({ name, offset }) => {
            const monitor = monitors.find(m => m.name === name) ?? null;
            const own = id => id > offset && id <= offset + 10;
            const entries = [];
            for (let n = 1; n <= 10; n++) {
                const id = offset + n;
                const workspace = existing.find(ws => ws.id === id) ?? null;
                if (n <= 5 || workspace)
                    entries.push({ id: id, label: String(n), workspace: workspace, foreign: false });
            }
            // From another range but sitting here (e.g. the second screen's while it's unplugged)
            existing.filter(ws => ws.monitor === monitor && !own(ws.id)).sort((a, b) => a.id - b.id).forEach(ws => entries.push({
                id: ws.id,
                label: ws.id > 0 ? WorkspaceRanges.numberOf(ws.id) : ws.name,
                workspace: ws,
                foreign: true
            }));
            return { title: WorkspaceRanges.titles[offset / 10] ?? name, monitor: monitor, offset: offset, entries: entries };
        });
    }

    readonly property int maxTiles: Math.max(1, ...rows.map(row => row.entries.length))

    function toggle(): void {
        if (open)
            close();
        else
            show();
    }

    function show(): void {
        targetScreen = Screens.focusedName();
        Hyprland.refreshToplevels();
        search.text = "";
        // Start on the current workspace
        selectedRow = 0;
        selectedIndex = 0;
        const current = Hyprland.focusedWorkspace?.id;
        rows.forEach((row, r) => row.entries.forEach((entry, i) => {
            if (entry.id === current) {
                selectedRow = r;
                selectedIndex = i;
            }
        }));
        open = true;
        search.focusInput();
    }

    function close(): void {
        open = false;
        draggedWindow = null;
    }

    // Moves a dragged window to the workspace it was dropped on, without following it, next to
    // the window it was dropped beside, on the side shown; dropped on another window of its own
    // workspace, the two swap places (hypr/hyprland/shell.lua)
    function drop(toplevel: HyprlandToplevel): void {
        // Read the drop target before ending the drag, which clears it
        const target = dropTarget;
        const workspaceId = target?.workspaceId;
        const beside = target?.dropWindow ?? null;
        const side = target?.dropSide ?? "";
        draggedWindow = null;
        dropTarget = null;
        if (!target)
            return;
        const window = Exec.lua(`0x${toplevel.address}`);
        const other = beside ? Exec.lua(`0x${beside.address}`) : "nil";

        if (side === "swap")
            runLua(`require("hyprland.shell").swap_windows(${window}, ${other})`);
        else if (workspaceId !== toplevel.workspace?.id)
            runLua(`require("hyprland.shell").move_window(${window}, ${Exec.workspace(workspaceId)}, ${other}, ${Exec.lua(side)})`);
        // Window positions in the miniatures come from Hyprland's window list
        refreshTimer.restart();
    }

    // In order through HyprLua, so a second drop right after the first isn't lost
    function runLua(lua: string): void {
        HyprLua.run(lua, () => root.reclaimKeyboard());
    }

    Timer {
        id: refreshTimer
        interval: 250
        onTriggered: Hyprland.refreshToplevels()
    }

    function goToWorkspace(id: int): void {
        Windows.goToWorkspace(id);
        close();
    }

    function focusWindow(toplevel: HyprlandToplevel): void {
        Windows.focus(toplevel);
        close();
    }

    function moveSelection(dRow: int, dIndex: int): void {
        // While searching, any arrow steps through the matching windows
        if (filter !== "") {
            if (matches.length > 0)
                selectedMatch = (selectedMatch + (dRow + dIndex) + matches.length) % matches.length;
            return;
        }
        selectedRow = Math.max(0, Math.min(rows.length - 1, selectedRow + dRow));
        const count = rows[selectedRow].entries.length;
        selectedIndex = Math.max(0, Math.min(count - 1, selectedIndex + dIndex));
    }

    // Tab / Shift+Tab: the next or previous workspace across all rows, wrapping round; while
    // searching, the next or previous matching window
    function cycle(step: int): void {
        if (filter !== "") {
            moveSelection(0, step);
            return;
        }
        const flat = [];
        rows.forEach((row, r) => row.entries.forEach((_, i) => flat.push([r, i])));
        const position = flat.findIndex(([r, i]) => r === selectedRow && i === selectedIndex);
        [selectedRow, selectedIndex] = flat[(position + step + flat.length) % flat.length];
    }

    // Enter: the selected matching window while searching, otherwise the selected workspace
    function activate(): void {
        if (filter !== "") {
            if (selectedWindow)
                focusWindow(selectedWindow);
            return;
        }
        const entry = rows[selectedRow]?.entries[selectedIndex];
        if (entry)
            goToWorkspace(entry.id);
    }

    screen: Screens.byName(targetScreen)
    visible: open
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.alpha(Theme.background, 0.88)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-overview"
    // On demand rather than exclusive: Hyprland only lets the pointer reach an exclusive layer,
    // which would stop clicks on the other monitors' backdrops. Exclusive for a moment to take
    // the keyboard back after a drop, whose focus changes hand it to a window.
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : reclaiming ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    property bool reclaiming: false

    function reclaimKeyboard(): void {
        reclaiming = true;
        reclaimTimer.restart();
    }

    Timer {
        id: reclaimTimer
        interval: 100
        onTriggered: root.reclaiming = false
    }

    // The other monitors are dimmed too; clicking them closes the overview
    Backdrops {
        shown: root.open
        exclude: root.targetScreen
        color: root.color
        namespace: "quickshell-overview-backdrop"
        onClicked: root.close()
    }

    // Clicking the backdrop closes the overview
    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Column {
        id: content
        anchors.centerIn: parent
        spacing: 18

        readonly property real tileWidth: Math.min(280, (root.width - 160 - (root.maxTiles - 1) * 14) / root.maxTiles)

        SearchField {
            id: search
            anchors.horizontalCenter: parent.horizontalCenter
            width: 420
            height: 40
            radius: 20
            color: Theme.panelBackground
            focusBorder: true
            placeholder: "Search windows…"
            onAccepted: root.activate()
            onEscaped: root.close()
            onKeyPressed: event => {
                switch (event.key) {
                case Qt.Key_Left:
                    root.moveSelection(0, -1);
                    break;
                case Qt.Key_Right:
                    root.moveSelection(0, 1);
                    break;
                case Qt.Key_Up:
                    root.moveSelection(-1, 0);
                    break;
                case Qt.Key_Down:
                    root.moveSelection(1, 0);
                    break;
                case Qt.Key_Tab:
                    root.cycle(1);
                    break;
                case Qt.Key_Backtab:
                    root.cycle(-1);
                    break;
                default:
                    // Number keys jump within the selected row, unless typing a search
                    if (search.text === "" && event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                        const n = event.key === Qt.Key_0 ? 10 : event.key - Qt.Key_0;
                        root.goToWorkspace((root.rows[root.selectedRow]?.offset ?? 0) + n);
                        break;
                    }
                    return;
                }
                event.accepted = true;
            }
        }

        Repeater {
            model: root.rows

            Column {
                id: rowColumn

                required property var modelData
                required property int index

                spacing: 8

                PanelSection {
                    text: rowColumn.modelData.title
                }

                Row {
                    spacing: 14

                    Repeater {
                        model: rowColumn.modelData.entries

                        Row {
                            id: tile

                            required property var modelData
                            required property int index

                            spacing: 14

                            // Before the first workspace from another range
                            Rectangle {
                                visible: tile.modelData.foreign && (tile.index === 0 || !rowColumn.modelData.entries[tile.index - 1].foreign)
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2
                                height: preview.height * 0.6
                                radius: 1
                                color: Theme.subtext
                            }

                            WorkspacePreview {
                                id: preview
                                width: content.tileWidth
                                workspaceId: tile.modelData.id
                                label: tile.modelData.label
                                workspace: tile.modelData.workspace
                                monitor: rowColumn.modelData.monitor
                                current: Hyprland.focusedWorkspace?.id === tile.modelData.id
                                selected: root.filter === "" && root.selectedRow === rowColumn.index && root.selectedIndex === tile.index
                                filter: root.filter
                                selectedWindow: root.selectedWindow
                                live: root.open
                                onClicked: root.goToWorkspace(tile.modelData.id)
                                onWindowClicked: toplevel => root.focusWindow(toplevel)
                                onWindowDragged: (toplevel, position) => {
                                    root.draggedWindow = toplevel;
                                    root.dragPosition = position;
                                }
                                onWindowDropped: toplevel => root.drop(toplevel)

                                // The drop target while a window is dragged over it
                                draggedWindow: root.draggedWindow
                                dragPoint: root.dragPosition
                                onDragOverChanged: {
                                    if (dragOver)
                                        root.dropTarget = preview;
                                    else if (root.dropTarget === preview)
                                        root.dropTarget = null;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Follows the pointer while dragging a window, showing its live capture
    Rectangle {
        visible: root.draggedWindow !== null
        x: root.dragPosition.x - width / 2
        y: root.dragPosition.y - height / 2
        width: 200
        height: 120
        radius: 8
        color: Theme.panelBackground
        border.width: 2
        border.color: Theme.accent
        opacity: 0.9

        ScreencopyView {
            anchors.fill: parent
            anchors.margins: 3
            captureSource: root.draggedWindow?.wayland ?? null
            live: root.draggedWindow !== null
            constraintSize: Qt.size(width * 2, height * 2)
        }
    }
}
