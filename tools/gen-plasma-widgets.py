#!/usr/bin/env python3
"""Generates panel graphics of the Plasma theme 'ReBreeze':

- widgets/tasks.svgz      task indicators: rounded
                          background, with a centered pill below it
                          (accent = active, gray = running, dimmed = minimized)
- widgets/button.svgz     buttons that fill softly on hover
- widgets/busywidget.svgz busy indicator as circling dots instead of a ring

The pill is centered because it starts indented at the corners and only the
bottom edge is stretched: length = width of the task button − 2 × inset.
Smooth animations are not possible with theme graphics.
Run: python3 tools/gen-plasma-widgets.py
"""
import gzip
import math
from pathlib import Path

THEME = Path(__file__).resolve().parent.parent / "desktoptheme" / "rebreeze" / "widgets"

C = 10          # Keep corners small: 2 × C must be smaller than the smallest button,
                # otherwise the corners overlap and the transparency adds up (a bright 'cross')
EDGE = 8        # size of the stretched edge/middle pieces
INSET = 2       # distance of the hover background to the button edge
RADIUS = 6      # corner radius of the hover background
PILL_H = 3      # height of the pill
PILL_GAP = 3    # distance of the pill to the bottom edge (inside the hover background)

STYLE = """<style type="text/css" id="current-color-scheme">
  .ColorScheme-Text { color:#ededef; }
  .ColorScheme-Highlight { color:#e4e4e7; }
  .ColorScheme-NeutralText { color:#f0b45a; }
  .ColorScheme-NegativeText { color:#ff6b6b; }
</style>"""

# State: (background class, opacity | None, pill class, opacity, inset)
STATES = {
    "normal":    (None, 0, "ColorScheme-Text", 0.45, 8),
    "minimized": (None, 0, "ColorScheme-Text", 0.25, 8),
    "hover":     ("ColorScheme-Text", 0.10, None, 0, 0),
    "focus":     ("ColorScheme-Text", 0.07, "ColorScheme-Highlight", 1.0, 5),
    "attention": ("ColorScheme-NeutralText", 0.16, "ColorScheme-NeutralText", 1.0, 5),
    "progress":  ("ColorScheme-Highlight", 0.22, None, 0, 0),
}


def fill(cls, op):
    return f'class="{cls}" fill="currentColor" fill-opacity="{op}"'


def pin(w, h):
    return f'<rect width="{w}" height="{h}" fill="#000" fill-opacity="0"/>'


def piece_content(name, w, h, bg, pill, pill_inset):
    """Content of one of the nine pieces in local coordinates (w×h).

    The overall image is a rectangle with margin INSET and radius RADIUS, plus a pill
    in the bottom row. Corners: C×C, top/bottom edges: EDGE×C,
    left/right edges: C×EDGE, middle: EDGE×EDGE.
    """
    out = [pin(w, h)]
    r, i = RADIUS, INSET
    if bg:
        # background: the section of the rounded rectangle for each piece
        if name in ("topleft", "topright", "bottomleft", "bottomright"):
            # construct the top-left corner, mirror the others
            path = (f"M {i},{i+r} A {r},{r} 0 0 1 {i+r},{i} L {C},{i} L {C},{C} L {i},{C} Z")
            tf = {"topleft": "", "topright": f"translate({C},0) scale(-1,1)",
                  "bottomleft": f"translate(0,{C}) scale(1,-1)",
                  "bottomright": f"translate({C},{C}) scale(-1,-1)"}[name]
            out.append(f'<path d="{path}" transform="{tf}" {bg}/>')
        elif name == "top":
            out.append(f'<rect y="{i}" width="{w}" height="{h-i}" {bg}/>')
        elif name == "bottom":
            out.append(f'<rect width="{w}" height="{h-i}" {bg}/>')
        elif name == "left":
            out.append(f'<rect x="{i}" width="{w-i}" height="{h}" {bg}/>')
        elif name == "right":
            out.append(f'<rect width="{w-i}" height="{h}" {bg}/>')
        else:
            out.append(f'<rect width="{w}" height="{h}" {bg}/>')
    if pill:
        y = C - PILL_GAP - PILL_H
        pr = PILL_H / 2
        if name == "bottomleft":
            x = pill_inset
            out.append(f'<path d="M {x+pr},{y} L {C},{y} L {C},{y+PILL_H} L {x+pr},{y+PILL_H} '
                       f'A {pr},{pr} 0 0 1 {x+pr},{y} Z" {pill}/>')
        elif name == "bottomright":
            x = C - pill_inset
            out.append(f'<path d="M 0,{y} L {x-pr},{y} A {pr},{pr} 0 0 1 {x-pr},{y+PILL_H} '
                       f'L 0,{y+PILL_H} Z" {pill}/>')
        elif name == "bottom":
            out.append(f'<rect y="{y}" width="{w}" height="{PILL_H}" {pill}/>')
    return "".join(out)


