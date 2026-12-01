#!/usr/bin/env python3
"""Previews for Settings › Appearance's icon and cursor galleries, as JSON on stdout:
{"icons": {theme: [file, ...]}, "cursors": {theme: {"pointer": png, "text": png, "hand": png}}}

Icons are a few common ones looked up in each theme (and the themes it inherits from). Cursors
are the arrow, text beam and hand taken out of each theme's X cursor files into PNGs under
~/.cache/quickshell/theme-previews (made again only when the theme's file is newer).
"""

import functools
import json
import os
import re
import struct
import sys
import zlib

HOME = os.path.expanduser("~")
ICON_DIRS = ["/usr/share/icons", f"{HOME}/.local/share/icons", f"{HOME}/.icons"]
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or f"{HOME}/.cache", "quickshell", "theme-previews")

# Each preview icon, with names to fall back on
ICONS = [
    ["folder"],
    ["utilities-terminal", "terminal"],
    ["firefox", "web-browser", "internet-web-browser"],
    ["accessories-text-editor", "text-editor"],
    ["preferences-system", "preferences-desktop"],
    ["user-trash"],
]
CURSORS = {
    "pointer": ["left_ptr", "default", "arrow"],
    "text": ["xterm", "text", "ibeam"],
    "hand": ["hand2", "pointer", "hand1", "pointing_hand"],
}
WANTED_SIZE = 48


def theme_dirs(name):
    return [os.path.join(d, name) for d in ICON_DIRS if os.path.isdir(os.path.join(d, name))]


