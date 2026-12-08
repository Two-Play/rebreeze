#!/usr/bin/env python3
"""Generates the icon theme 'ReBreeze Fluent' (directory ReBreezeFluent).

All icons are drawn here as SVG, in one consistent look:

  * symbols (actions, status, 16 px grid): 1 px lines with round caps and
    joins, written as filled outlines (GTK only recolors fills). They carry
    the KDE stylesheet (class ColorScheme-Text and friends), so KIconLoader
    recolors them for light and dark color schemes;
  * folders, files, drives and devices: flat objects with soft gradients;
  * KDE apps and settings pages: rounded tiles with a gradient and a white
    symbol from the same symbol set, each also as name-symbolic (the bare
    symbol) for places that show single-colour icons.

The theme only defines names of system icons and of KDE apps. App icons of
all other programs are never defined here; they and every icon not drawn
here come from Breeze Dark, Breeze and hicolor through Inherits=.

Run (done by icons.sh):
    python3 tools/gen-icon-theme.py --out ~/.local/share/icons/ReBreezeFluent
    python3 tools/gen-icon-theme.py --folders Petrol --out …
    python3 tools/gen-icon-theme.py --folders '#3daee9' --out …   (any colour)
The copy in icons/ReBreezeFluent is generated with --folders Gelb.
"""
import argparse
import math
import os
import re
import ctypes
import shutil
from pathlib import Path

BREEZE = Path("/usr/share/icons/breeze-dark")
HERE = Path(__file__).resolve().parent

# Folder colors: the strong accent variants of tools/gen-icons.py plus yellow
FOLDERS = {
    "Platin":    "#b4bccb",
    "Petrol":    "#26b2a0",
    "Bernstein": "#eca032",
    "Eisblau":   "#5494fa",
    "Gelb":      "#f4bd3c",
}

# Named folder colors (Dolphin: "Change folder color")
FOLDER_VARIANTS = {
    "black": "#4a505a", "blue": "#3b82f6", "brown": "#a7744a", "cyan": "#22b8cf",
    "green": "#2fb35e", "grey": "#8f99a8", "magenta": "#d946a8", "orange": "#f5862e",
    "red": "#e5484d", "violet": "#8b5cf6", "yellow": "#f4bd3c",
}

# Tile gradients (light top-left -> dark bottom-right)
TILE = {
    "blue":     ("#5aaaff", "#1f66db"),
    "cyan":     ("#5fd8ff", "#1690d6"),
    "teal":     ("#47d6c4", "#0e8f86"),
    "green":    ("#66d985", "#1c934a"),
    "lime":     ("#a9e05a", "#4f9e1f"),
    "amber":    ("#ffd25e", "#e8960f"),
    "orange":   ("#ffae5c", "#e8621b"),
    "red":      ("#ff7a7a", "#d12f45"),
    "pink":     ("#ff86c2", "#c93a86"),
    "purple":   ("#b195ff", "#6845db"),
    "indigo":   ("#8695ff", "#3f4ccc"),
    "slate":    ("#97a4b8", "#525e72"),
    "graphite": ("#5f6877", "#262b34"),
}


# --------------------------------------------------------------------------
# color helpers
def _rgb(c):
    c = c.lstrip("#")
    return [int(c[i:i + 2], 16) for i in (0, 2, 4)]


def _hex(v):
    return "#" + "".join(f"{max(0, min(255, round(x))):02x}" for x in v)


def mix(a, b, t):
    """Mixes color a with b, t = share of b."""
    return _hex([x + (y - x) * t for x, y in zip(_rgb(a), _rgb(b))])


def lum(c):
    r, g, b = (x / 255 for x in _rgb(c))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


# --------------------------------------------------------------------------
# geometry helpers (16 px grid; strokes on .5 for sharp 1 px lines)
def circ(cx, cy, r):
    return f"M{cx - r:g} {cy:g}a{r:g} {r:g} 0 1 0 {2 * r:g} 0a{r:g} {r:g} 0 1 0 {-2 * r:g} 0z"