def tasks_svg():
    body = []
    pieces = {
        "topleft": (0, 0, C, C), "top": (C, 0, EDGE, C), "topright": (C + EDGE, 0, C, C),
        "left": (0, C, C, EDGE), "center": (C, C, EDGE, EDGE), "right": (C + EDGE, C, C, EDGE),
        "bottomleft": (0, C + EDGE, C, C), "bottom": (C, C + EDGE, EDGE, C),
        "bottomright": (C + EDGE, C + EDGE, C, C),
    }
    for row, (state, (bgc, bgo, pc, po, inset)) in enumerate(STATES.items()):
        ox = row * (2 * C + EDGE + 10)
        bg = fill(bgc, bgo) if bgc else None
        pill = fill(pc, po) if pc else None
        for name, (x, y, w, h) in pieces.items():
            body.append(f'<g id="{state}-{name}" transform="translate({ox+x},{y})">'
                        f'{piece_content(name, w, h, bg, pill, inset)}</g>')
    # icon padding (like Breeze)
    for k, (w, h) in {"top": (4, 4), "bottom": (4, 4), "left": (4, 4), "right": (4, 4)}.items():
        body.append(f'<rect id="normal-hint-{k}-margin" x="{k and 0}" y="{2*C+EDGE+20}" '
                    f'width="{w}" height="{h}" fill="#000" fill-opacity="0"/>')
    width = len(STATES) * (2 * C + EDGE + 10)
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" '
            f'width="{width}" height="{2*C+EDGE+30}">\n<defs>{STYLE}</defs>\n'
            + "\n".join(body) + "\n</svg>\n")


# --- Shared 9-slice helpers ------------------------------------------------
GRID = [["topleft", "top", "topright"], ["left", "center", "right"],
        ["bottomleft", "bottom", "bottomright"]]


def canon_size(r, c):
    return (EDGE if c == 1 else C, EDGE if r == 1 else C)


def rounded_bg(name, w, h, bg, inset=INSET, radius=RADIUS):
    """Section of a rounded rectangle (margin inset, radius radius)."""
    r, i = radius, inset
    if name in ("topleft", "topright", "bottomleft", "bottomright"):
        path = f"M {i},{i+r} A {r},{r} 0 0 1 {i+r},{i} L {C},{i} L {C},{C} L {i},{C} Z"
        tf = {"topleft": "", "topright": f"translate({C},0) scale(-1,1)",
              "bottomleft": f"translate(0,{C}) scale(1,-1)",
              "bottomright": f"translate({C},{C}) scale(-1,-1)"}[name]
        return f'<path d="{path}" transform="{tf}" {bg}/>'
    if name == "top":
        return f'<rect y="{i}" width="{w}" height="{h-i}" {bg}/>'
    if name == "bottom":
        return f'<rect width="{w}" height="{h-i}" {bg}/>'
    if name == "left":
        return f'<rect x="{i}" width="{w-i}" height="{h}" {bg}/>'
    if name == "right":
        return f'<rect width="{w-i}" height="{h}" {bg}/>'
    return f'<rect width="{w}" height="{h}" {bg}/>'


def oriented_frame(prefix, ox, oy, draw, edge):
    """Nine pieces with a prefix; draw(name, w, h) draws the base shape with
    indicator at the bottom; edge rotates it: bottom, top, left or right."""
    out = []
    for vr in range(3):
        for vc in range(3):
            if edge == "bottom":
                r, c = vr, vc
            elif edge == "top":
                r, c = 2 - vr, vc
            elif edge == "right":
                r, c = vc, vr
            else:  # left
                r, c = 2 - vc, vr
            w, h = canon_size(r, c)
            if edge in ("bottom", "top"):
                vw, vh = w, h
                tf = "" if edge == "bottom" else f"matrix(1,0,0,-1,0,{h})"
            else:
                vw, vh = h, w
                tf = "matrix(0,1,1,0,0,0)" if edge == "right" else f"matrix(0,1,-1,0,{h},0)"
            # position in the grid of the variant
            # the grid is C | EDGE | C in every orientation
            px = ox + (0, C, C + EDGE)[vc]
            py = oy + (0, C, C + EDGE)[vr]
            out.append(f'<g id="{prefix}-{GRID[vr][vc]}" transform="translate({px},{py})">'
                       f'{pin(vw, vh)}<g transform="{tf}">{draw(GRID[r][c], w, h)}</g></g>')
    return out


