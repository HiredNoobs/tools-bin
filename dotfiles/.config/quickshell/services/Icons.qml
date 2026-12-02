pragma Singleton

import QtQuick
import Quickshell

// Icons for apps and notifications, from whatever names they come with: a file path, an icon
// theme name, "image://icon/<name>" (some apps send those), or a file:// or image:// URL. Other
// URLs (http and the like) are skipped: any app can send a notification, and fetching one would
// tell its server when it was shown. "" when none resolves, rather than the placeholder texture.
// Theme names are looked up in QS_ICON_THEME's icon theme (env.lua's default, then Settings ›
// Appearance's choice in appearance.lua); without one only the basic hicolor set is found.
Singleton {
    // The first of `names` that resolves (empty ones are skipped)
    function resolve(names: var): string {
        for (let name of names) {
            if (!name)
                continue;
            if (name.startsWith("/"))
                return `file://${name}`;
            // Theme names in a URL still need checking, or a missing one draws the placeholder
            if (name.startsWith("image://icon/"))
                name = name.slice("image://icon/".length);
            else if (name.startsWith("file://") || name.startsWith("image://"))
                return name;
            else if (name.includes("://"))
                continue;
            const path = Quickshell.iconPath(name, true);
            if (path)
                return path;
        }
        return "";
    }

    // An app by its Wayland app id or window class, through its desktop entry if it has one.
    // None for a window that hasn't said yet (an X11 menu just opened), which a lookup would
    // otherwise match to some unrelated entry.
    function forApp(appId: string): string {
        if (appId === "")
            return "";
        // Re-run once desktop entries have loaded, so icons resolve
        DesktopEntries.applications.values.length;
        return resolve([DesktopEntries.heuristicLookup(appId)?.icon ?? "", appId]);
    }
}