def rr(x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    if r <= 0:
        return f"M{x:g} {y:g}h{w:g}v{h:g}h{-w:g}z"
    return (f"M{x + r:g} {y:g}h{w - 2 * r:g}a{r:g} {r:g} 0 0 1 {r:g} {r:g}v{h - 2 * r:g}"
            f"a{r:g} {r:g} 0 0 1 {-r:g} {r:g}h{-(w - 2 * r):g}a{r:g} {r:g} 0 0 1 {-r:g} {-r:g}"
            f"v{-(h - 2 * r):g}a{r:g} {r:g} 0 0 1 {r:g} {-r:g}z")


def star(cx, cy, ro, ri, n=5, rot=-90):
    pts = []
    for i in range(2 * n):
        a = math.radians(rot + i * 180 / n)
        r = ro if i % 2 == 0 else ri
        pts.append(f"{cx + r * math.cos(a):.2f} {cy + r * math.sin(a):.2f}")
    return "M" + "L".join(pts) + "z"


def gear(cx, cy, ro=6.3, ri=4.9, teeth=8):
    pts = []
    step = 360 / teeth
    for i in range(teeth):
        a0 = i * step - 90
        for da, r in ((-step * 0.22, ro), (step * 0.22, ro), (step * 0.32, ri), (step * 0.68, ri)):
            a = math.radians(a0 + da)
            pts.append(f"{cx + r * math.cos(a):.2f} {cy + r * math.sin(a):.2f}")
    return "M" + "L".join(pts) + "z"


# --------------------------------------------------------------------------
# symbol set: each symbol is a list of (kind, d, role, extra)
#   kind: "s" outline, "f" filled
#   role: fg (text color), a (accent), n (negative), p (positive), u (neutral)
def s(d, role="fg", **extra):
    return ("s", d, role, extra)


def f(d, role="fg", **extra):
    return ("f", d, role, extra)


SYM = {}


def sym(names, *els):
    for n in names.split():
        SYM[n] = list(els)


# arrows and navigation
sym("go-previous go-previous-view", s("M7 3.5 2.5 8 7 12.5M2.5 8h11"))
sym("go-next go-next-view", s("M9 3.5 13.5 8 9 12.5M13.5 8h-11"))
sym("go-up", s("M3.5 7 8 2.5 12.5 7M8 2.5v11"))
sym("go-down", s("M3.5 9 8 13.5 12.5 9M8 13.5v-11"))
sym("go-top", s("M3 2.5h10M4.5 9 8 5.5 11.5 9M8 5.5v8"))
sym("go-bottom", s("M3 13.5h10M4.5 7 8 10.5 11.5 7M8 10.5v-8"))
sym("go-first", s("M3.5 3.5v9M11.5 3.5 7 8l4.5 4.5"))
sym("go-last", s("M12.5 3.5v9M4.5 3.5 9 8l-4.5 4.5"))
sym("arrow-left", s("M10 3.5 5.5 8l4.5 4.5"))
sym("arrow-right", s("M6 3.5 10.5 8 6 12.5"))
sym("arrow-up", s("M3.5 10 8 5.5l4.5 4.5"))
sym("arrow-down", s("M3.5 6 8 10.5 12.5 6"))
sym("go-home", s("M2.5 7 8 2.5 13.5 7M4 6v7.5h8V6M6.5 13.5v-4h3v4"))
# busy indicator: apps rotate this icon; circling dots with a fading
# trail in the accent colour, like the Plasma busywidget (instead of
# Breeze's gear)
# spinner: a faint ring with an accent arc; the apps turn it as a whole
sym("process-working",
    s(circ(8, 8, 5.75), "a", **{"stroke-width": "1.75", "stroke-opacity": "0.25"}),
    s("M8 2.25A5.75 5.75 0 0 1 13.75 8", "a", **{"stroke-width": "1.75"}))
sym("view-refresh system-reboot reload", s("M13.5 8A5.5 5.5 0 1 1 11.9 4.1M12.5 1.5v3h-3"))
sym("edit-undo edit-reset", s("M5.5 3 2.5 6l3 3M2.5 6H10a3.5 3.5 0 0 1 0 7H7"))
sym("edit-redo", s("M10.5 3l3 3-3 3M13.5 6H6a3.5 3.5 0 0 0 0 7h3"))
sym("object-rotate-right", s("M3 8.5A5 5 0 0 1 12.5 6M13 2.5v3.5H9.5"), s(rr(4.5, 9.5, 5, 4, 1)))
sym("object-rotate-left", s("M13 8.5A5 5 0 0 0 3.5 6M3 2.5v3.5h3.5"), s(rr(6.5, 9.5, 5, 4, 1)))
sym("transform-move", s("M8 1.5v13M1.5 8h13M6 3.5l2-2 2 2M6 12.5l2 2 2-2M3.5 6l-2 2 2 2M12.5 6l2 2-2 2"))
sym("transform-move-vertical", s("M8 1.5v13M5.5 4 8 1.5 10.5 4M5.5 12 8 14.5 10.5 12"))
sym("transform-move-horizontal", s("M1.5 8h13M4 5.5 1.5 8 4 10.5M12 5.5 14.5 8 12 10.5"))
sym("transform-scale", s("M2.5 6.5v-4h4M13.5 9.5v4h-4M2.5 2.5l4 4M13.5 13.5l-4-4"), s(rr(2.5, 9.5, 4, 4, 1)))

# editing
sym("edit-copy", s(rr(5.5, 5.5, 8, 8, 1.5)), s("M10.5 3.5V3a1 1 0 0 0-1-1H3.5A1.5 1.5 0 0 0 2 3.5v6a1 1 0 0 0 1 1h.5"))
sym("edit-cut", s(circ(4.5, 11.5, 2)), s(circ(11.5, 11.5, 2)), s("M5.8 10 11.5 2.5M10.2 10 4.5 2.5"))
sym("edit-paste", s(rr(3.5, 3, 9, 11.5, 1.5)), s(rr(5.5, 1.5, 5, 3, 1)), s("M6 8h4M6 10.5h3"))
sym("edit-delete edit-delete-remove trash-empty user-trash-symbolic delete",
    s("M2.5 4h11M6 4V2.5h4V4M4 4l.8 9.1a1 1 0 0 0 1 .9h4.4a1 1 0 0 0 1-.9L12 4M6.5 6.5v5M9.5 6.5v5"))
sym("edit-rename", s("M7 4.5H3A1.5 1.5 0 0 0 1.5 6v4A1.5 1.5 0 0 0 3 11.5h4M11 4.5h2A1.5 1.5 0 0 1 14.5 6v4a1.5 1.5 0 0 1-1.5 1.5h-2M9 2.5v11M7.5 2.5h3M7.5 13.5h3"))
sym("document-edit edit-entry editor draw-freehand", s("M10.5 2.5l3 3L6 13H3v-3zM9 4l3 3"))
sym("edit-find search system-search find-location", s(circ(6.5, 6.5, 4)), s("M9.5 9.5l4 4"))
sym("zoom-in", s(circ(6.5, 6.5, 4)), s("M9.5 9.5l4 4M6.5 4.5v4M4.5 6.5h4"))
sym("zoom-out", s(circ(6.5, 6.5, 4)), s("M9.5 9.5l4 4M4.5 6.5h4"))
sym("zoom-original", s(circ(6.5, 6.5, 4)), s("M9.5 9.5l4 4M6.5 4.5v4M5.5 5l1-.5"))
sym("zoom-fit-best view-fullscreen",
    s("M2.5 5.5v-2a1 1 0 0 1 1-1h2M10.5 2.5h2a1 1 0 0 1 1 1v2M13.5 10.5v2a1 1 0 0 1-1 1h-2M5.5 13.5h-2a1 1 0 0 1-1-1v-2"))
sym("view-restore", s("M5.5 2.5v2a1 1 0 0 1-1 1h-2M10.5 2.5v2a1 1 0 0 0 1 1h2M5.5 13.5v-2a1 1 0 0 0-1-1h-2M10.5 13.5v-2a1 1 0 0 1 1-1h2"))
sym("edit-select-all", s(rr(2.5, 2.5, 11, 11, 2), **{"stroke-dasharray": "2 1.5"}), s("M5.5 8l2 2 3-4"))
sym("edit-select-none edit-select", s(rr(2.5, 2.5, 11, 11, 2), **{"stroke-dasharray": "2 1.5"}))
sym("edit-select-invert", s(rr(2.5, 2.5, 11, 11, 2), **{"stroke-dasharray": "2 1.5"}), f("M8 4.5h3a.5.5 0 0 1 .5.5v6a.5.5 0 0 1-.5.5H8z"))
sym("edit-clear", s("M5.5 3.5h7a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-7L1.5 8zM7.5 6l4 4M11.5 6l-4 4"))
sym("edit-clear-locationbar-rtl edit-clear-locationbar-ltr window-close dialog-close tab-close document-close",
    s("M3.5 3.5l9 9M12.5 3.5l-9 9"))
sym("edit-clear-history", s("M2.8 9.5A5.5 5.5 0 1 0 3.3 5M2.5 2.5v3h3"), s("M6.5 6.5l3 3M9.5 6.5l-3 3"))
sym("list-add add", s("M7.5 2.5v10M2.5 7.5h10"))
sym("list-remove remove", s("M2.5 7.5h10"))
sym("dialog-ok dialog-ok-apply checkmark object-select", s("M2.5 8.5 6 12l7.5-8"))
sym("dialog-cancel", s(circ(8, 8, 5.5)), s("M4.1 4.1l7.8 7.8"))
sym("process-stop", s(circ(8, 8, 5.5)), s("M6 6l4 4M10 6l-4 4"))

# menus and views
sym("application-menu open-menu hamburger-menu", s("M2.5 3.5h11M2.5 7.5h11M2.5 11.5h11"))
sym("overflow-menu view-more view-more-horizontal", f(circ(3.5, 8, 1.1)), f(circ(8, 8, 1.1)), f(circ(12.5, 8, 1.1)))
sym("view-more-vertical overflow-menu-vertical", f(circ(8, 3.5, 1.1)), f(circ(8, 8, 1.1)), f(circ(8, 12.5, 1.1)))
sym("view-list-icons view-grid view-app-grid",
    s(rr(2.5, 2.5, 4.5, 4.5, 1)), s(rr(9, 2.5, 4.5, 4.5, 1)), s(rr(2.5, 9, 4.5, 4.5, 1)), s(rr(9, 9, 4.5, 4.5, 1)))
sym("view-list-details",
    s(rr(2.5, 2.5, 2.5, 2.5, .6)), s(rr(2.5, 6.75, 2.5, 2.5, .6)), s(rr(2.5, 11, 2.5, 2.5, .6)),
    s("M7.5 3.75h6M7.5 8h6M7.5 12.25h6"))
sym("view-list-text view-list-compact", s("M2.5 3.5h11M2.5 6.5h11M2.5 9.5h11M2.5 12.5h7"))
sym("view-list-tree", s("M2.5 3.5h4M4.5 3.5v8M4.5 7.5h3M4.5 11.5h3M9.5 3.5h4M9.5 7.5h4M9.5 11.5h4"))
sym("view-split-left-right", s(rr(1.5, 2.5, 13, 11, 1.5)), s("M7.5 2.5v11"))
sym("view-split-top-bottom", s(rr(1.5, 2.5, 13, 11, 1.5)), s("M1.5 7.5h13"))
sym("view-sort view-sort-ascending view-sort-ascending-name", s("M2.5 3.5h6M2.5 7.5h4.5M2.5 11.5h3M11.5 3v10M9.5 11l2 2 2-2"))
sym("view-sort-descending view-sort-descending-name", s("M2.5 3.5h3M2.5 7.5h4.5M2.5 11.5h6M11.5 13V3M9.5 5l2-2 2 2"))
sym("view-filter filter", s("M2 3h12l-4.5 5.5v4.5l-3 1.5V8.5z"))
sym("view-preview view-visible visibility password-show-on", s("M1.5 8S4 3.5 8 3.5 14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8z"), s(circ(8, 8, 2)))
sym("view-hidden hint password-show-off", s("M1.5 8S4 3.5 8 3.5 14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8z"), s(circ(8, 8, 2)), s("M2.5 2.5l11 11"))
sym("view-history document-open-recent history", s("M2.8 9.5A5.5 5.5 0 1 0 3.3 5M2.5 2.5v3h3M8 5v3.5l2 1.5"))
sym("clock", s(circ(8, 8, 6)), s("M8 4.5V8l2.5 1.5"))
sym("chronometer", s(circ(8, 9, 5)), s("M8 9V6.5M6.5 2h3M12 4l1-1"))
sym("virtual-desktops", s(rr(1.5, 3, 6, 4.5, 1)), s(rr(8.5, 3, 6, 4.5, 1)), s(rr(1.5, 8.5, 6, 4.5, 1)), s(rr(8.5, 8.5, 6, 4.5, 1)))

# windows and tabs
sym("window", s(rr(1.5, 2.5, 13, 11, 1.5)), s("M1.5 5.5h13"))
sym("tab-new window-new tab-new-background", s(rr(1.5, 2.5, 13, 11, 1.5)), s("M1.5 5.5h13M8 7.5v4M6 9.5h4"))
sym("window-duplicate", s(rr(4.5, 4.5, 10, 9, 1.5)), s("M11.5 2.5h-8a2 2 0 0 0-2 2v6"))
sym("window-minimize", s("M3.5 7.5h9"))
sym("window-maximize", s(rr(3.5, 3.5, 9, 9, 1.5)))
sym("window-restore", s(rr(3.5, 5.5, 7, 7, 1.5)), s("M5.5 3.5h5a2 2 0 0 1 2 2v5"))
sym("window-pin pin", s("M5.5 2.5h5M6.5 2.5v4l-2 2.5h7l-2-2.5v-4M8 9v4.5"))
sym("window-unpin unpin", s("M5.5 2.5h5M6.5 2.5v4l-2 2.5h7l-2-2.5v-4M8 9v4.5M2.5 2.5l11 11"))
sym("window-keep-above", s("M3 2.5h10M4.5 9 8 5.5 11.5 9M8 5.5v8"))
sym("window-keep-below", s("M3 13.5h10M4.5 7 8 10.5 11.5 7M8 10.5v-8"))

# documents and files (actions)
PAGE = "M9 1.5H4.5a1 1 0 0 0-1 1v11a1 1 0 0 0 1 1h7a1 1 0 0 0 1-1V5zM9 1.5V5h3.5"
sym("document", s(PAGE))
sym("document-new", s("M8 14.5H4.5a1 1 0 0 1-1-1v-11a1 1 0 0 1 1-1H9l3.5 3.5V8M9 1.5V5h3.5"), s("M12 10v4.5M9.75 12.25h4.5"))
sym("document-properties", s(PAGE), s("M5.5 8h4M5.5 10.5h4"))
sym("document-open document-open-folder", s("M2.5 12.5V4a1 1 0 0 1 1-1h3l1.5 1.5H12a1 1 0 0 1 1 1V7M2.5 12.5l2-5h10l-2 5z"))
sym("folder-new", s("M14.5 7V5.5a1 1 0 0 0-1-1H8L6.5 3h-4a1 1 0 0 0-1 1v8.5a1 1 0 0 0 1 1h5"), s("M12 9.5v5M9.5 12h5"))
sym("document-save document-save-as",
    s("M2.5 3.5a1 1 0 0 1 1-1h7.5l2.5 2.5v8a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1zM5 2.5v3h5v-3M4.5 13.5v-4h7v4"))
sym("document-print document-print-preview",
    s("M4.5 5.5v-3h7v3M4.5 11.5h-2a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h11a1 1 0 0 1 1 1v4a1 1 0 0 1-1 1h-2M4.5 9.5h7v4h-7z"))
sym("document-share share",
    s(circ(11.5, 3.5, 1.8)), s(circ(4.5, 8, 1.8)), s(circ(11.5, 12.5, 1.8)), s("M6.1 7.1l3.8-2.6M6.1 8.9l3.8 2.6"))
sym("document-send mail-send", s("M14 2 1.5 7l5 2 2 5zM6.5 9 14 2"))
sym("mail-message mail-unread mail-message-new", s(rr(1.5, 3.5, 13, 9, 1.5)), s("M2 4.5 8 9l6-4.5"))
sym("download go-download", s("M8 2.5v8M4.5 7 8 10.5 11.5 7M2.5 13.5h11"))
sym("upload go-upload", s("M8 10.5v-8M4.5 6 8 2.5 11.5 6M2.5 13.5h11"))
CLOUD = "M4.5 12.5a3 3 0 0 1-.3-6A4 4 0 0 1 12 6.2a3.2 3.2 0 0 1-.5 6.3"
sym("cloud-upload", s(CLOUD), s("M8 14V8.5M6 10.5l2-2 2 2"))
sym("cloud-download", s(CLOUD), s("M8 8.5V14M6 12l2 2 2-2"))
sym("bookmarks bookmark-new bookmarks-organize", s("M4.5 2.5h7v11L8 10.5l-3.5 3z"))
sym("starred rating favorite", f(star(8, 8.4, 6.3, 2.7), "u"))
sym("non-starred rating-unrated", s(star(8, 8.4, 6, 2.6)))
sym("tag", s("M2.5 2.5h5l6 6-5 5-6-6z"), f(circ(5.3, 5.3, .9)))
sym("flag", s("M3.5 14V2.5M3.5 3h8.5l-2 3 2 3H3.5"))
sym("mark-location location", s("M8 14.5s4.5-4.3 4.5-8a4.5 4.5 0 0 0-9 0c0 3.7 4.5 8 4.5 8z"), s(circ(8, 6.5, 1.6)))
sym("insert-link network-connect link", s("M6.5 9.5l3-3M7 4.5l1.2-1.2a2.8 2.8 0 0 1 4 4L11 8.5M9 11.5l-1.2 1.2a2.8 2.8 0 0 1-4-4L5 7.5"))
sym("network-disconnect", s("M7 4.5l1.2-1.2a2.8 2.8 0 0 1 4 4L11 8.5M9 11.5l-1.2 1.2a2.8 2.8 0 0 1-4-4L5 7.5M2.5 2.5l11 11"))
sym("globe internet-services applications-internet", s(circ(8, 8, 6)),
    s("M2 8h12M8 2C6 4 5.5 6 5.5 8s.5 4 2.5 6M8 2c2 2 2.5 4 2.5 6s-.5 4-2.5 6"))
sym("configure settings-configure configure-toolbars", s(gear(8, 8)), s(circ(8, 8, 2)))
sym("system-run", s(circ(8, 8, 6)), s("M6.5 5.5v5l4-2.5z"))
sym("help-about", s(circ(8, 8, 6)), s("M8 7.3v4"), f(circ(8, 5, .85)))
sym("help-contents help-contextual help-hint", s(circ(8, 8, 6)),
    s("M6.2 6.3a1.8 1.8 0 1 1 2.6 1.6c-.5.3-.8.7-.8 1.2v.4"), f(circ(8, 11.3, .8)))
sym("color-picker", s("M10.5 2.5a1.4 1.4 0 0 1 2 0l1 1a1.4 1.4 0 0 1 0 2L12 7 9 4zM9.5 5.5 3 12v1h1l6.5-6.5"))
sym("color-management color-profile",
    s("M8 1.5a6.5 6.5 0 0 0 0 13c1 0 1.5-.6 1.5-1.3 0-1.2-1.2-1.3-1.2-2.4 0-.8.6-1.3 1.4-1.3h1.8a3 3 0 0 0 3-3C14.5 3.8 11.6 1.5 8 1.5z"),
    f(circ(4.8, 7.5, 1), "n"), f(circ(6.5, 4.6, 1), "u"), f(circ(9.8, 4.6, 1), "a"))
sym("font", s("M2 13 5.5 3.5h1L10 13M3.2 10h5.6"), s("M10.5 8.5a2 2 0 1 1 0 4 2 2 0 0 1 0-4zM12.5 8v5"))
sym("format-text-bold", s("M4.5 2.5h4.25a2.75 2.75 0 0 1 0 5.5H4.5zM4.5 8h5a2.75 2.75 0 0 1 0 5.5h-5z", **{"stroke-width": "1.5"}))
sym("format-text-italic", s("M7 2.5h5M4 13.5h5M10 2.5 6.5 13.5"))
sym("format-text-underline", s("M4.5 2.5v5a3.5 3.5 0 0 0 7 0v-5M3.5 14h9"))
sym("format-text-strikethrough", s("M11 4.5c-.5-1.3-1.6-2-3.1-2C6 2.5 4.8 3.5 4.8 5c0 3 6.4 2 6.4 5.5 0 1.7-1.4 3-3.3 3-1.7 0-2.9-.8-3.4-2.2M2.5 8h11"))
sym("format-justify-left", s("M2.5 3.5h11M2.5 6.5h7M2.5 9.5h11M2.5 12.5h7"))
sym("format-justify-center", s("M2.5 3.5h11M4.5 6.5h7M2.5 9.5h11M4.5 12.5h7"))
sym("format-justify-right", s("M2.5 3.5h11M6.5 6.5h7M2.5 9.5h11M6.5 12.5h7"))
sym("format-justify-fill", s("M2.5 3.5h11M2.5 6.5h11M2.5 9.5h11M2.5 12.5h11"))
sym("format-text-code code-context", s("M5 4.5 1.5 8 5 11.5M11 4.5 14.5 8 11 11.5M9.5 2.5l-3 11"))
sym("tools-check-spelling", s("M2 10 4.5 3.5h1L8 10M2.8 8h4.4"), s("M8.5 11.5l2 2 4-4.5"))
sym("office-chart-line", s("M2.5 2.5v11h11"), s("M4.5 10l3-3.5 2.5 2 3.5-4.5", "a"))
sym("office-chart-pie", s(circ(8, 8, 6)), s("M8 2v6h6"))
sym("office-chart-bar", s("M2.5 13.5h11M4.5 13.5v-5M8 13.5v-9M11.5 13.5v-7"))
sym("speedometer", s("M2.3 11.5a6 6 0 1 1 11.4 0"), s("M8 9.5l2.8-3"))
sym("measure", s(rr(1.5, 5.5, 13, 5, 1)), s("M4 5.5v2M6.5 5.5v1.3M9 5.5v2M11.5 5.5v1.3"))

# media
sym("media-playback-start", s("M5 3.5v9l7.5-4.5z"))
sym("media-playback-pause", s(rr(4, 3, 2.5, 10, 1)), s(rr(9.5, 3, 2.5, 10, 1)))
sym("media-playback-stop", s(rr(3.5, 3.5, 9, 9, 1.5)))
sym("media-skip-forward", s("M3.5 3.5v9l6.5-4.5zM12.5 3.5v9"))
sym("media-skip-backward", s("M12.5 3.5v9L6 8zM3.5 3.5v9"))
sym("media-seek-forward", s("M2 4v8l5-4zM8.5 4v8l5-4z"))
sym("media-seek-backward", s("M14 4v8L9 8zM7.5 4v8l-5-4z"))
sym("media-playlist-repeat", s("M3.5 9V7A2.5 2.5 0 0 1 6 4.5h7M11 2.5l2 2-2 2M12.5 7v2a2.5 2.5 0 0 1-2.5 2.5H3M5 13.5l-2-2 2-2"))
sym("media-playlist-shuffle",
    s("M2 4.5h2.5c3 0 4 7 7 7H14M2 11.5h2.5c1.2 0 2-1 2.6-2.3M9.9 6.8c.6-1.3 1.4-2.3 2.6-2.3H14M12 2.5l2 2-2 2M12 9.5l2 2-2 2"))
sym("media-eject", s("M3 9.5 8 4l5 5.5zM3 12.5h10"))
sym("media-record", f(circ(8, 8, 4.5), "n"))
SPEAKER = "M1.5 6v4h2.5l3.5 3V3L4 6z"
sym("audio-volume-muted audio-volume-off audio-off", s(SPEAKER), s("M10 6l4 4M14 6l-4 4"))
sym("audio-volume-low audio-volume-zero", s(SPEAKER), s("M10 6.5a2 2 0 0 1 0 3"))
sym("audio-volume-medium", s(SPEAKER), s("M10 6.5a2 2 0 0 1 0 3M11.8 4.8a4.5 4.5 0 0 1 0 6.4"))
sym("audio-volume-high audio-on audio-speakers-symbolic", s(SPEAKER), s("M10 6.5a2 2 0 0 1 0 3M11.8 4.8a4.5 4.5 0 0 1 0 6.4M13.4 3.2a6.8 6.8 0 0 1 0 9.6"))

# session and system
sym("system-shutdown application-exit-shutdown", s("M8 1.8v5.7M4.6 4.1a5.5 5.5 0 1 0 6.8 0"))
sym("system-suspend system-suspend-hibernate redshift-status-on night-light", s("M13 9.8A5.5 5.5 0 1 1 6.2 3a4.5 4.5 0 0 0 6.8 6.8z"))
sym("system-log-out application-exit", s("M6.5 2.5h-3a1 1 0 0 0-1 1v9a1 1 0 0 0 1 1h3M10.5 5l3 3-3 3M13.5 8H6"))
LOCK = [s(rr(3.5, 7, 9, 7, 1.5)), f(circ(8, 10.5, .9))]
sym("system-lock-screen object-locked lock", *LOCK, s("M5.5 7V5a2.5 2.5 0 0 1 5 0v2"))
sym("object-unlocked unlock", *LOCK, s("M5.5 7V5a2.5 2.5 0 0 1 4.9-.7"))
PERSON = [s(circ(8, 5, 2.5)), s("M3 13.5c.4-2.6 2.5-4 5-4s4.6 1.4 5 4")]
sym("user im-user user-identity system-switch-user avatar-default", *PERSON)
sym("list-add-user user-new", s(circ(6.5, 5, 2.5)), s("M2 13.5c.4-2.6 2.2-4 4.5-4 1 0 1.9.2 2.6.7M12 9v5M9.5 11.5h5"))
sym("system-users user-group", s(circ(6, 5, 2.2)), s("M1.5 13c.4-2.4 2.2-3.7 4.5-3.7s4.1 1.3 4.5 3.7"),
    s("M10.3 3a2.2 2.2 0 1 1 .7 4.2M11.8 9.4c1.5.4 2.5 1.6 2.7 3.6"))
sym("system-software-update update-low update-high", s("M13.5 8A5.5 5.5 0 1 1 11.9 4.1M12.5 1.5v3h-3"), s("M8 5.5v5M6 8.5l2 2 2-2"))
sym("update-none", s("M13.5 8A5.5 5.5 0 1 1 11.9 4.1M12.5 1.5v3h-3"), s("M5.8 8.2 7.4 9.8 10.3 6.6"))
sym("notifications notification-inactive preferences-desktop-notification-symbolic", s("M4 11.5v-4a4 4 0 0 1 8 0v4l1.5 1.5h-11zM6.5 13.5a1.5 1.5 0 0 0 3 0"))
sym("notification-active notifications-new", s("M4 11.5v-4a4 4 0 0 1 8 0v4l1.5 1.5h-11zM6.5 13.5a1.5 1.5 0 0 0 3 0"), f(circ(12.3, 3.7, 2.2), "a"))
sym("notifications-disabled notification-disabled", s("M4 11.5v-4a4 4 0 0 1 8 0v4l1.5 1.5h-11zM6.5 13.5a1.5 1.5 0 0 0 3 0M2 2l12 12"))
sym("wallet-open wallet-closed", s(rr(1.5, 3.5, 13, 10, 2)), s("M10.5 7h4v3.5h-4a1.75 1.75 0 0 1 0-3.5z"))
sym("dialog-password-symbolic", s(circ(5.5, 10.5, 3)), s("M7.6 8.4 13.5 2.5M11 5l1.8 1.8M12.3 3.7l1.5 1.5"))

# network, connectivity, power
sym("network-wired network-wired-activated", s(rr(5.5, 1.5, 5, 4, 1)), s("M8 5.5v3M3.5 10.5v-2h9v2"), s(rr(1.5, 10.5, 4, 4, 1)), s(rr(10.5, 10.5, 4, 4, 1)))
sym("network-wired-disconnected network-wired-unavailable", s(rr(5.5, 1.5, 5, 4, 1)), s("M8 5.5v3M3.5 10.5v-2h9v2"), s(rr(1.5, 10.5, 4, 4, 1)), s(rr(10.5, 10.5, 4, 4, 1)), s("M2 2l12 12", "n"))
WIFI = ["M5.7 10.2a3.3 3.3 0 0 1 4.6 0", "M3.6 8a6.3 6.3 0 0 1 8.8 0", "M1.5 5.8a9.3 9.3 0 0 1 13 0"]


def wifi(level, role="fg"):
    els = [f(circ(8, 12.3, 1.1), role)]
    for i, d in enumerate(WIFI):
        els.append(s(d, role, **({} if i < level else {"opacity": ".35"})))
    return els


sym("network-wireless network-wireless-signal-excellent network-wireless-connected-100 network-wireless-100", *wifi(3))
sym("network-wireless-signal-good network-wireless-connected-75 network-wireless-75", *wifi(3))
sym("network-wireless-signal-ok network-wireless-connected-50 network-wireless-50", *wifi(2))
sym("network-wireless-signal-low network-wireless-signal-weak network-wireless-connected-25 network-wireless-25", *wifi(1))
sym("network-wireless-signal-none network-wireless-connected-00 network-wireless-0", *wifi(0))
sym("network-wireless-disconnected network-wireless-offline network-wireless-off", *wifi(0), s("M2 2l12 12"))
sym("network-bluetooth bluetooth bluetooth-active", s("M4.5 5l7 6-3.5 3V2l3.5 3-7 6"))
sym("bluetooth-disabled network-bluetooth-inactive", s("M4.5 5l7 6-3.5 3V2l3.5 3-7 6", opacity=".5"), s("M2 2l12 12"))
PLANE = "M8 1.5c.8 0 1.2.8 1.2 1.6v3.4l5 3V11l-5-1.5v3l1.5 1.2V15L8 14.2 5.3 15v-1.3l1.5-1.2v-3l-5 1.5V9.5l5-3V3.1c0-.8.4-1.6 1.2-1.6z"
sym("network-flightmode-on airplane-mode", s(PLANE))
sym("network-flightmode-off airplane-mode-disabled", s(PLANE, opacity=".5"), s("M2 2l12 12"))
SHIELD = "M8 1.5 13 3.5v4c0 3.3-2.2 5.9-5 7-2.8-1.1-5-3.7-5-7v-4z"
sym("network-vpn security-high-symbolic", s(SHIELD), s("M5.8 8.2 7.4 9.8l2.9-3.2"))


def battery(pct, charging=False):
    role = "n" if pct <= 10 else ("u" if pct <= 20 else "fg")
    els = [s(rr(1.5, 4.5, 11.5, 7, 1.5)), s("M14.5 6.5v3")]
    w = 8.5 * pct / 100
    if w > 0.3:
        els.append(f(rr(3, 6, w, 4, .6), "p" if charging else role, **({"opacity": ".55"} if charging else {})))
    if charging:
        els.append(f("M8.6 4.6 5.4 8.4h2.4l-.7 3 3.3-3.9H8z", "fg"))
    elif pct == 0:
        els.append(s("M7.25 6.2v2.3", "n"))
    return els


for pct in range(0, 101, 10):
    for ch in (False, True):
        suffix = "-charging" if ch else ""
        names = [f"battery-level-{pct}{suffix}", f"battery-{pct:03d}{suffix}"]
        sym(" ".join(names), *battery(pct, ch))
sym("battery-full battery-good battery", *battery(90))
sym("battery-full-charging battery-full-charged battery-good-charging", *battery(90, True))

# power profiles: a leaf (save), scales (balanced), a rocket (performance)
sym("battery-profile-powersave", s("M3 13C3 7 6.5 3 13.5 2.5 13.5 9 10 13 4.5 12.5"), s("M3 13l6-6"))
sym("battery-profile-balanced",
    s("M8 2.5v11M5 13.5h6M3 4.5h10M3 4.5 1.5 9h3zM13 4.5 11.5 9h3zM1.5 9a1.5 1.5 0 0 0 3 0M11.5 9a1.5 1.5 0 0 0 3 0"))
sym("battery-profile-performance", s("M9.5 3.5c1.5-1.2 3-1.5 4-1.5 0 1-.3 2.5-1.5 4l-5 5-2.5-2.5z"),
    s("M6 6.5H3.5l-1.5 2 2.5.5M9.5 10v2.5l-2 1.5-.5-2.5M4.5 11.5l-2 2"))
sym("battery-low battery-caution", *battery(20))
sym("battery-empty", *battery(0))
sym("battery-low-charging battery-caution-charging battery-empty-charging", *battery(20, True))
sym("battery-missing", s(rr(1.5, 4.5, 11.5, 7, 1.5), opacity=".5"), s("M14.5 6.5v3", opacity=".5"), s("M5.5 6l4 4M9.5 6l-4 4", "n"))
sym("brightness-high display-brightness", s(circ(8, 8, 2.8)),
    s("M8 1.5v1.5M8 13v1.5M1.5 8H3M13 8h1.5M3.4 3.4l1.1 1.1M11.5 11.5l1.1 1.1M3.4 12.6l1.1-1.1M11.5 4.5l1.1-1.1"))
sym("brightness-low", s(circ(8, 8, 2.8)), f(circ(8, 2.8, .7)), f(circ(8, 13.2, .7)), f(circ(2.8, 8, .7)), f(circ(13.2, 8, .7)),
    f(circ(4.3, 4.3, .7)), f(circ(11.7, 11.7, .7)), f(circ(4.3, 11.7, .7)), f(circ(11.7, 4.3, .7)))

# internal glyphs (used inside folders, files and tiles, not exported)
sym("_image", s(rr(1.5, 2.5, 13, 11, 2)), s("M1.8 11.5 5.3 8l3 3 2-2 3.9 3.9"), s(circ(10.5, 6, 1.3)))
sym("_note", s("M6 12.5V3.5l7-1.5v9"), s(circ(4.3, 12.3, 1.8)), s(circ(11.3, 10.8, 1.8)))
sym("_film", s(rr(1.5, 3, 13, 10, 1.5)), s("M6.5 6v4l3.5-2z"))
sym("_lines", s("M4 4.5h8M4 7.5h8M4 10.5h5"))
sym("_box", s("M2.5 5 8 2.5 13.5 5v6.5L8 14 2.5 11.5zM2.5 5 8 7.5 13.5 5M8 7.5V14"))
sym("_monitor", s(rr(1.5, 2.5, 13, 9, 1.5)), s("M5.5 14h5M8 11.5V14"))
sym("_folder", s("M1.5 4a1 1 0 0 1 1-1h4L8 4.5h5.5a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1z"), s("M1.5 6.5h13"))
sym("_books", s(rr(2, 2.5, 2.5, 11, .6)), s(rr(6, 2.5, 2.5, 11, .6)), s("M10.3 3.4l2.4-.6 2.6 10.1-2.4.6z"))
sym("_gamepad", s("M5 4.5h6a3.5 3.5 0 0 1 3.4 2.7l.8 3.5a1.6 1.6 0 0 1-2.7 1.5L11 10.5H5l-1.5 1.7A1.6 1.6 0 0 1 .8 10.7l.8-3.5A3.5 3.5 0 0 1 5 4.5z"),
    s("M4.5 6.3v2.5M3.25 7.55h2.5"), f(circ(11, 6.8, .75)), f(circ(12.3, 8.4, .75)))
sym("_mouse", s(rr(4.5, 1.5, 7, 13, 3.5)), s("M8 4v2.5"))
sym("_keyboard", s(rr(1.5, 4, 13, 8.5, 1.5)), s("M5.5 10h5"),
    f(rr(3.5, 6, 1.3, 1.3, .3)), f(rr(5.9, 6, 1.3, 1.3, .3)), f(rr(8.3, 6, 1.3, 1.3, .3)), f(rr(10.7, 6, 1.3, 1.3, .3)))
sym("_touchpad", s(rr(1.5, 2.5, 13, 11, 1.5)), s("M1.5 10.5h13M8 10.5v3"))
sym("_tablet", s(rr(2.5, 1.5, 11, 13, 1.5)), s("M7 12.5h2"))
sym("_phone", s(rr(4.5, 1.5, 7, 13, 1.5)), s("M7 12.5h2"))
sym("_camera", s("M1.5 5.5a1 1 0 0 1 1-1h2.3l1.2-2h4l1.2 2h2.3a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1z"), s(circ(8, 8.5, 2.5)))
sym("_headphones", s("M2.5 12V8.5a5.5 5.5 0 0 1 11 0V12"), s(rr(1.5, 9.5, 3, 4.5, 1)), s(rr(11.5, 9.5, 3, 4.5, 1)))
sym("_speaker", s(rr(3.5, 1.5, 9, 13, 1.5)), s(circ(8, 10, 2.2)), f(circ(8, 4.8, .8)))
sym("_mic", s(rr(5.5, 1.5, 5, 8, 2.5)), s("M3.5 7.5a4.5 4.5 0 0 0 9 0M8 12v2.5"))
sym("_scanner", s(rr(1.5, 7.5, 13, 5, 1.5)), s("M3 5.5h10M11 10h1"))
sym("_terminal", s(rr(1.5, 2.5, 13, 11, 1.5)), s("M4.5 6.5l2 2-2 2M8 10.5h3.5"))
sym("_calc", s(rr(3, 1.5, 10, 13, 1.5)), s(rr(5, 3.5, 6, 2.5, .5)),
    f(circ(5.7, 8.7, .7)), f(circ(8, 8.7, .7)), f(circ(10.3, 8.7, .7)), f(circ(5.7, 11.3, .7)), f(circ(8, 11.3, .7)), f(circ(10.3, 11.3, .7)))
sym("_drive", s(rr(1.5, 4.5, 13, 7, 1.5)), s("M1.5 9h13"), f(circ(11.8, 10.2, .6)))
sym("_disc", s(circ(8, 8, 6)), s(circ(8, 8, 1.6)))
sym("_bag", s("M3 5.5h10l-.8 8a1 1 0 0 1-1 .9H4.8a1 1 0 0 1-1-.9zM5.5 5.5v-1a2.5 2.5 0 0 1 5 0v1"))
sym("_calendar", s(rr(2, 3, 12, 11, 1.5)), s("M2 6.5h12M5 1.5v3M11 1.5v3"), f(circ(5.5, 9.3, .7)), f(circ(8, 9.3, .7)), f(circ(10.5, 9.3, .7)), f(circ(5.5, 11.7, .7)))
sym("_cursor", s("M4 2v11l3-3 2 4.5 1.8-.8-2-4.4h4z"))
sym("_sparkle", s("M7 1.5l1.3 3.9 3.9 1.3-3.9 1.3L7 11.9 5.7 8 1.8 6.7l3.9-1.3z"), s("M12.2 9.5l.6 1.7 1.7.6-1.7.6-.6 1.7-.6-1.7-1.7-.6 1.7-.6z"))
sym("_access", s(circ(8, 8, 6.3)), f(circ(8, 4.6, 1)), s("M4.5 6.6 8 7.4l3.5-.8M8 7.4v2.4l-1.8 3M8 9.8l1.8 3"))
sym("_bolt", s("M9.5 1.5 3.5 9h4l-1 5.5 6-7.5h-4z"))
sym("_bubble", s("M2.5 4A1.5 1.5 0 0 1 4 2.5h8A1.5 1.5 0 0 1 13.5 4v6a1.5 1.5 0 0 1-1.5 1.5H7l-3 2.5v-2.5A1.5 1.5 0 0 1 2.5 10z"))
sym("_smile", s(circ(8, 8, 6)), s("M5.5 9.5a3 3 0 0 0 5 0"), f(circ(6, 6.5, .8)), f(circ(10, 6.5, .8)))
sym("_palette", *SYM["color-management"][:1], f(circ(4.8, 7.5, 1)), f(circ(6.5, 4.6, 1)), f(circ(9.8, 4.6, 1)))
sym("_brush", s("M13.5 2.5 8 9M6.3 8.6c-1.8-.2-3 1-3 2.5 0 1.3-.7 2-1.8 2.4 2.4.9 5.5.3 6-2.2.2-1-.4-2.4-1.2-2.7z"))
sym("_window", *SYM["window"])
sym("_windows", s(rr(4.5, 4.5, 10, 9, 1.5)), s("M4.5 7.5h10M11.5 2.5h-8a2 2 0 0 0-2 2v6"))
sym("_key", *SYM["dialog-password-symbolic"])
sym("_shield", s(SHIELD))
sym("_info", *SYM["help-about"])
sym("_question", *SYM["help-contents"])
sym("_omega", s("M3 13.5h3v-1.8A4.8 4.8 0 1 1 10 11.7v1.8h3"))
sym("_scissors-rect", s("M2.5 5.5v-2a1 1 0 0 1 1-1h2M10.5 2.5h2a1 1 0 0 1 1 1v2M13.5 10.5v2a1 1 0 0 1-1 1h-2M5.5 13.5h-2a1 1 0 0 1-1-1v-2"), s(circ(8, 8, 2.3)))
sym("_pdf", s(PAGE), s("M5.5 7.5h5M5.5 10h5M5.5 12.5h3"))
sym("_grid", s(rr(2, 2.5, 12, 11, 1.5)), s("M2 6.2h12M2 9.8h12M6.5 2.5v11"))
sym("_slides", s(rr(1.5, 2.5, 13, 8.5, 1.5)), s("M8 11v3M5.5 14.5h5"), s("M5 8.5l2-2.5 1.5 1.5 2.5-3"))
sym("_doc", s(PAGE), s("M5.5 8h5M5.5 10.5h5"))
sym("_gear", *SYM["configure"])
sym("_db", s("M2.5 3.8c0-1 2.5-1.8 5.5-1.8s5.5.8 5.5 1.8v8.4c0 1-2.5 1.8-5.5 1.8s-5.5-.8-5.5-1.8z"),
    s("M2.5 3.8c0 1 2.5 1.8 5.5 1.8s5.5-.8 5.5-1.8M2.5 8c0 1 2.5 1.8 5.5 1.8s5.5-.8 5.5-1.8"))
sym("_rss", s("M3 7.5a5.5 5.5 0 0 1 5.5 5.5M3 3.5A9.5 9.5 0 0 1 12.5 13"), f(circ(3.8, 12.2, 1.2)))
sym("_wifi", *wifi(3))
sym("_vcard", s(rr(1.5, 3, 13, 10, 1.5)), s(circ(5.5, 7, 1.5)), s("M3.3 11c.3-1.3 1.1-2 2.2-2s1.9.7 2.2 2M9.5 6.5h3M9.5 9h3"))


# --------------------------------------------------------------------------
# outlines: GTK recolors symbolic icons by forcing a fill on every path and
# ignores strokes, so the symbols are written as filled outlines of their
# strokes (round caps and joins). The pieces overlap and all turn the same
# way; with the nonzero rule they add up to the stroke.
_CMD = re.compile(r"([MmLlHhVvCcSsAaZz])([^MmLlHhVvCcSsAaZz]*)")
_NUM = re.compile(r"[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?")


def _arc_args(text):
    out, i = [], 0
    while i < len(text):
        if text[i] in " ,\t\n":
            i += 1
            continue
        if len(out) % 7 in (3, 4):  # the two flags: one character each
            out.append(float(text[i]))
            i += 1
            continue
        m = _NUM.match(text, i)
        out.append(float(m.group()))
        i = m.end()
    return out


def _arc_points(x1, y1, rx, ry, phi, fa, fs, x2, y2):
    """Points along an SVG arc (without the start), after SVG 1.1 F.6.5."""
    if rx == 0 or ry == 0 or (x1 == x2 and y1 == y2):
        return [(x2, y2)]
    rx, ry, p = abs(rx), abs(ry), math.radians(phi)
    cp, sp = math.cos(p), math.sin(p)
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
    lam = x1p ** 2 / rx ** 2 + y1p ** 2 / ry ** 2
    if lam > 1:
        rx, ry = rx * math.sqrt(lam), ry * math.sqrt(lam)
    num = rx ** 2 * ry ** 2 - rx ** 2 * y1p ** 2 - ry ** 2 * x1p ** 2
    co = math.sqrt(max(0, num / (rx ** 2 * y1p ** 2 + ry ** 2 * x1p ** 2)))
    if fa == fs:
        co = -co
    cxp, cyp = co * rx * y1p / ry, -co * ry * x1p / rx
    cx, cy = cp * cxp - sp * cyp + (x1 + x2) / 2, sp * cxp + cp * cyp + (y1 + y2) / 2
    t1 = math.atan2((y1p - cyp) / ry, (x1p - cxp) / rx)
    t2 = math.atan2((-y1p - cyp) / ry, (-x1p - cxp) / rx)
    dt = t2 - t1
    if fs and dt < 0:
        dt += 2 * math.pi
    elif not fs and dt > 0:
        dt -= 2 * math.pi
    n = max(2, math.ceil(abs(dt) / math.radians(10)))
    pts = []
    for k in range(1, n + 1):
        t = t1 + dt * k / n
        x, y = rx * math.cos(t), ry * math.sin(t)
        pts.append((cp * x - sp * y + cx, sp * x + cp * y + cy))
    pts[-1] = (x2, y2)
    return pts


def _cubic_points(p0, p1, p2, p3):
    n = max(4, math.ceil(math.dist(p0, p1) + math.dist(p1, p2) + math.dist(p2, p3)) * 2)
    pts = []
    for k in range(1, n + 1):
        t = k / n
        u = 1 - t
        pts.append(tuple(u ** 3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t ** 3 * d
                         for a, b, c, d in zip(p0, p1, p2, p3)))
    return pts


def flatten(d):
    """The subpaths of d as ([points], closed)."""
    subs, cur, start, pos, ctrl = [], None, (0, 0), (0, 0), None
    for cmd, args in _CMD.findall(d):
        rel = cmd.islower()
        C = cmd.upper()
        if C == "Z":
            if cur:
                subs.append((cur, True))
            cur, pos, ctrl = None, start, None
            continue
        v = _arc_args(args) if C == "A" else [float(x) for x in _NUM.findall(args)]
        size = {"M": 2, "L": 2, "H": 1, "V": 1, "C": 6, "S": 4, "A": 7}[C]
        for i in range(0, len(v), size):
            a = v[i:i + size]
            ox, oy = pos if rel else (0, 0)
            if C == "M" and i == 0:
                if cur and len(cur) > 1:
                    subs.append((cur, False))
                pos = start = (a[0] + ox, a[1] + oy)
                cur, ctrl = [pos], None
                continue
            if cur is None:
                cur = [pos]
            if C in "ML":
                new = [(a[0] + ox, a[1] + oy)]
            elif C == "H":
                new = [(a[0] + (pos[0] if rel else 0), pos[1])]
            elif C == "V":
                new = [(pos[0], a[0] + (pos[1] if rel else 0))]
            elif C in "CS":
                if C == "C":
                    c1, c2, e = (a[0] + ox, a[1] + oy), (a[2] + ox, a[3] + oy), (a[4] + ox, a[5] + oy)
                else:
                    c1 = (2 * pos[0] - ctrl[0], 2 * pos[1] - ctrl[1]) if ctrl else pos
                    c2, e = (a[0] + ox, a[1] + oy), (a[2] + ox, a[3] + oy)
                new = _cubic_points(pos, c1, c2, e)
                ctrl = c2
            else:
                new = _arc_points(pos[0], pos[1], a[0], a[1], a[2], a[3], a[4], a[5] + ox, a[6] + oy)
            if C not in "CS":
                ctrl = None
            cur += new
            pos = new[-1]
    if cur and len(cur) > 1:
        subs.append((cur, False))
    return subs


def _dashed(subs, pattern):
    out = []
    for pts, closed in subs:
        if closed:
            pts = pts + [pts[0]]
        on, k, left = True, 0, pattern[0]
        piece = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            seg = math.dist(a, b)
            t = 0
            while seg - t > left:
                t += left
                p = (a[0] + (b[0] - a[0]) * t / seg, a[1] + (b[1] - a[1]) * t / seg)
                if on:
                    out.append((piece + [p], False))
                on, k = not on, (k + 1) % len(pattern)
                left, piece = pattern[k], [p]
            left -= seg - t
            piece.append(b)
        if on and len(piece) > 1:
            out.append((piece, False))
    return out


def _fmt(v):
    return f"{round(v, 3):g}"


def _poly(pts):
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
    if area < 0:
        pts = pts[::-1]
    return "M" + " ".join(f"{_fmt(x)} {_fmt(y)}" for x, y in pts) + "z"


def _dot(p, r):
    x, y = p
    return (f"M{_fmt(x - r)} {_fmt(y)}A{_fmt(r)} {_fmt(r)} 0 0 1 {_fmt(x + r)} {_fmt(y)}"
            f"A{_fmt(r)} {_fmt(r)} 0 0 1 {_fmt(x - r)} {_fmt(y)}z")


def outline(d, width, dash=None):
    r = width / 2
    subs = flatten(d)
    if dash:
        subs = _dashed(subs, dash)
    out = []
    for pts, closed in subs:
        pts = [p for i, p in enumerate(pts) if i == 0 or math.dist(p, pts[i - 1]) > 1e-6]
        if closed and len(pts) > 1 and math.dist(pts[0], pts[-1]) < 1e-6:
            pts.pop()
        if len(pts) == 1:
            out.append(_dot(pts[0], r))
            continue
        segs = list(zip(pts, pts[1:])) + ([(pts[-1], pts[0])] if closed else [])
        normals = []
        for a, b in segs:
            ln = math.dist(a, b)
            nx, ny = -(b[1] - a[1]) / ln * r, (b[0] - a[0]) / ln * r
            normals.append((nx, ny))
            out.append(_poly([(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny),
                              (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)]))
        # joins between segments; caps at open ends
        joins = range(len(segs)) if closed else range(1, len(segs))
        for j in joins:
            v = segs[j][0]
            n1, n2 = normals[j - 1], normals[j]
            turn = abs(math.atan2(n1[0] * n2[1] - n1[1] * n2[0], n1[0] * n2[0] + n1[1] * n2[1]))
            if turn > math.radians(30):
                out.append(_dot(v, r))
            elif turn > 1e-3:
                for s_ in (1, -1):
                    out.append(_poly([v, (v[0] + s_ * n1[0], v[1] + s_ * n1[1]),
                                      (v[0] + s_ * n2[0], v[1] + s_ * n2[1])]))
        if not closed:
            out += [_dot(pts[0], r), _dot(pts[-1], r)]
    return "".join(out)


# --------------------------------------------------------------------------
# serialization
CLS = {"fg": "Text", "a": "Highlight", "n": "NegativeText", "p": "PositiveText", "u": "NeutralText"}
STYLE = ('<style id="current-color-scheme" type="text/css">'
         ".ColorScheme-Text{color:#dfdfdf;}.ColorScheme-Highlight{color:#5494fa;}"
         ".ColorScheme-NegativeText{color:#e5484d;}.ColorScheme-PositiveText{color:#2fb35e;}"
         ".ColorScheme-NeutralText{color:#f4b23c;}</style>")


def attrs(extra):
    return "".join(f' {k}="{v}"' for k, v in extra.items())


def el_symbolic(e):
    kind, d, role, extra = e
    cls = f'class="ColorScheme-{CLS[role]}"'
    if kind == "s":
        sw = float(extra.pop("stroke-width", 1))
        dash = extra.pop("stroke-dasharray", None)
        if "stroke-opacity" in extra:
            extra["fill-opacity"] = extra.pop("stroke-opacity")
        d = outline(d, sw, [float(x) for x in dash.split()] if dash else None)
    return f'<path {cls} d="{d}" fill="currentColor"{attrs(extra)}/>'


def symbolic_svg(els):
    body = "".join(el_symbolic((k, d, r, dict(x))) for k, d, r, x in els)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16">'
            f"{STYLE}{body}</svg>\n")