def tabbar_svg():
    """Active tab / opened tray item: subtle surface + accent pill
    on the edge where Breeze also draws its line."""
    bg = fill("ColorScheme-Text", 0.07)
    pill = 'class="ColorScheme-Highlight" fill="currentColor" style="fill:currentColor;fill-opacity:1"'
    inset = 9
    def draw(name, w, h):
        out = [rounded_bg(name, w, h, bg)]
        y = C - PILL_GAP - PILL_H
        pr = PILL_H / 2
        if name == "bottomleft":
            out.append(f'<path d="M {inset+pr},{y} L {C},{y} L {C},{y+PILL_H} L {inset+pr},{y+PILL_H} '
                       f'A {pr},{pr} 0 0 1 {inset+pr},{y} Z" {pill}/>')
        elif name == "bottomright":
            x = C - inset
            out.append(f'<path d="M 0,{y} L {x-pr},{y} A {pr},{pr} 0 0 1 {x-pr},{y+PILL_H} '
                       f'L 0,{y+PILL_H} Z" {pill}/>')
        elif name == "bottom":
            out.append(f'<rect y="{y}" width="{w}" height="{PILL_H}" {pill}/>')
        return "".join(out)
    body = []
    size = 2 * C + EDGE
    # Breeze: north = line at the bottom, south = top, east = left, west = right
    for k, (prefix, edge) in enumerate([("north-active-tab", "bottom"), ("south-active-tab", "top"),
                                        ("east-active-tab", "left"), ("west-active-tab", "right"),
                                        ("active-tab", "bottom")]):
        ox = k * (size + 10)
        body += oriented_frame(prefix, ox, 0, draw, edge)
        for m in ("left", "right", "top", "bottom"):
            body.append(f'<rect id="{prefix}-hint-{m}-margin" x="{ox}" y="{size+4}" width="4" height="4" '
                        f'fill="#000" fill-opacity="0"/>')
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" '
            f'width="{5*(size+10)}" height="{size+12}">\n<defs>{STYLE}</defs>\n' + "\n".join(body) + "\n</svg>\n")


def viewitem_svg():
    """Hover/selection in lists, tray and popups: rounded like the taskbar,
    with its strengths (hover 0.10, pressed 0.14: PanelHighlight.qml of the
    plasmoids). Plasma draws "selected" for a row or tray icon while it is
    pressed: a soft plate like everywhere else, not a block of the accent."""
    states = {
        "normal": None,
        "hover": [("ColorScheme-Text", 0.10)],
        "selected": [("ColorScheme-Text", 0.14)],
        "selected+hover": [("ColorScheme-Text", 0.14)],
    }
    body = []
    size = 2 * C + EDGE
    for k, (state, layers) in enumerate(states.items()):
        ox = k * (size + 10)
        def draw(name, w, h, layers=layers):
            if not layers:
                return ""
            return "".join(rounded_bg(name, w, h, fill(cls, op), inset=0) for cls, op in layers)
        body += oriented_frame(state, ox, 0, draw, "bottom")
        for m in ("left", "right", "top", "bottom"):
            body.append(f'<rect id="{state}-hint-{m}-margin" x="{ox}" y="{size+4}" width="4" height="4" '
                        f'fill="#000" fill-opacity="0"/>')
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" '
            f'width="{4*(size+10)}" height="{size+12}">\n<defs>{STYLE}</defs>\n' + "\n".join(body) + "\n</svg>\n")