@functools.cache
def index_theme(directory):
    """A theme's index.theme as {section: {key: value}} ({} without one)."""
    sections, section = {}, None
    try:
        with open(os.path.join(directory, "index.theme"), encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if line.startswith("[") and line.endswith("]"):
                    section = sections.setdefault(line[1:-1], {})
                elif section is not None and "=" in line:
                    key, value = line.split("=", 1)
                    section.setdefault(key.strip(), value.strip())
    except OSError:
        pass
    return sections


def inherits(name):
    for d in theme_dirs(name):
        parents = index_theme(d).get("Icon Theme", {}).get("Inherits")
        if parents:
            return [t.strip() for t in parents.split(",") if t.strip()]
    return []


# -----------------------------------------------------
# Icons
# -----------------------------------------------------

def size_score(size):
    """Lower is better: the size nearest 48, larger first."""
    return abs(size - WANTED_SIZE) + (0.5 if size < WANTED_SIZE else 0)


def folder_score(section):
    """size_score for an index.theme folder: a scalable one that covers 48 comes first; one for
    a high-density screen (Scale=2) comes after the plain one of its size."""
    def number(key, default):
        try:
            return int(section[key])
        except (KeyError, ValueError):
            return default

    size = number("Size", 0)
    if section.get("Type") == "Scalable":
        low, high = number("MinSize", size), number("MaxSize", size)
        if low <= WANTED_SIZE <= high:
            return -1
        size = low if WANTED_SIZE < low else high
    return size_score(size) + (0.25 if number("Scale", 1) != 1 else 0)


@functools.cache
def folders(theme):
    """A theme's icon folders (not what it inherits), best size first, as its index.theme lists
    them, leaving out symbolic ones; None when it lists none."""
    found = []
    for d in theme_dirs(theme):
        sections = index_theme(d)
        listed = sections.get("Icon Theme", {})
        for sub in ",".join([listed.get("Directories", ""), listed.get("ScaledDirectories", "")]).split(","):
            sub = sub.strip()
            if not sub or "symbolic" in sub:
                continue
            found.append((folder_score(sections.get(sub, {})), os.path.join(d, sub)))
    found.sort(key=lambda entry: entry[0])
    return [path for _, path in found] if found else None


@functools.cache
def walked(theme):
    """Icon name -> best file, found by looking through every file of a theme whose index.theme
    lists no folders (slow: a big theme has tens of thousands)."""
    best = {}
    for d in theme_dirs(theme):
        for root, _, files in os.walk(d, followlinks=True):
            if "symbolic" in root:
                continue
            for file in files:
                stem, ext = os.path.splitext(file)
                if ext not in (".svg", ".png") or stem.endswith("-symbolic"):
                    continue
                path = os.path.join(root, file)
                sizes = [int(s) for s in re.findall(r"/(\d+)(?:x\d+)?(?:@\dx)?/", path)]
                score = size_score(sizes[0]) if sizes else -1 if "scalable" in path else 50
                if stem not in best or score < best[stem][0]:
                    best[stem] = (score, path)
    return {name: path for name, (_, path) in best.items()}


def find(theme, name):
    """One theme's file for an icon name (not what it inherits), None if it has none."""
    listed = folders(theme)
    if listed is None:
        return walked(theme).get(name)
    for folder in listed:
        for ext in (".svg", ".png"):
            path = os.path.join(folder, name + ext)
            if os.path.exists(path):
                return path
    return None


def lookup(theme, names, seen=None):
    seen = seen or set()
    if theme in seen:
        return None
    seen.add(theme)
    for name in names:
        path = find(theme, name)
        if path:
            return path
    for parent in inherits(theme):
        if parent != "hicolor":
            path = lookup(parent, names, seen)
            if path:
                return path
    return None


# -----------------------------------------------------
# Cursors
# -----------------------------------------------------

def read_xcursor(path):
    """The smallest image of at least WANTED_SIZE (else the largest) in an X cursor file, as
    (width, height, ARGB ints)."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"Xcur":
        return None
    header, _, count = struct.unpack_from("<III", data, 4)
    images = []
    for i in range(count):
        kind, size, pos = struct.unpack_from("<III", data, header + i * 12)
        if kind == 0xFFFD0002:
            images.append((size, pos))
    if not images:
        return None
    larger = [img for img in images if img[0] >= WANTED_SIZE]
    size, pos = min(larger) if larger else max(images)
    width, height = struct.unpack_from("<II", data, pos + 16)
    pixels = struct.unpack_from(f"<{width * height}I", data, pos + 36)
    return width, height, pixels


def write_png(path, width, height, pixels):
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        for argb in pixels[y * width:(y + 1) * width]:
            a = argb >> 24
            r, g, b = (argb >> 16) & 255, (argb >> 8) & 255, argb & 255
            # Stored premultiplied
            if 0 < a < 255:
                r, g, b = (min(255, c * 255 // a) for c in (r, g, b))
            rows += bytes((r, g, b, a))

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b"")
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(png)
    os.replace(tmp, path)


def cursor_previews(theme):
    previews = {}
    for d in theme_dirs(theme):
        cursors = os.path.join(d, "cursors")
        if not os.path.isdir(cursors):
            continue
        for role, names in CURSORS.items():
            if role in previews:
                continue
            source = next((os.path.join(cursors, n) for n in names if os.path.exists(os.path.join(cursors, n))), None)
            if not source:
                continue
            target = os.path.join(CACHE, f"{theme}-{role}.png")
            try:
                if not os.path.exists(target) or os.path.getmtime(target) < os.path.getmtime(source):
                    image = read_xcursor(source)
                    if not image:
                        continue
                    write_png(target, *image)
                previews[role] = target
            except (OSError, struct.error):
                continue
    return previews


def main():
    os.makedirs(CACHE, exist_ok=True)
    icon_themes = [t for t in sys.argv[1].split(",") if t] if len(sys.argv) > 1 else []
    cursor_themes = [t for t in sys.argv[2].split(",") if t] if len(sys.argv) > 2 else []
    result = {"icons": {}, "cursors": {}}
    for theme in icon_themes:
        result["icons"][theme] = [p for p in (lookup(theme, names) for names in ICONS) if p]
    for theme in cursor_themes:
        result["cursors"][theme] = cursor_previews(theme)
    json.dump(result, sys.stdout)


if __name__ == "__main__":
    main()
