pragma Singleton

import QtQuick
import Quickshell

// Hyprland's Lua through `hyprctl eval`, one call at a time and in order across the shell (a
// monitor change, an input setting and an overview drop never interleave). `done(ok, output)`:
// it worked if hyprctl exited 0 and printed "ok" (or nothing); otherwise `output` is the Lua
// error, or why hyprctl failed.
Singleton {
    function run(code: string, done: var): void {
        queue.enqueue({
            command: ["hyprctl", "eval", code],
            done: (exitCode, stdout, stderr) => {
                const output = stdout.trim();
                const ok = exitCode === 0 && (output === "ok" || output === "");
                done?.(ok, ok ? output : output || stderr.trim() || `hyprctl failed (${exitCode})`);
            }
        });
    }

    ProcessQueue {
        id: queue
    }
}