def glyph(name, x, y, size, color, width=1.35, accent=None, opacity=None):
    """A symbol as a fixed-color drawing inside a colored icon."""
    k = size / 16
    out = []
    for kind, d, role, extra in SYM[name]:
        extra = dict(extra)
        col = color if role == "fg" or accent is None else accent
        sw = float(extra.pop("stroke-width", 1)) * width
        if opacity is not None and "opacity" not in extra:
            extra["opacity"] = opacity
        if kind == "s":
            out.append(f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{sw:g}" stroke-linecap="round"'
                       f' stroke-linejoin="round"{attrs(extra)}/>')
        else:
            out.append(f'<path d="{d}" fill="{col}"{attrs(extra)}/>')
    return f'<g transform="translate({x:g} {y:g}) scale({k:g})">{"".join(out)}</g>'


class Defs:
    def __init__(self):
        self.items = []
        self.n = 0

    def lin(self, c1, c2, x1=0, y1=0, x2=0, y2=1, stops=None):
        self.n += 1
        gid = f"g{self.n}"
        st = stops or [(0, c1), (1, c2)]
        st = "".join(f'<stop offset="{o:g}" stop-color="{c}"/>' for o, c in st)
        self.items.append(f'<linearGradient id="{gid}" x1="{x1:g}" y1="{y1:g}" x2="{x2:g}" y2="{y2:g}">{st}</linearGradient>')
        return f"url(#{gid})"

    def svg(self, body, size=48):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">'
                f'<defs>{"".join(self.items)}</defs>{body}</svg>\n')


