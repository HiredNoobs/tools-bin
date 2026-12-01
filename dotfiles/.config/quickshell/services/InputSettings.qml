pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Keyboard, mouse and touchpad settings for Settings › Keyboard and mouse. Read from Hyprland
// (`hyprctl getoption`), changed live (`hyprctl eval 'hl.config(...)'`) and saved to
// ~/.config/hypr/input.lua, which hyprland.lua loads after the repo's config. Like
// monitors.lua it's this machine's own: not in the repo, and kept by the setup script's rsync.
// Only options you've changed are saved (listed in the file's first line, with the config's
// value from before the first change), once Hyprland has taken the change; resetting one drops
// it and sets that value again live (not a config reload, which would also undo live changes
// elsewhere, such as the monitors), and setting it back to that value by hand drops it too.
Singleton {
    id: root

    // Option ("input.touchpad.tap_to_click") -> value, for the options below
    property var values: ({})
    property string lastError: ""
    // Options changed from here, saved in input.lua, and their values before the first change
    property var custom: []
    property var defaults: ({})

    readonly property string savedPath: `${Exec.configDir}/hypr/input.lua`

    // Every layout and variant xkb knows: [{ layout, variant, name }]
    property var allLayouts: []
    // Whether a touchpad is plugged in (checked with each refresh)
    property bool hasTouchpad: false

    // The keyboard layouts in use, first is the default, and one variant each ("" for the
    // layout's default)
    readonly property var layouts: (get("input.kb_layout") ?? "").split(",").filter(s => s !== "")
    readonly property var variants: {
        const saved = (get("input.kb_variant") ?? "").split(",");
        return layouts.map((_, i) => saved[i] ?? "");
    }
    readonly property var kbOptions: (get("input.kb_options") ?? "").split(",").filter(s => s !== "")
    // The key that switches between layouts ("grp:…"), "" for none
    readonly property string switchOption: kbOptions.find(o => o.startsWith("grp:")) ?? ""

    // The options managed here
    readonly property var options: [
        "input.kb_layout", "input.kb_variant", "input.kb_options",
        "input.repeat_rate", "input.repeat_delay", "input.numlock_by_default",
        "input.sensitivity", "input.accel_profile", "input.natural_scroll", "input.left_handed",
        "input.scroll_factor",
        "input.touchpad.natural_scroll", "input.touchpad.tap_to_click", "input.touchpad.tap_and_drag",
        "input.touchpad.disable_while_typing", "input.touchpad.scroll_factor", "input.touchpad.clickfinger_behavior"
    ]

    function get(option: string): var {
        return values[option];
    }

    function isCustom(option: string): bool {
        return custom.includes(option);
    }

    function set(option: string, value: var): void {
        setMany({ [option]: value });
    }

    // Several at once, in one change (e.g. layouts with their variants). Shown straight away;
    // saved once Hyprland has taken it, or read back from Hyprland if it didn't
    function setMany(changes: var): void {
        const before = {};
        for (const option of Object.keys(changes))
            before[option] = values[option];
        values = Object.assign({}, values, changes);
        run(`hl.config(${Exec.luaValue(nest(changes))})`, ok => {
            if (!ok) {
                refresh();
                return;
            }
            const defaults = Object.assign({}, root.defaults);
            let changed = [...custom];
            for (const [option, value] of Object.entries(changes)) {
                if (!changed.includes(option))
                    defaults[option] = before[option];
                // Back at its original value: no longer a change
                if (value === defaults[option]) {
                    changed = changed.filter(o => o !== option);
                    delete defaults[option];
                } else if (!changed.includes(option)) {
                    changed.push(option);
                }
            }
            root.defaults = defaults;
            custom = changed;
            save();
        });
    }

    // Back to the config's values: dropped from input.lua, and the value from before the first
    // change set again
    function reset(resetOptions: var): void {
        const restore = {};
        const defaults = Object.assign({}, root.defaults);
        for (const option of resetOptions) {
            if (option in defaults)
                restore[option] = defaults[option];
            delete defaults[option];
        }
        custom = custom.filter(option => !resetOptions.includes(option));
        root.defaults = defaults;
        save();
        if (Object.keys(restore).length > 0) {
            values = Object.assign({}, values, restore);
            run(`hl.config(${Exec.luaValue(nest(restore))})`, ok => {
                if (!ok)
                    refresh();
            });
        }
    }

    function layoutName(layout: string, variant: string): string {
        return allLayouts.find(l => l.layout === layout && l.variant === variant)?.name ?? (variant ? `${layout} (${variant})` : layout);
    }

    function setLayouts(layouts: var, variants: var): void {
        setMany({ "input.kb_layout": layouts.join(","), "input.kb_variant": variants.join(",") });
        // Two or more layouts need a way to switch; Alt+Shift unless one is set
        if (layouts.length > 1 && switchOption === "")
            setOption("grp:", "grp:alt_shift_toggle");
    }

    // Replaces the kb_options entry starting with `prefix`
    function setOption(prefix: string, value: string): void {
        const kept = kbOptions.filter(o => !o.startsWith(prefix));
        set("input.kb_options", [...kept, ...(value !== "" ? [value] : [])].join(","));
    }

    // { "input.touchpad.x": 1 } -> { input: { touchpad: { x: 1 } } }
    function nest(flat: var): var {
        const tree = {};
        for (const [path, value] of Object.entries(flat)) {
            const keys = path.split(".");
            let node = tree;
            for (const key of keys.slice(0, -1))
                node = node[key] = node[key] ?? {};
            node[keys[keys.length - 1]] = value;
        }
        return tree;
    }

    function save(): void {
        if (custom.length === 0) {
            savedFile.remove();
            return;
        }
        const settings = {};
        for (const option of custom) {
            if (values[option] !== undefined)
                settings[option] = values[option];
        }
        const lines = [
            `-- options: ${custom.join(",")}`,
            `-- defaults: ${JSON.stringify(defaults)}`,
            "-- Keyboard, mouse and touchpad settings saved from Quickshell's settings window.",
            "-- Loaded by hyprland.lua after the repo's config; kept by the setup script's rsync.",
            "-- Delete this file (or use the reset buttons in settings) to go back to the config's.",
            "",
            `hl.config(${Exec.luaValue(nest(settings), "")})`,
            ""
        ];
        savedFile.write(lines.join("\n"));
    }

    function refresh(): void {
        query.running = true;
        devices.running = true;
    }

    // In order through HyprLua: a change made while one is still running waits for it.
    // `done(ok)` runs once Hyprland has answered.
    function run(code: string, done: var): void {
        HyprLua.run(code, (ok, output) => {
            root.lastError = ok ? "" : output;
            done?.(ok);
        });
    }

    Component.onCompleted: refresh()

    // Every option's current value, one JSON object per line
    Process {
        id: query
        command: ["sh", "-c", root.options.map(option => `hyprctl getoption ${option.replace(/\./g, ":")} -j | tr -d '\\n'; echo`).join("; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const values = {};
                for (const line of text.split("\n")) {
                    try {
                        const result = JSON.parse(line);
                        const option = result.option.replace(/:/g, ".");
                        let value = result.str ?? result.int ?? result.float ?? result.bool;
                        if (value === "[[EMPTY]]")
                            value = "";
                        values[option] = value;
                    } catch (e) {}
                }
                root.values = values;
            }
        }
    }

    // xkb's list of layouts ("! layout") and variants ("! variant": "  intl  us: English (US, intl.)")
    Process {
        command: ["sh", "-c", "sed -n '/^! layout/,/^$/p;/^! variant/,/^$/p' /usr/share/X11/xkb/rules/evdev.lst"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                for (const line of text.split("\n")) {
                    const variant = line.match(/^\s+(\S+)\s+(\S+): (.+)$/);
                    const layout = line.match(/^\s+(\S+)\s+(.+)$/);
                    if (variant)
                        list.push({ layout: variant[2], variant: variant[1], name: variant[3] });
                    else if (layout)
                        list.push({ layout: layout[1], variant: "", name: layout[2] });
                }
                root.allLayouts = list;
            }
        }
    }

    Process {
        id: devices
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    // "…-touchpad", or a trackpad (e.g. Apple's)
                    root.hasTouchpad = JSON.parse(text).mice.some(m => /touchpad|trackpad/i.test(m.name));
                } catch (e) {}
            }
        }
    }

    DeletableFile {
        id: savedFile
        path: root.savedPath
        printErrors: false
        onLoaded: {
            const header = text().match(/^-- options: (.*)$/m);
            root.custom = header ? header[1].split(",").filter(o => o !== "") : [];
            const defaults = text().match(/^-- defaults: (.*)$/m);
            try {
                root.defaults = defaults ? JSON.parse(defaults[1]) : {};
            } catch (e) {
                root.defaults = {};
            }
        }
    }
}