def button_svg():
    """Buttons in Plasma's popups: hovering fills softly (like the menus and
    the taskbar) instead of Breeze's accent outline; the accent outline only
    marks the keyboard focus."""
    soft = lambda op: fill("ColorScheme-Text", op)
    ring = 'class="ColorScheme-Highlight" fill="none" stroke="currentColor" stroke-width="2"'
    # prefix: (layers, margin like Breeze's)
    states = {
        "normal": ([soft(0.07)], 6),
        "hover": ([soft(0.07)], 0.001),
        "pressed": ([soft(0.13)], 6),
        "focus": ([], 2),
        "toolbutton-hover": ([soft(0.10)], 4),
        "toolbutton-pressed": ([soft(0.14)], 4),
        "toolbutton-focus": ([], 2),
    }
    body = []
    size = 2 * C + EDGE
    for k, (state, (layers, margin)) in enumerate(states.items()):
        ox = k * (size + 10)
        def draw(name, w, h, layers=layers, state=state):
            if state.endswith("focus"):
                # the outline: the edges of the rounded rectangle only
                if name in ("topleft", "topright", "bottomleft", "bottomright"):
                    tf = {"topleft": "", "topright": f"translate({C},0) scale(-1,1)",
                          "bottomleft": f"translate(0,{C}) scale(1,-1)",
                          "bottomright": f"translate({C},{C}) scale(-1,-1)"}[name]
                    return (f'<path d="M 1,{C} L 1,{1+RADIUS} A {RADIUS},{RADIUS} 0 0 1 {1+RADIUS},1 L {C},1" '
                            f'transform="{tf}" {ring}/>')
                line = {"top": f'M 0,1 L {w},1', "bottom": f'M 0,{h-1} L {w},{h-1}',
                        "left": f'M 1,0 L 1,{h}', "right": f'M {w-1},0 L {w-1},{h}'}.get(name)
                return f'<path d="{line}" {ring}/>' if line else ""
            return "".join(rounded_bg(name, w, h, layer, inset=0) for layer in layers)
        body += oriented_frame(state, ox, 0, draw, "bottom")
        for m in ("left", "right", "top", "bottom"):
            body.append(f'<rect id="{state}-hint-{m}-margin" x="{ox}" y="{size+4}" width="{margin}" height="{margin}" '
                        f'fill="#000" fill-opacity="0"/>')
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" '
            f'width="{len(states)*(size+10)}" height="{size+12}">\n<defs>{STYLE}</defs>\n' + "\n".join(body) + "\n</svg>\n")


def dots(size, cx, cy, n=6, arc=250):
    """Circling dots: n dots on an arc, smaller and paler toward the back."""
    ring = size * 0.36
    out = []
    for k in range(n):
        t = k / (n - 1)
        ang = math.radians(-90 + arc * (1 - t))   # front-most dot at the top
        x = cx + ring * math.cos(ang)
        y = cy + ring * math.sin(ang)
        rad = size * (0.085 - 0.04 * t)
        op = 1.0 - 0.8 * t
        out.append(f'<circle cx="{x:.3f}" cy="{y:.3f}" r="{rad:.3f}" '
                   f'class="ColorScheme-Highlight" fill="currentColor" fill-opacity="{op:.2f}"/>')
    return "".join(out)


def busy_svg():
    parts = []
    x = 0
    for name, s in [("busywidget", 36), ("22-22-busywidget", 22), ("16-16-busywidget", 16)]:
        parts.append(f'<g id="{name}" transform="translate({x},0)">{pin(s, s)}{dots(s, s/2, s/2)}</g>')
        x += s + 4
    # Stopped: three resting dots
    s = 36
    st = "".join(f'<circle cx="{s/2 + d*8}" cy="{s/2}" r="2.4" class="ColorScheme-Text" '
                 f'fill="currentColor" fill-opacity="0.5"/>' for d in (-1, 0, 1))
    parts.append(f'<g id="stopped" transform="translate({x},0)">{pin(s, s)}{st}</g>')
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" '
            f'width="{x+40}" height="40">\n<defs>{STYLE}</defs>\n' + "\n".join(parts) + "\n</svg>\n")


def main():
    THEME.mkdir(parents=True, exist_ok=True)
    for name, svg in [("tasks", tasks_svg()), ("busywidget", busy_svg()),
                      ("tabbar", tabbar_svg()), ("viewitem", viewitem_svg()),
                      ("button", button_svg())]:
        path = THEME / f"{name}.svgz"
        path.write_bytes(gzip.compress(svg.encode(), mtime=0))
        print(path.relative_to(THEME.parent.parent.parent))


if __name__ == "__main__":
    main()