# --------------------------------------------------------------------------
# colored icons (48 px grid)
def tile(sym_name, color, glyph_color="#ffffff"):
    c1, c2 = TILE[color]
    D = Defs()
    bg = D.lin(c1, c2, 0, 0, 1, 1)
    shine = D.lin("#ffffff", "#ffffff", 0, 0, 0, 1, [(0, "#ffffff"), (0.5, "#ffffff")])
    body = (f'<path d="{rr(4, 5.5, 40, 40, 10)}" fill="#000" opacity=".22"/>'
            f'<path d="{rr(4, 4, 40, 40, 10)}" fill="{bg}"/>'
            f'<path d="{rr(4.5, 4.5, 39, 39, 9.5)}" fill="none" stroke="#fff" stroke-opacity=".28"/>'
            f'<path d="M14 4.5h20a9.5 9.5 0 0 1 9.5 9.5v1C35 20 22 21 4.5 19v-5A9.5 9.5 0 0 1 14 4.5z" fill="{shine}" opacity=".12"/>'
            + glyph(sym_name, 11, 11, 26, glyph_color, width=1.25))
    return D.svg(body)


FOLDER_BACK = "M4 11.5A3.5 3.5 0 0 1 7.5 8h10.1a3.5 3.5 0 0 1 2.5 1l2.4 2.5h18A3.5 3.5 0 0 1 44 15v22.5a3.5 3.5 0 0 1-3.5 3.5h-33A3.5 3.5 0 0 1 4 37.5z"
FOLDER_FRONT = "M4 20a3.5 3.5 0 0 1 3.5-3.5h11.7a3.5 3.5 0 0 0 2.4-1l1.5-1.5a3.5 3.5 0 0 1 2.4-1h15A3.5 3.5 0 0 1 44 16.5v21a3.5 3.5 0 0 1-3.5 3.5h-33A3.5 3.5 0 0 1 4 37.5z"
FOLDER_OPEN = "M9.2 19.5a3 3 0 0 1 2.8-2h31a2 2 0 0 1 1.9 2.7l-5.8 18.4A3.5 3.5 0 0 1 35.8 41H6a2 2 0 0 1-1.9-2.6z"


