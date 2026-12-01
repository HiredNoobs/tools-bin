pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Connected monitors and live changes to them through Hyprland's Lua (`hl.monitor`).
// `save()` writes the live layout to ~/.config/hypr/monitors.lua, which hyprland.lua loads.
// Changes that could leave a screen blank (resolution, scale, rotation, on/off, mirroring) are
// undone after 15 seconds unless kept (`keep()`), like other desktops' "Keep these settings?".
Singleton {
    id: root

    // [{ name, model, mode, modes, scale, x, y, width, height, logicalWidth, logicalHeight,
    //    disabled, mirrorOf, transform (0-7, 1/3 = 90°/270°), vrr }]
    property var monitors: []
    readonly property var enabledMonitors: monitors.filter(m => !m.disabled)
    property string lastError: ""

    readonly property string savedPath: `${Exec.configDir}/hypr/monitors.lua`
    property bool hasSaved: false
    // Each screen's scale and rotation in the saved layout: { name: { scale, transform } }
    property var savedSpecs: ({})
    // The main screen in the saved layout, "" when it names none
    property string savedMain: ""
    // The screen picked as main: the saved one, or one picked since the config last loaded; ""
    // when none is
    property string chosenMain: ""

    function parseSaved(text: string): var {
        const specs = {};
        for (const line of text.split("\n")) {
            const output = line.match(/^hl\.monitor\(\{.*\boutput = "([^"]*)"/);
            if (!output)
                continue;
            const scale = line.match(/\bscale = ([\d.]+)/);
            const transform = line.match(/\btransform = (\d+)/);
            specs[output[1]] = { scale: scale ? Number(scale[1]) : undefined, transform: transform ? Number(transform[1]) : undefined };
        }
        return specs;
    }

    readonly property var scales: [1, 1.25, 1.5, 2]
    // Finer steps for the settings window
    readonly property var allScales: [1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    // The layout to go back to while a risky change waits to be kept, and the seconds left
    property var revertTo: null
    property int revertIn: 0
    readonly property bool confirming: revertTo !== null

    // As a risky change is made: remember the layout (unless already waiting) and (re)start the
    // count
    function guard(): void {
        if (!revertTo)
            revertTo = monitors.map(m => specOf(m));
        revertIn = 15;
        countdown.restart();
    }

    function keep(): void {
        revertTo = null;
        countdown.stop();
    }

    function revert(): void {
        if (!revertTo)
            return;
        const specs = revertTo;
        revertTo = null;
        countdown.stop();
        // Turn screens on before any are turned off, so one always stays on. On ones say so:
        // hl.monitor merges, so a screen the change turned off would otherwise stay off
        const ordered = [...specs.filter(s => !s.disabled).map(s => Object.assign({ disabled: false }, s)), ...specs.filter(s => s.disabled)];
        change(() => ordered.map(spec => luaSpec(spec)).join("\n"));
    }

    function refresh(): void {
        query.running = true;
    }

    // A laptop's own screen, by its connector: eDP, or LVDS (older) or DSI (some thin ones)
    function isBuiltIn(name: string): bool {
        return /^(eDP|LVDS|DSI)/.test(name);
    }

    function byName(name: string): var {
        return monitors.find(m => m.name === name) ?? null;
    }

    // The first other enabled monitor, which arrangement is relative to
    function otherOf(name: string): var {
        return enabledMonitors.find(m => m.name !== name) ?? null;
    }

    // The hl.monitor call for a spec
    function luaSpec(spec: var): string {
        return `hl.monitor(${Exec.luaValue(spec)})`;
    }

    // Current settings of a monitor as an hl.monitor spec
    function specOf(monitor: var): var {
        return monitor.disabled ? { output: monitor.name, disabled: true } : enabledSpec(monitor);
    }

    // A monitor's settings as a spec that has it on. Mirror stated even when empty: hl.monitor
    // merges, so leaving it out wouldn't clear one.
    function enabledSpec(monitor: var): var {
        return { output: monitor.name, mode: monitor.mode, position: `${monitor.x}x${monitor.y}`, scale: monitor.scale, transform: monitor.transform, vrr: monitor.vrr ? 1 : 0, mirror: monitor.mirrorOf };
    }

    // `spec` for its screen, with the other enabled screens pinned as they are. Rules with an
    // automatic position (the default one in general.lua) are placed again whenever any monitor
    // changes, which can move a screen that wasn't touched. Their full settings are stated: a new
    // rule for one output with only a position would leave the rest (scale!) to Hyprland's
    // defaults.
    function pinnedLua(spec: var): string {
        const others = enabledMonitors.filter(m => m.name !== spec.output).map(m => luaSpec(enabledSpec(m)));
        return [...others, luaSpec(spec)].join("\n");
    }

    // A screen's settings with `changes`. hl.monitor merges into the output's existing rule, so
    // everything is stated: a leftover `disabled = true` or `mirror` would otherwise stick.
    function changeLua(monitor: var, changes: var): string {
        return pinnedLua(Object.assign(enabledSpec(monitor), { disabled: false }, changes));
    }

    // `risky`: undone unless kept (guard)
    function apply(name: string, changes: var, risky: bool): void {
        change(() => {
            const monitor = byName(name);
            if (!monitor)
                return "";
            if (risky)
                guard();
            return changeLua(monitor, changes);
        });
    }

    function setEnabled(name: string, on: bool): void {
        // Back on: preferred mode, placed automatically
        const spec = on ? { output: name, mode: "preferred", position: "auto", scale: 1, mirror: "", disabled: false } : { output: name, disabled: true };
        change(() => {
            if (!on && enabledMonitors.length <= 1) {
                lastError = "Can't turn off the only active screen";
                return "";
            }
            guard();
            return pinnedLua(spec);
        });
    }

    // Turning a screen off or back on to a known spec without asking to keep it (the laptop
    // screen when its lid closes and opens, see Lid)
    function setOffQuietly(name: string): void {
        change(() => pinnedLua({ output: name, disabled: true }));
    }

    function restoreQuietly(spec: var): void {
        change(() => pinnedLua(Object.assign({ disabled: false }, spec)));
    }

    function setMode(name: string, mode: string): void {
        apply(name, { mode: mode }, true);
    }

    function setScale(name: string, scale: real): void {
        apply(name, { scale: scale }, true);
    }

    function setTransform(name: string, transform: int): void {
        apply(name, { transform: transform }, true);
    }

    // Makes that screen the main one, with workspaces 1-10 (hypr/hyprland/workspaces.lua)
    function setMain(name: string): void {
        HyprLua.run(`require("hyprland.workspaces").set_main(${Exec.lua(name)})`, (ok, output) => {
            root.lastError = ok ? "" : output;
            if (ok)
                root.chosenMain = name;
            WorkspaceRanges.refresh();
        });
    }

    function setVrr(name: string, on: bool): void {
        apply(name, { vrr: on ? 1 : 0 }, false);
    }

    // Show the same picture as another screen ("" stops mirroring)
    function setMirror(name: string, target: string): void {
        apply(name, { mirror: target }, target !== "");
    }

    // Top-left corner in the layout, in logical pixels (from dragging in the settings window)
    function setPosition(name: string, x: int, y: int): void {
        apply(name, { position: `${Math.round(x)}x${Math.round(y)}`, mirror: "" }, false);
    }

    // relation: "left", "right", "above", "below" or "mirror", relative to otherOf(name), where
    // they both are when the change is made
    function arrange(name: string, relation: string): void {
        change(() => {
            const monitor = byName(name);
            const other = otherOf(name);
            if (!monitor || !other)
                return "";
            if (relation === "mirror") {
                guard();
                return changeLua(monitor, { mirror: other.name });
            }
            const positions = {
                "right": [other.x + other.logicalWidth, other.y],
                "left": [other.x - monitor.logicalWidth, other.y],
                "above": [other.x, other.y - monitor.logicalHeight],
                "below": [other.x, other.y + other.logicalHeight]
            };
            const [x, y] = positions[relation];
            return changeLua(monitor, { position: `${Math.round(x)}x${Math.round(y)}`, mirror: "" });
        });
    }

    // Which arrangement the monitor is currently in, for highlighting
    function relationOf(name: string): string {
        const monitor = byName(name);
        const other = otherOf(name);
        if (!monitor || !other)
            return "";
        if (monitor.mirrorOf === other.name)
            return "mirror";
        const near = (a, b) => Math.abs(a - b) < 2;
        if (near(monitor.x, other.x + other.logicalWidth))
            return "right";
        if (near(monitor.x + monitor.logicalWidth, other.x))
            return "left";
        if (near(monitor.y + monitor.logicalHeight, other.y))
            return "above";
        if (near(monitor.y, other.y + other.logicalHeight))
            return "below";
        return "";
    }

    // A laptop screen that's off is never saved off, as the next start may have no other
    // screen: while its closed lid has it off (Lid) it's saved as it was before, otherwise it's
    // left to the default rule. A main screen that was picked is saved too, so it stays main
    // however the screens are arranged later; without one, main stays the default.
    function save(): void {
        // Not a change that's waiting to be kept or undone
        if (confirming)
            return;
        const saved = m => {
            if (!m.disabled || !isBuiltIn(m.name))
                return luaSpec(specOf(m));
            if (Lid.laptopSpec?.output === m.name)
                return luaSpec(Lid.laptopSpec);
            return `-- ${m.name} is off, but left to the default rule (it may be the only screen next time)`;
        };
        const lines = [
            "-- Monitor layout saved from Quickshell (the display panel or Settings › Displays).",
            "-- Loaded by hyprland.lua after the repo's config; kept by the setup script's rsync.",
            "-- Delete this file (or use \"Use defaults\" in Quickshell) to go back to the default layout.",
            "",
            ...monitors.map(saved),
            ...(chosenMain ? ["", `require("hyprland.workspaces").main_screen = ${Exec.lua(chosenMain)}`] : []),
            ""
        ];
        savedFile.setText(lines.join("\n"));
        hasSaved = true;
    }

    function resetSaved(): void {
        Exec.run(`rm -f ${Exec.quote(savedPath)} && hyprctl reload`);
        hasSaved = false;
        refreshTimer.restart();
    }

    // Changes go one at a time, each made only once the one before has been applied and the
    // monitors read again: each states the other screens as they are (pinnedLua), so one worked
    // out earlier could undo the change before it (the lid closing just after a click in the
    // panel). `build()` gives the change's Lua, "" for nothing to do.
    property var queued: []
    property bool changing: false

    function change(build: var): void {
        queued = [...queued, build];
        nextChange();
    }

    function nextChange(): void {
        if (changing || queued.length === 0)
            return;
        const build = queued[0];
        queued = queued.slice(1);
        const lua = build();
        if (lua === "") {
            nextChange();
            return;
        }
        changing = true;
        HyprLua.run(lua, (ok, output) => {
            root.lastError = ok ? "" : output;
            repaintTimer.restart();
            settleTimer.restart();
        });
    }

    function read(json: string): void {
        try {
            parse(json);
        } catch (e) {
            lastError = "Couldn't read monitors";
        }
    }

    function parse(json: string): void {
        const all = JSON.parse(json);
        // mirrorOf is the mirrored monitor's id ("none" when not mirroring)
        const nameOfId = id => all.find(m => String(m.id) === String(id))?.name ?? "";

        monitors = all.map(m => {
            // Rotated by 90/270 degrees swaps width and height
            const rotated = m.transform % 2 === 1;
            const width = rotated ? m.height : m.width;
            const height = rotated ? m.width : m.height;
            return {
                name: m.name,
                model: [m.make, m.model].filter(part => part).join(" "),
                mode: `${m.width}x${m.height}@${m.refreshRate.toFixed(2)}`,
                // "1920x1080@59.98Hz" -> "1920x1080@59.98", duplicates removed
                modes: [...new Set(m.availableModes.map(mode => mode.replace(/Hz$/, "")))],
                scale: m.scale,
                x: m.x,
                y: m.y,
                width: width,
                height: height,
                logicalWidth: width / m.scale,
                logicalHeight: height / m.scale,
                disabled: m.disabled,
                mirrorOf: m.mirrorOf === "none" ? "" : nameOfId(m.mirrorOf),
                transform: m.transform,
                vrr: m.vrr
            };
        });
    }

    Component.onCompleted: refresh()

    Process {
        id: query
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.read(text)
        }
    }

    // The monitors read once a change has been applied; the next change is made after that
    Timer {
        id: settleTimer
        interval: 300
        onTriggered: settledQuery.running = true
    }

    Process {
        id: settledQuery
        command: query.command
        stdout: StdioCollector {
            onStreamFinished: root.read(text)
        }
        onRunningChanged: {
            if (!running) {
                root.changing = false;
                root.nextChange();
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            // A config reload (Hyprland does one whenever monitors.lua is written) starts again
            // from the saved layout, main screen included
            if (event.name === "configreloaded")
                savedFile.reload();
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2", "configreloaded"].includes(event.name))
                refreshTimer.restart();
        }
    }

    // After a layout change Hyprland can leave the other screen (wallpaper and bar) drawn in its
    // old place until the next input event; a renderer reload repaints every screen
    Timer {
        id: repaintTimer
        interval: 400
        onTriggered: Hyprland.dispatch("hl.dsp.force_renderer_reload()")
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            if (--root.revertIn <= 0)
                root.revert();
        }
    }

    Timer {
        id: refreshTimer
        interval: 300
        onTriggered: root.refresh()
    }

    FileView {
        id: savedFile
        path: root.savedPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.hasSaved = true;
            root.savedSpecs = root.parseSaved(text());
            root.savedMain = text().match(/^require\("hyprland\.workspaces"\)\.main_screen = "([^"]*)"$/m)?.[1] ?? "";
            root.chosenMain = root.savedMain;
        }
        onLoadFailed: {
            root.hasSaved = false;
            root.savedSpecs = {};
            root.savedMain = "";
            root.chosenMain = "";
        }
    }
}
