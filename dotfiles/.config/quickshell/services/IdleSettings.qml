pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Idle timeouts for Settings › Power and idle: lock, screen off and suspend, each on battery
// and on AC, in seconds (0 = never). The defaults are the dotfiles' hypridle.conf; changes are
// written to ~/.config/hypr/hypridle.local.conf (this machine's own, like monitors.lua), which
// hyprland.lua's autostart runs hypridle with when it exists, and hypridle is restarted to
// pick them up. Resetting everything deletes the local file. The local file carries a copy of
// hypridle.conf's general { } block (how to lock, what to do around sleep) and its listeners'
// commands; when either has changed since (a dotfiles update), it's written again at start.
Singleton {
    id: root

    readonly property string defaultPath: `${Exec.configDir}/hypr/hypridle.conf`
    readonly property string localPath: `${Exec.configDir}/hypr/hypridle.local.conf`

    readonly property var kinds: ["lock", "screen", "suspend"]
    // { lock: { battery, ac }, screen: {…}, suspend: {…} }
    property var defaults: ({})
    // What each kind does, as hypridle.conf's listeners have it: { lock: { run, resume }, … }
    property var actions: ({})
    property var values: ({})
    // The default config's general { } block, copied into the local one ("" until read), and the
    // local file as last read or written
    property string generalBlock: ""
    property string localText: ""
    property bool hasLocal: false
    property bool defaultLoaded: false
    property bool localLoaded: false

    function get(kind: string, power: string): int {
        return values[kind]?.[power] ?? 0;
    }

    function isCustom(kind: string): bool {
        return get(kind, "battery") !== (defaults[kind]?.battery ?? 0) || get(kind, "ac") !== (defaults[kind]?.ac ?? 0);
    }

    function set(kind: string, power: string, seconds: int): void {
        const values = Object.assign({}, root.values);
        values[kind] = Object.assign({}, values[kind], { [power]: seconds });
        root.values = values;
        apply();
    }

    function reset(kind: string): void {
        const values = Object.assign({}, root.values);
        values[kind] = Object.assign({}, defaults[kind]);
        root.values = values;
        apply();
    }

    // Writes the local config (or deletes it when nothing differs) and restarts hypridle. One
    // change at a time: one made while hypridle is still restarting waits for it (the newest
    // wins), so a delete can't land after a newer write (or the other way round). The file is
    // written as its restart starts, straight away (blockWrites), so it's there for hypridle.
    // The restart deletes $2 if given, then runs $1 (hypridle's exec_cmd) once the old hypridle
    // has gone, so the new one can take the ScreenSaver D-Bus name it held (apps' idle inhibit).
    function apply(): void {
        const restart = `[ -z "$2" ] || rm -f "$2"; pkill -x hypridle; for try in $(seq 50); do pgrep -x hypridle >/dev/null || break; sleep 0.1; done; hyprctl dispatch "$1"`;
        const custom = kinds.some(kind => isCustom(kind));
        hasLocal = custom;
        if (custom) {
            const text = generate();
            hypridle.enqueue({
                command: ["sh", "-c", restart, "sh", `hl.dsp.exec_cmd(${Exec.lua("hypridle -c " + Exec.quote(localPath))})`, ""],
                started: () => {
                    localFile.write(text);
                    root.localText = text;
                }
            });
        } else {
            hypridle.enqueue({
                command: ["sh", "-c", restart, "sh", `hl.dsp.exec_cmd("hypridle")`, localPath],
                done: () => localFile.deleted()
            });
        }
    }

    // At start, once both files are read: a local file made from an older hypridle.conf (its
    // general block or its commands since changed by a dotfiles update) is written again, its
    // timeouts unchanged
    function checkLocal(): void {
        if (defaultLoaded && localLoaded && hasLocal && generalBlock !== "" && localText !== generate())
            apply();
    }

    function generalOf(text: string): string {
        return text.match(/^general\s*\{[\s\S]*?^\}/m)?.[0] ?? "";
    }

    // A hypridle config's listeners: [{ kind, battery, timeout, run, resume }], those that
    // lock, turn the screen off or suspend
    function listeners(text: string): var {
        // Up to the block's own closing brace, on a line of its own (commands contain braces)
        const blocks = text.match(/^listener\s*\{[\s\S]*?^\}/gm) ?? [];
        return blocks.map(block => {
            const run = block.match(/on-timeout\s*=\s*(.*)/)?.[1].trim() ?? "";
            return {
                kind: run.includes("lock-session") ? "lock" : run.includes("dpms") ? "screen" : run.includes("suspend") ? "suspend" : "",
                battery: /condition_cmd\s*=\s*!\s*systemd-ac-power/.test(block),
                timeout: parseInt(block.match(/timeout\s*=\s*(\d+)/)?.[1] ?? "0"),
                run: run,
                resume: block.match(/on-resume\s*=\s*(.*)/)?.[1].trim() ?? ""
            };
        }).filter(listener => listener.kind !== "");
    }

    // { lock: { battery, ac }, … } from a hypridle config
    function parse(text: string): var {
        const result = { lock: { battery: 0, ac: 0 }, screen: { battery: 0, ac: 0 }, suspend: { battery: 0, ac: 0 } };
        for (const listener of listeners(text))
            result[listener.kind][listener.battery ? "battery" : "ac"] = listener.timeout;
        return result;
    }

    // { lock: { run, resume }, … } from a hypridle config, for the kinds it has
    function parseActions(text: string): var {
        const result = {};
        for (const listener of listeners(text))
            result[listener.kind] = { run: listener.run, resume: listener.resume };
        return result;
    }

    // The local config: the default's general block, and a listener for each timeout set, doing
    // what the default's listeners of that kind do (none for a kind it has no listener for)
    function generate(): string {
        const names = { lock: "Lock", screen: "Screen off", suspend: "Suspend" };
        const lines = [
            "# Idle timeouts set in Quickshell's settings window (Power and idle). hypridle runs",
            "# with this file instead of hypridle.conf while it exists; delete it (or reset the",
            "# timeouts in settings) to go back to hypridle.conf. This machine's own, not in the repo.",
            "",
            root.generalBlock,
            ""
        ];
        for (const kind of kinds) {
            for (const power of ["battery", "ac"]) {
                const seconds = get(kind, power);
                const action = actions[kind];
                if (seconds <= 0 || !action)
                    continue;
                lines.push(`# ${names[kind]} after ${seconds / 60} minutes ${power === "battery" ? "on battery" : "plugged in"}`);
                lines.push("listener {");
                lines.push(`    timeout = ${seconds}`);
                // Checked each minute, so plugging in or out while idle is noticed
                lines.push(`    condition_cmd = ${power === "battery" ? "! " : ""}systemd-ac-power`);
                lines.push("    condition_retry = 60");
                lines.push(`    on-timeout = ${action.run}`);
                if (action.resume !== "")
                    lines.push(`    on-resume = ${action.resume}`);
                lines.push("}", "");
            }
        }
        return lines.join("\n");
    }

    FileView {
        id: defaultFile
        path: root.defaultPath
        printErrors: false
        onLoaded: {
            root.defaults = root.parse(text());
            root.actions = root.parseActions(text());
            root.generalBlock = root.generalOf(text());
            if (!root.hasLocal)
                root.values = root.defaults;
            root.defaultLoaded = true;
            root.checkLocal();
        }
    }

    DeletableFile {
        id: localFile
        path: root.localPath
        printErrors: false
        onLoaded: {
            // Only the first read: later ones are this writing it
            if (root.localLoaded)
                return;
            root.hasLocal = true;
            root.values = root.parse(text());
            root.localText = text();
            root.localLoaded = true;
            root.checkLocal();
        }
        onLoadFailed: {
            root.hasLocal = false;
            root.localLoaded = true;
        }
    }

    // hypridle's restarts, newest change wins
    ProcessQueue {
        id: hypridle
        latestOnly: true
    }
}