def folder(base, glyph_name=None, opened=False):
    light, dark = mix(base, "#ffffff", .38), mix(base, "#000000", .28)
    D = Defs()
    back = D.lin(mix(base, "#000000", .12), dark)
    front = D.lin(light, base)
    paper = D.lin("#ffffff", "#e3e8ef")
    body = (f'<path d="{FOLDER_BACK}" fill="{back}"/>'
            f'<path d="{rr(8.5, 12.5, 31, 22, 2)}" fill="{paper}"/>'
            f'<path d="{rr(11, 14.5, 20, 1.6, .8)}" fill="#c5ced9"/>')
    if opened:
        body += f'<path d="{FOLDER_OPEN}" fill="{front}"/>'
    else:
        body += (f'<path d="{FOLDER_FRONT}" fill="{front}"/>'
                 f'<path d="M4.5 20a3 3 0 0 1 3-3h11.7a4 4 0 0 0 2.8-1.2l1.5-1.5a3 3 0 0 1 2.1-.8h15a3 3 0 0 1 3 3"'
                 f' fill="none" stroke="#fff" stroke-opacity=".45"/>')
    if glyph_name:
        gc = mix(base, "#000000", .5) if lum(base) > .45 else mix(base, "#ffffff", .75)
        body += glyph(glyph_name, 16.5, 21.5, 15, gc, width=1.45, opacity=".8")
    return D.svg(body)


PAGE48 = "M11 4h17.5L38 13.5V41a3 3 0 0 1-3 3H11a3 3 0 0 1-3-3V7a3 3 0 0 1 3-3z"


def page(glyph_name, color, band=False):
    D = Defs()
    pg = D.lin("#ffffff", "#e9edf3")
    fold = D.lin("#e7ebf1", "#c3cbd6", 0, 0, 1, 1)
    c1, c2 = TILE[color]
    body = (f'<path d="{PAGE48}" transform="translate(0 1)" fill="#000" opacity=".16"/>'
            f'<path d="{PAGE48}" fill="{pg}"/>'
            f'<path d="M28.5 4v6.5a3 3 0 0 0 3 3H38z" fill="{fold}"/>'
            f'<path d="{PAGE48}" fill="none" stroke="#7b8594" stroke-opacity=".35"/>')
    if band:
        g = D.lin(c1, c2, 0, 0, 1, 1)
        body += f'<path d="M8 30h30v11a3 3 0 0 1-3 3H11a3 3 0 0 1-3-3z" fill="{g}"/>'
        body += glyph(glyph_name, 14, 9.5, 18, c2, width=1.5) if glyph_name else ""
    elif glyph_name:
        body += glyph(glyph_name, 12, 18, 20, c2, width=1.45)
    return D.svg(body)


def drive(kind):
    D = Defs()
    if kind == "optical":
        disc = D.lin("#f1f4f9", "#b7c2d6", 0, 0, 1, 1,
                     [(0, "#f3f5fa"), (.35, "#c9d6f0"), (.55, "#e9d8f3"), (.75, "#cfe9ee"), (1, "#aab6cb")])
        body = (f'<path d="{circ(24, 25, 20)}" fill="#000" opacity=".18"/>'
                f'<path d="{circ(24, 24, 20)}" fill="{disc}"/>'
                f'<path d="{circ(24, 24, 19.5)}" fill="none" stroke="#fff" stroke-opacity=".6"/>'
                f'<path d="{circ(24, 24, 7)}" fill="#dfe4ec"/>'
                f'<path d="{circ(24, 24, 3.2)}" fill="#8792a3"/>')
        return D.svg(body)
    if kind == "usb":
        body_g = D.lin("#5aaaff", "#1f66db")
        metal = D.lin("#eef1f5", "#aab3c0")
        body = (f'<path d="{rr(4, 18.5, 30, 15, 4)}" fill="#000" opacity=".2"/>'
                f'<path d="{rr(31, 18.5, 13, 11, 1.5)}" fill="{metal}"/>'
                f'<path d="{rr(35, 21, 2.5, 2, .4)}M{39}21h2.5v2H39z" fill="#6c7686"/>'
                f'<path d="{rr(4, 17, 30, 15, 4)}" fill="{body_g}"/>'
                f'<path d="{rr(4.5, 17.5, 29, 14, 3.5)}" fill="none" stroke="#fff" stroke-opacity=".3"/>'
                f'<path d="{circ(11, 24.5, 1.6)}" fill="#fff" opacity=".85"/>')
        return D.svg(body)
    if kind == "sd":
        g = D.lin("#5f6877", "#262b34")
        body = (f'<path d="M14 5h17l7 7v30a2 2 0 0 1-2 2H14a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z" transform="translate(0 1.5)" fill="#000" opacity=".2"/>'
                f'<path d="M14 5h17l7 7v30a2 2 0 0 1-2 2H14a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z" fill="{g}"/>'
                f'<path d="M16 8.5v6M20 8.5v6M24 8.5v6M28 8.5v6" stroke="#f4bd3c" stroke-width="2" stroke-linecap="round"/>'
                f'<path d="{rr(16, 22, 18, 15, 2)}" fill="#fff" opacity=".9"/>'
                f'<path d="{rr(18.5, 26, 13, 1.6, .8)}{rr(18.5, 30, 9, 1.6, .8)}" fill="#8792a3"/>')
        return D.svg(body)
    # hard disk / ssd / optical drive / encrypted: a flat slab
    top = D.lin("#f3f5f9", "#c4ccd8")
    strip = D.lin("#7e899a", "#4d5665") if kind != "ssd" else D.lin("#4b5260", "#22262e")
    body = (f'<path d="{rr(4, 15.5, 40, 20, 4)}" fill="#000" opacity=".2"/>'
            f'<path d="{rr(4, 14, 40, 20, 4)}" fill="{top}"/>'
            f'<path d="M4 26h40v4a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4z" fill="{strip}"/>'
            f'<path d="{rr(4.5, 14.5, 39, 19, 3.5)}" fill="none" stroke="#fff" stroke-opacity=".55"/>'
            f'<path d="{circ(38.5, 30, 1.4)}" fill="#3fe08a"/>')
    if kind == "ssd":
        body += f'<path d="M9 19.5h14M9 22h9" stroke="#8792a3" stroke-width="1.5" stroke-linecap="round"/>'
    elif kind == "optical-drive":
        body += f'<path d="{rr(9, 19, 24, 2.4, 1.2)}" fill="#8792a3"/>'
    elif kind == "encrypted":
        body += glyph("object-locked", 9, 15.5, 10, "#5e6878", width=1.5)
    else:
        body += f'<path d="{circ(11, 30, 1.1)}{circ(15, 30, 1.1)}" fill="#c4ccd8" opacity=".7"/>'
    return D.svg(body)


