pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Which workspace ids belong to which monitor, read from Hyprland's workspace rules, and the
// workspaces each monitor lists (the bar, the overview). The Hyprland config
// (hypr/hyprland/workspaces.lua) gives each monitor its own 1-10 (main 1-10, second 11-20, ...)
// and is the single source of truth.
Singleton {
    id: root

    // Monitor name -> first id minus one, as the rules have it
    property var ruleOffsets: ({})
    // Monitor name -> first id minus one (0 for main, 10 for second, ...): the rules', or with
    // none (before they're read) the monitors numbered in order
    readonly property var offsets: {
        if (Object.keys(ruleOffsets).length > 0)
            return ruleOffsets;
        const numbered = {};
        Hyprland.monitors.values.forEach((monitor, index) => numbered[monitor.name] = index * 10);
        return numbered;
    }
    // The main monitor's name (the one with 1-10), "" before Hyprland has listed any
    readonly property string main: Object.keys(offsets).find(name => offsets[name] === 0) ?? ""
    // What each range is called, by offset / 10
    readonly property var titles: ["Main", "Second", "Third", "Fourth"]
    // The ranges in order: [{ monitor (its name), offset, title }]
    readonly property var ranges: Object.entries(offsets)
        .sort(([, a], [, b]) => a - b)
        .map(([monitor, offset]) => ({ monitor: monitor, offset: offset, title: titles[offset / 10] ?? monitor }))

    function offsetFor(monitorName: string): int {
        return offsets[monitorName] ?? 0;
    }

    // The workspaces a monitor lists: its own 1-5 always (null `workspace` for one that doesn't
    // exist), its 6-10 while they exist and are on it, then, marked `foreign`, the others on it
    // (another screen's range while that screen is unplugged, named ones like games).
    // [{ id, name (unique, for keeping delegates), label, workspace, foreign }]
    function entriesFor(monitorName: string): var {
        const offset = offsetFor(monitorName);
        const own = id => id > offset && id <= offset + 10;
        const existing = Hyprland.workspaces.values.filter(ws => !ws.name.startsWith("special:"));
        const here = existing.filter(ws => ws.monitor?.name === monitorName).sort((a, b) => a.id - b.id);
        const entries = [];
        for (let n = 1; n <= 5; n++) {
            const id = offset + n;
            entries.push({ id: id, name: String(id), label: String(n), workspace: existing.find(ws => ws.id === id) ?? null, foreign: false });
        }
        for (const ws of here.filter(ws => own(ws.id) && ws.id > offset + 5))
            entries.push({ id: ws.id, name: ws.name, label: numberOf(ws.id), workspace: ws, foreign: false });
        for (const ws of here.filter(ws => !own(ws.id)))
            entries.push({ id: ws.id, name: ws.name, label: ws.id > 0 ? numberOf(ws.id) : ws.name, workspace: ws, foreign: true });
        return entries;
    }

    // A workspace's range ("Main", "Second", …; "" past those) and its number in it (1-10)
    function titleOf(id: int): string {
        return titles[Math.floor((id - 1) / 10)] ?? "";
    }

    function numberOf(id: int): string {
        return String((id - 1) % 10 + 1);
    }

    function refresh(): void {
        query.read();
    }

    Component.onCompleted: refresh()

    ReadProcess {
        id: query
        command: ["hyprctl", "workspacerules", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = {};
                    for (const rule of JSON.parse(text)) {
                        const id = Number(rule.workspaceString);
                        if (rule.enabled === false || !rule.monitor || !Number.isInteger(id) || id < 1)
                            continue;
                        const offset = Math.floor((id - 1) / 10) * 10;
                        if (!(rule.monitor in result) || offset < result[rule.monitor])
                            result[rule.monitor] = offset;
                    }
                    root.ruleOffsets = result;
                } catch (e) {
                    root.ruleOffsets = {};
                }
            }
        }
    }

    // Ranges change when screens come and go, or the config reloads: Monitors reads the
    // monitors again after either
    Connections {
        target: Monitors

        function onMonitorsChanged(): void {
            root.refresh();
        }
    }
}