def screen_device(kind):
    D = Defs()
    bezel = D.lin("#4a515d", "#1f232a")
    scr = D.lin("#62b2ff", "#6a52e6", 0, 0, 1, 1, [(0, "#5fc0ff"), (.55, "#4c7cf0"), (1, "#7a4fe0")])
    stand = D.lin("#dfe4eb", "#9aa4b2")
    if kind == "phone":
        body = (f'<path d="{rr(13, 5.5, 22, 39, 5)}" fill="#000" opacity=".2"/>'
                f'<path d="{rr(13, 4, 22, 39, 5)}" fill="{bezel}"/>'
                f'<path d="{rr(15, 6, 18, 35, 3.5)}" fill="{scr}"/>'
                f'<path d="{rr(20.5, 7.5, 7, 1.6, .8)}" fill="#1f232a"/>'
                f'<path d="M15 26c6-4 12-3 18-8v19.5a3.5 3.5 0 0 1-3.5 3.5h-11A3.5 3.5 0 0 1 15 37.5z" fill="#fff" opacity=".14"/>')
        return D.svg(body)
    if kind == "laptop":
        body = (f'<path d="{rr(8, 8, 32, 22, 2.5)}" fill="{bezel}"/>'
                f'<path d="{rr(10, 10, 28, 18, 1)}" fill="{scr}"/>'
                f'<path d="M10 22c7-3 15-2 28-7v12a1 1 0 0 1-1 1H11a1 1 0 0 1-1-1z" fill="#fff" opacity=".14"/>'
                f'<path d="M5 31h38l-1.3 4.2a2.5 2.5 0 0 1-2.4 1.8H8.7a2.5 2.5 0 0 1-2.4-1.8z" fill="{stand}"/>'
                f'<path d="{rr(20, 31, 8, 1.6, .8)}" fill="#8792a3"/>')
        return D.svg(body)
    body = (f'<path d="M20 34h8l1.5 6h-11z" fill="{stand}"/>'
            f'<path d="{rr(13, 39, 22, 3, 1.5)}" fill="{stand}"/>'
            f'<path d="{rr(4, 7.5, 40, 28, 3)}" fill="#000" opacity=".2"/>'
            f'<path d="{rr(4, 6, 40, 28, 3)}" fill="{bezel}"/>'
            f'<path d="{rr(6, 8, 36, 24, 1.5)}" fill="{scr}"/>'
            f'<path d="M6 25c9-5 21-3 36-11v16.5a1.5 1.5 0 0 1-1.5 1.5h-33A1.5 1.5 0 0 1 6 30.5z" fill="#fff" opacity=".14"/>')
    return D.svg(body)


def trash(full):
    D = Defs()
    bin_g = D.lin("#f1f4f8", "#aeb8c6")
    rim = D.lin("#dfe4eb", "#9aa4b2")
    body = ""
    if full:
        p1 = D.lin("#ffffff", "#dde3ec")
        body += (f'<path d="{rr(13, 5, 13, 16, 1.5)}" transform="rotate(-12 19 13)" fill="{p1}" stroke="#8792a3" stroke-opacity=".5"/>'
                 f'<path d="{rr(22, 6, 13, 15, 1.5)}" transform="rotate(10 28 13)" fill="{p1}" stroke="#8792a3" stroke-opacity=".5"/>'
                 f'<path d="M16 9.5h7M16.3 12.5h6" stroke="#5494fa" stroke-width="1.4" stroke-linecap="round" transform="rotate(-12 19 13)"/>')
    body += (f'<path d="M9 14h30l-2.6 26.4a4 4 0 0 1-4 3.6H15.6a4 4 0 0 1-4-3.6z" fill="#000" opacity=".18" transform="translate(0 1.3)"/>'
             f'<path d="M9 14h30l-2.6 26.4a4 4 0 0 1-4 3.6H15.6a4 4 0 0 1-4-3.6z" fill="{bin_g}"/>'
             f'<path d="M18 20l.6 17M24 20v17M30 20l-.6 17" stroke="#fff" stroke-opacity=".7" stroke-width="1.6" stroke-linecap="round"/>'
             f'<path d="M18 21l.6 17M24 21v17M30 21l-.6 17" stroke="#7e899a" stroke-opacity=".35" stroke-width="1" stroke-linecap="round"/>'
             f'<path d="{rr(7, 12, 34, 4.5, 2.25)}" fill="{rim}"/>')
    return D.svg(body)


def status_badge(kind):
    D = Defs()
    if kind == "warning":
        g = D.lin("#ffd25e", "#f09a12")
        tri = "M21 7.8a3.5 3.5 0 0 1 6 0l15.6 27.4A3.5 3.5 0 0 1 39.6 40H8.4a3.5 3.5 0 0 1-3-4.8z"
        body = (f'<path d="{tri}" fill="#000" opacity=".18" transform="translate(0 1.3)"/>'
                f'<path d="{tri}" fill="{g}"/>'
                f'<path d="M24 17v10" stroke="#3a2a05" stroke-width="3.2" stroke-linecap="round"/>'
                f'<path d="{circ(24, 33, 2)}" fill="#3a2a05"/>')
        return D.svg(body)
    colors = {"information": "blue", "error": "red", "question": "indigo", "positive": "green",
              "security-high": "green", "security-medium": "amber", "security-low": "red"}
    c1, c2 = TILE[colors[kind]]
    g = D.lin(c1, c2, 0, 0, 1, 1)
    shape = circ(24, 24, 20) if not kind.startswith("security") else \
        "M24 4l16 6v11.5c0 10-6.8 18.6-16 22.5C14.8 40.1 8 31.5 8 21.5V10z"
    body = (f'<path d="{shape}" fill="#000" opacity=".18" transform="translate(0 1.3)"/>'
            f'<path d="{shape}" fill="{g}"/>')
    w = 'stroke="#fff" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round" fill="none"'
    if kind == "information":
        body += f'<path d="M24 21.5v11" {w}/><path d="{circ(24, 15.5, 2.2)}" fill="#fff"/>'
    elif kind == "error":
        body += f'<path d="M17.5 17.5l13 13M30.5 17.5l-13 13" {w}/>'
    elif kind == "question":
        body += (f'<path d="M18.5 18.5a5.5 5.5 0 1 1 7.6 5.1c-1.3.6-2.1 1.6-2.1 3v.9" {w}/>'
                 f'<path d="{circ(24, 33.5, 2.1)}" fill="#fff"/>')
    elif kind in ("positive", "security-high"):
        body += f'<path d="M16 24.5l5.5 5.5L32 18.5" {w}/>'
    elif kind == "security-medium":
        body += f'<path d="M24 14v12" {w}/><path d="{circ(24, 32.5, 2.1)}" fill="#fff"/>'
    elif kind == "security-low":
        body += f'<path d="M18.5 16.5l11 11M29.5 16.5l-11 11" {w}/>'
    return D.svg(body)


def emblem(sym_name, color):
    c1, c2 = TILE[color]
    D = Defs()
    g = D.lin(c1, c2, 0, 0, 1, 1)
    body = (f'<path d="{circ(8, 8, 7.5)}" fill="#fff"/>'
            f'<path d="{circ(8, 8, 6.6)}" fill="{g}"/>' + glyph(sym_name, 3.4, 3.4, 9.2, "#fff", width=1.8))
    return D.svg(body, 16)


sym("_link", s("M5 11.5V9a3.5 3.5 0 0 1 3.5-3.5h4M9.5 2.5l3 3-3 3"))


# --------------------------------------------------------------------------
# which names get which drawing
FOLDER_GLYPHS = {
    "": None, "-open": "OPEN",
    "-documents": "_doc", "-document": "_doc", "-text": "_lines", "-txt": "_lines", "-notes": "_lines",
    "-download": "download", "-downloads": "download",
    "-pictures": "_image", "-picture": "_image", "-images": "_image", "-image": "_image", "-image-people": "user",
    "-music": "_note", "-sound": "_note", "-podcast": "_mic",
    "-videos": "_film", "-video": "_film",
    "-desktop": "_monitor", "-publicshare": "system-users", "-public": "system-users",
    "-templates": "document-new", "-cloud": "cloud-upload", "-gdrive": "cloud-upload", "-onedrive": "cloud-upload",
    "-dropbox": "cloud-upload", "-owncloud": "cloud-upload",
    "-remote": "globe", "-network": "globe", "-root": "object-locked", "-favorites": "starred",
    "-bookmark": "bookmarks", "-important": "flag", "-recent": "clock", "-temp": "clock",
    "-locked": "object-locked", "-encrypted": "object-locked", "-unlocked": "object-unlocked", "-decrypted": "object-unlocked",
    "-development": "format-text-code", "-build": "configure", "-script": "_terminal", "-git": "format-text-code",
    "-html": "globe", "-java": "format-text-code", "-games": "_gamepad", "-trash": "edit-delete",
    "-mail": "mail-message", "-print": "document-print", "-tar": "_box", "-deb": "_box", "-rpm": "_box",
    "-flatpak": "_box", "-snap": "_box", "-appimage": "_box", "-library": "_books", "-book": "_books",
    "-chart": "office-chart-bar", "-table": "_grid", "-presentation": "_slides", "-database": "_db",
    "-log": "_lines", "-language": "globe", "-mac": None, "-windows": "_window", "-android": "_phone",
    "-activities": "virtual-desktops", "-calculate": "_calc", "-comic": "_books", "-crash": "dialog-cancel",
    "-design": "_brush", "-drawing": "_brush", "-paint": "_brush", "-docker": "_box", "-extension": "_box",
    "-sign": "document-edit", "-blender": None, "-godot": None,
}

PLACES_EXTRA = {
    "user-home": "go-home", "user-desktop": "_monitor", "folder_html": "globe", "stock_folder": None,
    "network-workgroup": "globe", "library-music": "_note", "inode-directory": None,
}

DEVICES = {
    "drive-harddisk": "hdd", "drive-harddisk-solidstate": "ssd", "drive-harddisk-encrypted": "encrypted",
    "drive-harddisk-root": "hdd", "drive-multidisk": "hdd", "drive-partition": "hdd", "drive-multipartition": "hdd",
    "drive-removable-media": "usb", "drive-removable-media-usb": "usb", "drive-removable-media-usb-pendrive": "usb",
    "media-flash": "sd", "media-flash-sd-mmc": "sd", "media-flash-memory-stick": "sd", "media-flash-smart-media": "sd",
    "media-optical": "optical", "media-optical-audio": "optical", "media-optical-data": "optical",
    "media-optical-dvd": "optical", "media-optical-blu-ray": "optical", "media-optical-recordable": "optical",
    "media-optical-video": "optical", "drive-optical": "optical-drive",
}
SCREENS = {"computer": "monitor", "video-display": "monitor", "monitor": "monitor", "computer-laptop": "laptop",
           "smartphone": "phone", "phone": "phone"}

# the single-colour symbol of every kind of drive and screen
sym("_hdd", s(rr(1.5, 4, 13, 8, 2)), s("M4 9.5h4"), f(circ(11.8, 9.5, .9)))
sym("_usb", s(rr(5, 6, 6, 8.5, 1.5)), s("M6.5 6V2h3v4"))
sym("_sd", s("M4 3.5A2 2 0 0 1 6 1.5h4L13 4.5v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"), s("M7 4.5v2M9.5 4.5v2"))
sym("_disc", s(circ(8, 8, 6.5)), s(circ(8, 8, 1.8)))
DEVICE_SYMBOLS = {"hdd": "_hdd", "ssd": "_hdd", "encrypted": "_hdd", "usb": "_usb", "sd": "_sd",
                  "optical": "_disc", "optical-drive": "_disc", "monitor": "_monitor", "laptop": "_monitor",
                  "phone": "_phone"}

# names whose picture elsewhere is coloured (Breeze drawings, our folders and
# badges): lists that show one style ask for name-symbolic, drawn here
sym("arrow-up-left", s("M11.5 11.5 4.5 4.5M4.5 10V4.5H10"))
sym("arrow-up-right", s("M4.5 11.5l7-7M6 4.5h5.5V10"))
sym("arrow-down-left", s("M11.5 4.5l-7 7M4.5 6v5.5H10"))
sym("arrow-down-right", s("M4.5 4.5l7 7M11.5 6v5.5H6"))
sym("_flask", s("M6 1.5h4M6.5 1.5V6L3 12.5a1.3 1.3 0 0 0 1.2 2h7.6a1.3 1.3 0 0 0 1.2-2L9.5 6V1.5M5 10h6"))
sym("_cpu", s(rr(4, 4, 8, 8, 1)), s("M6.5 4V1.5M9.5 4V1.5M6.5 14.5V12M9.5 14.5V12M4 6.5H1.5M4 9.5H1.5M14.5 6.5H12M14.5 9.5H12"))
sym("_netcard", s(rr(2.5, 4, 12, 7, 1)), s("M1.5 2v12M5 11v2.5h6V11"), s(rr(8, 6, 4, 3, .5)))
sym("_server", s(rr(2.5, 2, 11, 5, 1.5)), s(rr(2.5, 9, 11, 5, 1.5)), f(circ(5, 4.5, .8)), f(circ(5, 11.5, .8)))
TWINS = {
    "applications-internet": "globe", "applications-multimedia": "_note", "applications-graphics": "_image",
    "applications-games": "_gamepad", "applications-office": "document", "applications-development": "format-text-code",
    "applications-education": "_books", "applications-science": "_flask", "applications-utilities": "_calc",
    "applications-system": "configure",
    "user-trash": "edit-delete", "internet-web-browser": "globe", "weather-clear-night": "system-suspend",
    "folder": "_folder", "folder-open": "document-open", "folder-download": "download",
    "folder-music": "_note", "folder-pictures": "_image", "folder-locked": "object-locked",
    "system-file-manager": "_folder", "network-workgroup": "globe", "network-card": "_netcard",
    "cpu": "_cpu", "preferences-system-network-server": "_server",
    "preferences-desktop-text-to-speech": "audio-volume-high",
    "preferences-system-windows-effect-flipswitch": "_windows",
    "preferences-system-windows-effect-glide": "_sparkle",
    "preferences-system-windows-effect-minimize": "window-minimize",
    "org.kde.plasma.pager": "virtual-desktops", "security-medium": "_shield",
    "application-pdf": "_pdf", "application-zip": "_box", "audio-x-generic": "_note", "audio-mpeg": "_note",
    "input-keyboard-brightness": "_keyboard", "printer-group": "document-print",
    "video-display-brightness": "brightness-high", "system-suspend-inhibited": "system-suspend",
    "format-text-capitalize": "font", "format-text-uppercase": "font", "routeplanning": "globe",
    "text-x-script": "_terminal", "package-x-generic": "_box", "snap": "_box", "application-x-desktop": "_gear",
    "input-mouse-click-left": "_mouse", "input-mouse-click-middle": "_mouse", "input-mouse-click-right": "_mouse",
}

# device and settings tiles: name -> (glyph, color)
DEVICE_TILES = {
    "input-keyboard": ("_keyboard", "graphite"), "input-keyboard-virtual": ("_keyboard", "slate"),
    "input-mouse": ("_mouse", "graphite"), "input-touchpad": ("_touchpad", "graphite"),
    "input-tablet": ("_tablet", "graphite"), "input-touchscreen": ("_tablet", "slate"),
    "input-gamepad": ("_gamepad", "green"), "input-gaming": ("_gamepad", "green"),
    "printer": ("document-print", "slate"), "printer-group": ("document-print", "slate"), "printer-laser": ("document-print", "slate"),
    "scanner": ("_scanner", "slate"), "camera-photo": ("_camera", "graphite"),
    "camera-web": ("_camera", "graphite"), "camera-video": ("_film", "graphite"),
    "audio-headphones": ("_headphones", "graphite"), "audio-speakers": ("_speaker", "graphite"),
    "audio-input-microphone": ("_mic", "graphite"), "audio-card": ("_note", "graphite"),
}

PREFS = {
    "preferences-system": ("configure", "blue"),
    "preferences-desktop": ("_brush", "purple"),
    "preferences-desktop-theme": ("_palette", "purple"),
    "preferences-desktop-theme-global": ("_palette", "purple"),
    "preferences-desktop-theme-applications": ("_window", "indigo"),
    "preferences-desktop-theme-windowdecorations": ("_windows", "indigo"),
    "preferences-desktop-plasma-theme": ("_sparkle", "purple"),
    "preferences-desktop-color": ("_palette", "pink"),
    "preferences-desktop-icons": ("view-list-icons", "teal"),
    "preferences-desktop-cursors": ("_cursor", "slate"),
    "preferences-desktop-font": ("font", "indigo"),
    "preferences-desktop-font-installer": ("font", "indigo"),
    "preferences-desktop-wallpaper": ("_image", "teal"),
    "preferences-desktop-locale": ("globe", "cyan"),
    "preferences-desktop-keyboard": ("_keyboard", "graphite"),
    "preferences-desktop-keyboard-shortcut": ("_keyboard", "orange"),
    "preferences-desktop-mouse": ("_mouse", "graphite"),
    "preferences-desktop-touchpad": ("_touchpad", "graphite"),
    "preferences-desktop-tablet": ("_tablet", "graphite"),
    "preferences-desktop-touchscreen": ("_tablet", "slate"),
    "preferences-desktop-peripherals": ("_keyboard", "graphite"),
    "preferences-desktop-sound": ("audio-volume-high", "orange"),
    "preferences-desktop-multimedia": ("_note", "orange"),
    "preferences-desktop-notification": ("notifications", "red"),
    "preferences-desktop-notification-bell": ("notifications", "red"),
    "preferences-desktop-display": ("_monitor", "blue"),
    "preferences-desktop-display-randr": ("_monitor", "blue"),
    "preferences-desktop-effects": ("_sparkle", "purple"),
    "preferences-desktop-animations": ("_sparkle", "pink"),
    "preferences-desktop-accessibility": ("_access", "blue"),
    "preferences-desktop-activities": ("virtual-desktops", "teal"),
    "preferences-desktop-virtual": ("virtual-desktops", "indigo"),
    "preferences-desktop-default-applications": ("view-list-icons", "green"),
    "applications-all": ("view-list-icons", "green"),
    "preferences-desktop-filetype-association": ("document", "slate"),
    "preferences-desktop-baloo": ("edit-find", "orange"),
    "preferences-desktop-search": ("edit-find", "orange"),
    "plasma-search": ("edit-find", "orange"),
    "krunner": ("edit-find", "orange"),
    "preferences-desktop-gaming": ("_gamepad", "green"),
    "preferences-desktop-user": ("user", "blue"),
    "preferences-desktop-user-password": ("_key", "amber"),
    "preferences-desktop-thunderbolt": ("_bolt", "amber"),
    "preferences-desktop-feedback": ("_bubble", "teal"),
    "preferences-desktop-emoticons": ("_smile", "amber"),
    "preferences-desktop-screensaver": ("system-lock-screen", "indigo"),
    "preferences-desktop-launch-feedback": ("system-run", "slate"),
    "preferences-security": ("_shield", "indigo"),
    "preferences-smart-status": ("speedometer", "green"),
    "preferences-system-bluetooth": ("network-bluetooth", "blue"),
    "preferences-system-login": ("system-lock-screen", "slate"),
    "preferences-system-network": ("globe", "cyan"),
    "preferences-system-network-connection": ("_wifi", "cyan"),
    "preferences-system-network-proxy": ("globe", "slate"),
    "preferences-system-network-remote": ("_monitor", "teal"),
    "preferences-system-network-sharing": ("document-share", "teal"),
    "preferences-system-power-management": ("_bolt", "green"),
    "preferences-system-power": ("_bolt", "green"),
    "preferences-system-session-services": ("configure", "graphite"),
    "preferences-system-splash": ("_sparkle", "indigo"),
    "preferences-system-tabbox": ("_windows", "indigo"),
    "preferences-system-time": ("clock", "blue"),
    "preferences-system-users": ("system-users", "blue"),
    "preferences-system-windows": ("_window", "indigo"),
    "preferences-system-windows-actions": ("_window", "slate"),
    "preferences-system-windows-behavior": ("_window", "slate"),
    "preferences-system-windows-effect": ("_sparkle", "purple"),
    "preferences-system-disks": ("_drive", "graphite"),
    "preferences-devices-printer": ("document-print", "slate"),
    "preferences-online-accounts": ("cloud-upload", "blue"),
    "preferences-web-browser-shortcuts": ("globe", "cyan"),
    "preferences-desktop-display-color": ("color-management", "pink"),
    "preferences-kde-connect": ("_phone", "teal"),
    "preferences-other": ("view-more", "slate"),
}

# KDE apps only (Icon= names of KDE's own .desktop files) and the ReBreeze apps
APPS = {
    "org.kde.dolphin system-file-manager-dolphin dolphin": ("_folder", "blue"),
    "systemsettings preferences-system-settings org.kde.systemsettings": ("configure", "blue"),
    "utilities-terminal konsole org.kde.konsole": ("_terminal", "graphite"),
    "kate org.kde.kate": ("document-edit", "indigo"),
    "kwrite org.kde.kwrite accessories-text-editor": ("document-edit", "teal"),
    "spectacle org.kde.spectacle": ("_scissors-rect", "red"),
    "plasmadiscover org.kde.discover": ("_bag", "cyan"),
    "okular org.kde.okular": ("_doc", "red"),
    "gwenview org.kde.gwenview": ("_image", "green"),
    "ark org.kde.ark utilities-file-archiver": ("_box", "amber"),
    "utilities-system-monitor org.kde.plasma-systemmonitor ksysguard org.kde.ksysguard": ("office-chart-line", "green"),
    "accessories-calculator kcalc org.kde.kcalc": ("_calc", "orange"),
    "accessories-character-map kcharselect org.kde.kcharselect": ("_omega", "indigo"),
    "elisa org.kde.elisa": ("_note", "pink"),
    "dragonplayer org.kde.dragonplayer": ("_film", "red"),
    "kfind org.kde.kfind": ("edit-find", "blue"),
    "filelight org.kde.filelight": ("office-chart-pie", "orange"),
    "partitionmanager org.kde.partitionmanager": ("_drive", "slate"),
    "hwinfo kinfocenter org.kde.kinfocenter": ("_info", "blue"),
    "help-browser khelpcenter org.kde.khelpcenter": ("_question", "cyan"),
    "kwalletmanager kwalletmanager2 org.kde.kwalletmanager": ("wallet-open", "amber"),
    "kdeconnect org.kde.kdeconnect org.kde.kdeconnect.app": ("_phone", "teal"),
    "klipper org.kde.klipper": ("edit-paste", "slate"),
    "kmenuedit org.kde.kmenuedit": ("application-menu", "indigo"),
    "utilities-log-viewer org.kde.ksystemlog ksystemlog": ("_lines", "graphite"),
    "kolourpaint org.kde.kolourpaint": ("_brush", "pink"),
    "krdc org.kde.krdc": ("_monitor", "blue"),
    "krfb org.kde.krfb": ("document-share", "teal"),
    "skanpage org.kde.skanpage": ("_scanner", "cyan"),
    "kamoso org.kde.kamoso": ("_camera", "red"),
    "korganizer org.kde.korganizer": ("_calendar", "red"),
    "kmail org.kde.kmail org.kde.kmail2": ("mail-message", "blue"),
    "kaddressbook org.kde.kaddressbook": ("_vcard", "blue"),
    "akregator org.kde.akregator": ("_rss", "orange"),
    "kgpg org.kde.kgpg kleopatra org.kde.kleopatra": ("_key", "slate"),
    "dialog-password": ("_key", "slate"),
}

EMBLEMS = {
    "emblem-symbolic-link": ("_link", "graphite"), "emblem-locked": ("object-locked", "graphite"),
    "emblem-readonly": ("object-locked", "graphite"), "emblem-shared": ("document-share", "blue"),
    "emblem-favorite": ("starred", "amber"), "emblem-important": ("_bang", "orange"),
    "emblem-warning": ("_bang", "orange"), "emblem-error": ("window-close", "red"),
    "emblem-ok": ("dialog-ok", "green"), "emblem-success": ("dialog-ok", "green"),
    "emblem-checked": ("dialog-ok", "green"), "emblem-mounted": ("dialog-ok", "green"),
    "emblem-encrypted-locked": ("object-locked", "indigo"), "emblem-encrypted-unlocked": ("object-unlocked", "indigo"),
    "emblem-synchronizing": ("view-refresh", "blue"), "emblem-information": ("_i", "blue"),
}
sym("_bang", s("M8 3v6.5"), f(circ(8, 12.5, 1)))
sym("_i", s("M8 7v6"), f(circ(8, 3.8, 1)))

STATUS = {
    "dialog-information": "information", "data-information": "information", "dialog-error": "error",
    "data-error": "error", "dialog-warning": "warning", "data-warning": "warning",
    "dialog-question": "question", "dialog-positive": "positive", "data-success": "positive",
    "security-high": "security-high", "security-medium": "security-medium", "security-low": "security-low",
}

# mimetypes: category -> (glyph, color, band)
MIME_STYLE = {
    "text": ("_lines", "slate", False), "code": ("format-text-code", "purple", False),
    "script": ("_terminal", "graphite", False), "web": ("globe", "blue", False),
    "image": ("_image", "teal", False), "video": ("_film", "red", False), "audio": ("_note", "orange", False),
    "font": ("font", "indigo", False), "pdf": ("_pdf", "red", True), "archive": ("_box", "amber", True),
    "package": ("_box", "purple", True), "disc": ("_disc", "slate", True), "sheet": ("_grid", "green", True),
    "slides": ("_slides", "orange", True), "doc": ("_lines", "blue", True), "exec": ("_gear", "graphite", True),
    "config": ("_gear", "slate", False), "contact": ("_vcard", "blue", False), "calendar": ("_calendar", "red", False),
    "key": ("_key", "amber", False), "db": ("_db", "cyan", False), "book": ("_books", "teal", True),
    "generic": (None, "slate", False),
}


def mime_category(n):
    if n.startswith("inode-directory") or n in ("folder", "inode-directory"):
        return "folder"
    if n.startswith("image-"):
        return "disc" if "iso" in n else "image"
    if n.startswith("video-"):
        return "video"
    if n.startswith("audio-"):
        return "audio"
    if n.startswith("font-") or "font" in n:
        return "font"
    if any(k in n for k in ("html", "xhtml", "x-mozilla-bookmarks", "web")):
        return "web"
    if any(k in n for k in ("shellscript", "x-shell", "x-script", "-sh", "bash", "x-csh", "x-zsh", "perl", "ruby", "x-php", "x-lua")):
        return "script"
    if any(k in n for k in ("vcard", "x-vcard", "contact")):
        return "contact"
    if any(k in n for k in ("calendar", "ical", "vcalendar")):
        return "calendar"
    if any(k in n for k in ("pdf", "postscript", "x-dvi", "djvu", "x-xps", "oxps")):
        return "pdf"
    if any(k in n for k in ("epub", "x-mobipocket", "fictionbook", "x-cbr", "x-cbz", "comicbook", "x-cb7", "x-cbt")):
        return "book"
    if any(k in n for k in ("iso9660", "cd-image", "disk-image", "x-raw-disk", "x-qemu", "vmdk", "virtualbox", "x-apple-diskimage", "x-cue", "x-img")):
        return "disc"
    if any(k in n for k in ("rpm", "deb", "flatpak", "snap", "appimage", "x-apk", "x-msi", "java-archive", "x-xpinstall", "package", "x-sis")):
        return "package"
    if any(k in n for k in ("zip", "tar", "compress", "7z", "rar", "xz", "bzip", "gzip", "archive", "cpio", "lzma", "lzip", "zstd",
                            "arj", "x-ace", "lha", "lzh", "x-lz4", "x-lrzip", "x-cab", "x-ar", "x-stuffit")):
        return "archive"
    if any(k in n for k in ("spreadsheet", "excel", "sheet", "x-gnumeric", "csv", "x-kspread", "calc")):
        return "sheet"
    if any(k in n for k in ("presentation", "powerpoint", "slideshow", "x-kpresenter", "impress")):
        return "slides"
    if any(k in n for k in ("opendocument.text", "msword", "wordprocessing", "rtf", "abiword", "x-office-document",
                            "vnd.oasis.opendocument.text", "x-kword", "x-mswrite", "writer", "wordperfect", "ms-works")):
        return "doc"
    if any(k in n for k in ("sqlite", "database", "x-sql", "base", "x-kexi")):
        return "db"
    if any(k in n for k in ("pkcs", "x509", "pgp", "x-gpg", "certificate", "x-pem", "keyring", "x-java-keystore", "x-ssh")):
        return "key"
    if any(k in n for k in ("executable", "sharedlib", "x-object", "x-elf", "msdownload", "ms-dos", "x-core", "x-pie",
                            "x-mach", "x-msdos", "x-sharedlib", "x-library", "x-dll", "x-trash")):
        return "exec"
    if any(k in n for k in ("desktop", "x-kde", "config", "x-yaml", "toml", "ini", "x-cmake", "makefile", "x-meson")):
        return "config"
    if n.startswith("text-x-") or any(k in n for k in ("json", "xml", "javascript", "x-python", "x-java", "text-css", "x-go",
                                                       "rust", "x-csrc", "x-c++", "x-chdr", "x-qml", "x-patch", "x-diff",
                                                       "x-sql", "typescript", "x-ipynb", "x-kotlin", "x-dart")):
        return "code"
    if n.startswith("text-") or n in ("x-office-address-book",):
        return "text"
    return "generic"


# --------------------------------------------------------------------------
def breeze_names(sub):
    names = set()
    for d in (BREEZE / sub).glob("*"):
        if d.is_dir():
            names |= {p.name[:-4] for p in d.glob("*.svg")}
    return names


# places drawn as a symbol at small sizes (name -> symbol)
SMALL_PLACES = {"user-desktop": "_monitor"}


def main():
    ap = argparse.ArgumentParser()
    # a name of FOLDERS or any colour as #rrggbb (the accent colour)
    ap.add_argument("--folders", default="Gelb")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    # build next to the target and swap at the end: running apps (Plasma) never
    # see the theme missing, otherwise they fall back to light Breeze for good
    target = Path(args.out).expanduser()
    out = target.with_name(target.name + ".new")
    if out.exists():
        shutil.rmtree(out)

    written = {}  # name -> directory (every name only once)

    def put(dirname, name, svg=None, link=None):
        if name in written:
            raise SystemExit(f"icon {name} defined twice ({written[name]}, {dirname})")
        written[name] = dirname
        d = out / dirname
        d.mkdir(parents=True, exist_ok=True)
        if link:
            os.symlink(f"{link}.svg", d / f"{name}.svg")
        else:
            (d / f"{name}.svg").write_text(svg)

    # symbolic icons: actions/16 and status/16, each also as name-symbolic
    status_prefixes = ("audio-volume", "audio-on", "audio-off", "network-", "battery", "bluetooth", "notification",
                       "airplane", "brightness", "display-brightness", "update-", "system-software-update",
                       "security-high-symbolic", "redshift", "night-light", "media-record",
                       "process-working")
    for name in sorted(SYM):
        if name.startswith("_"):
            continue
        d = "status/16" if name.startswith(status_prefixes) else "actions/16"
        put(d, name, symbolic_svg(SYM[name]))
        if not name.endswith("-symbolic"):
            els = SYM[name]
            # the -symbolic name is one colour: no accent parts (status icons
            # keep theirs, the panel shows states with them)
            if d == "actions/16" and any(r != "fg" for _, _, r, _ in els):
                put(d, f"{name}-symbolic", symbolic_svg([(k, p, "fg", x) for k, p, _, x in els]))
            else:
                put(d, f"{name}-symbolic", link=name)
    for n, g in TWINS.items():
        if f"{n}-symbolic" not in written:
            put("actions/16", f"{n}-symbolic", symbolic_svg(SYM[g]))

    # places: folders (all Breeze folder names, so nothing falls back to Breeze)
    if args.folders in FOLDERS:
        base = FOLDERS[args.folders]
    elif re.fullmatch(r"#[0-9a-fA-F]{6}", args.folders):
        base = args.folders.lower()
    else:
        raise SystemExit(f"--folders: {args.folders} is neither {', '.join(FOLDERS)} nor #rrggbb")
    put("places/48", "folder", folder(base))
    put("places/48", "folder-open", folder(base, opened=True))
    for color, c in FOLDER_VARIANTS.items():
        put("places/48", f"folder-{color}", folder(c))
    names = {n for n in breeze_names("places") if n.startswith("folder")} | {f"folder{k}" for k in FOLDER_GLYPHS}
    for n in sorted(names):
        if n in written:
            continue
        if n.endswith("-symbolic"):
            put("actions/16", n, symbolic_svg(SYM["_folder"]))
            continue
        suffix = n[len("folder"):]
        g = FOLDER_GLYPHS.get(suffix)
        if g is None:
            put("places/48", n, link="folder")
        else:
            put("places/48", n, folder(base, g))
    for n, g in PLACES_EXTRA.items():
        if n in written or n == "inode-directory":
            continue
        put("places/48", n, folder(base, g) if g else None, link=None if g else "folder")
    put("places/48", "user-trash", trash(False))
    put("places/48", "user-trash-full", trash(True))

    # devices
    for n, kind in DEVICES.items():
        put("devices/48", n, drive(kind))
    for n, kind in SCREENS.items():
        put("devices/48", n, screen_device(kind))
    for n, (g, c) in DEVICE_TILES.items():
        put("devices/48", n, tile(g, c))

    # mimetypes: every Breeze mimetype name gets a ReBreeze drawing
    put("mimetypes/48", "inode-directory", link="../../places/48/folder")
    made = {}
    for n in sorted(breeze_names("mimetypes") | {"text-plain", "text-x-generic", "application-octet-stream", "unknown",
                                                  "x-office-document", "x-office-spreadsheet", "x-office-presentation"}):
        if n in written:
            continue
        cat = mime_category(n)
        if cat == "folder":
            put("mimetypes/48", n, link="../../places/48/folder")
            continue
        if cat not in made:
            gname, color, band = MIME_STYLE[cat]
            made[cat] = f"x-rebreeze-{cat}"
            put("mimetypes/48", made[cat], page(gname, color, band))
        put("mimetypes/48", n, link=made[cat])

    # settings pages and apps
    for n, (g, c) in PREFS.items():
        put("preferences/48", n, tile(g, c))
    for names_, (g, c) in APPS.items():
        first = None
        for n in names_.split():
            if first is None:
                put("apps/48", n, tile(g, c))
                first = n
            else:
                put("apps/48", n, link=first)
    # ReBreeze file manager: the folder itself with a window bar
    D = folder(base)
    put("apps/48", "system-file-manager", D)

    # every coloured tile also as a single-colour symbol (name-symbolic),
    # drawn from the same glyph: navigation and lists can show all icons
    # in one style next to the line symbols
    tiles = dict(PREFS)
    tiles.update(DEVICE_TILES)
    for names_, gc in APPS.items():
        for n in names_.split():
            tiles[n] = gc
    for n, (g, c) in sorted(tiles.items()):
        twin = f"{n}-symbolic"
        if twin in written or g not in SYM:
            continue
        put("actions/16", twin, symbolic_svg(SYM[g]))

    # drives, screens and the like are coloured drawings: their symbols
    for n, kind in list(DEVICES.items()) + list(SCREENS.items()):
        put_twin = f"{n}-symbolic"
        if put_twin not in written:
            put("actions/16", put_twin, symbolic_svg(SYM[DEVICE_SYMBOLS.get(kind, "_hdd")]))

    for n, (g, c) in EMBLEMS.items():
        put("emblems/16", n, emblem(g, c))
    for n, kind in STATUS.items():
        put("status/48", n, status_badge(kind))

    # small places (up to 32 px) as symbols, like Breeze: the panel widget
    # "Show desktop" uses user-desktop and must not show a folder
    for n, g in SMALL_PLACES.items():
        small = out / "places/16"
        small.mkdir(parents=True, exist_ok=True)
        (small / f"{n}.svg").write_text(symbolic_svg(SYM[g]))

    # Qt shortens a name it does not find in this theme ("input-mouse-click-left"
    # becomes our "input-mouse") before it asks Breeze: so every Breeze name that
    # we would hijack that way is taken over from Breeze unchanged
    def hijacked(n):
        parts = n.split("-")
        return any("-".join(parts[:i]) in written for i in range(len(parts) - 1, 0, -1))

    found = {}  # name -> (rank, file)
    kinds = ["actions", "status", "devices", "places", "preferences", "applets", "apps", "emblems"]
    for k, kind in enumerate(kinds):
        for d in (BREEZE / kind).glob("*"):
            if not (d.is_dir() and d.name.isdigit()):
                continue
            size = int(d.name)
            rank = (k, size < 16, size)
            for f_ in d.glob("*.svg"):
                n = f_.name[:-4]
                if n not in written and (n not in found or rank < found[n][0]):
                    found[n] = (rank, f_)
    taken = [n for n in sorted(found) if hijacked(n)]
    for n in taken:
        put("fallback/22", n, found[n][1].read_text())

    # index.theme
    dirs = sorted({d for d in written.values()} | ({"places/16"} if SMALL_PLACES else set()))
    ctx = {"actions": "Actions", "status": "Status", "places": "Places", "devices": "Devices",
           "mimetypes": "MimeTypes", "apps": "Applications", "preferences": "Applications", "emblems": "Emblems", "fallback": "Actions"}
    head = (
        "[Icon Theme]\nName=ReBreeze Fluent\nName[de]=ReBreeze Fluent\n"
        f"Comment=Own icons for system and KDE apps, folders in {args.folders}; everything else from Breeze Dark\n"
        f"Comment[de]=Eigene Symbole für System und KDE-Apps, Ordner in {args.folders}; alles andere aus Breeze Dunkel\n"
        "Inherits=breeze-dark,breeze,hicolor\nExample=folder\nFollowsColorScheme=true\nDisplayDepth=32\n"
        "DesktopDefault=48\nDesktopSizes=16,22,32,48,64,128,256\nToolbarDefault=22\nToolbarSizes=16,22,32,48\n"
        "MainToolbarDefault=22\nMainToolbarSizes=16,22,32,48\nSmallDefault=16\nSmallSizes=16,22,32,48\n"
        "PanelDefault=48\nPanelSizes=16,22,32,48,64,128,256\nDialogDefault=32\nDialogSizes=16,22,32,48,64,128,256\n"
        f"KDE-Extensions=.svg\nDirectories={','.join(dirs)}\n")
    secs = []
    for d in dirs:
        kind, size = d.split("/")
        mx = 64 if kind == "emblems" else 32 if d == "places/16" else 512
        secs.append(f"[{d}]\nSize={size}\nContext={ctx[kind]}\nType=Scalable\nMinSize=8\nMaxSize={mx}\n")
    (out / "index.theme").write_text(head + "\n" + "\n".join(secs))
    files = sum(1 for _ in out.rglob("*.svg"))
    swap_in(out, target)
    print(f"{files} icons ({len(written)} names), folders in {base}, written to {target}")


def swap_in(new, target):
    """Put the directory new in place of target in one step."""
    if target.exists():
        # renameat2(RENAME_EXCHANGE): both names stay valid all the time
        libc = ctypes.CDLL(None, use_errno=True)
        fn = getattr(libc, "renameat2", None)
        at_fdcwd = -100
        if fn and fn(at_fdcwd, bytes(new), at_fdcwd, bytes(target), 2) == 0:
            shutil.rmtree(new)
            return
        old = target.with_name(target.name + ".old")
        if old.exists():
            shutil.rmtree(old)
        target.rename(old)
        new.rename(target)
        shutil.rmtree(old)
    else:
        new.rename(target)


if __name__ == "__main__":
    main()
