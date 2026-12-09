#!/usr/bin/env python3
"""Generates the frame SVGs of the Plasma theme 'ReBreeze'.

Plasma assembles panels, popups and tooltips from nine parts
(topleft, top, …, center). This script draws these parts with
an adjustable radius, opacity and hairline border, plus matching
mask-* (blur area) and shadow-* elements.

Also widgets/plasmoidheading: the header and footer of popups (tray, clock …)
like the flyouts of Windows 11: the header blends into the popup and only a
hairline separates it, the footer is a darker strip along the bottom edge.

Anything not generated here falls back to breeze-dark.
Run: python3 tools/gen-plasma-svgs.py
"""
import gzip
from pathlib import Path

THEME = Path(__file__).resolve().parent.parent / "desktoptheme" / "rebreeze"

# File: (radius, inner padding)
FRAMES = {
    "widgets/panel-background": (14, 4),
    "dialogs/background": (12, 8),
    "widgets/tooltip": (8, 6),
}

# Per variant: (darkening, opacity of the window color)
#   Base (compositing without blur), translucent (with blur), opaque/solid (opaque)
# Acrylic principle as on Windows: under the window color lies a semi-dark
# black layer. Bright windows behind it only shine through muted –
# over white this gives roughly #343436 instead of light gray; over dark it stays dark.
# (KWin 6.8 no longer has its own contrast effect that could take this over.)
VARIANTS = {"": (0.5, 0.88), "translucent/": (0.45, 0.80),
            "opaque/": (0, 1.0), "solid/": (0, 1.0)}

BORDER_OPACITY = 0.10   # white hairline (ColorScheme-Text)
SHADOW = 12             # shadow size in px
SHADOW_OPACITY = 0.32
EDGE = 10               # length of the tiled edge pieces

STYLE = """<style type="text/css" id="current-color-scheme">
  .ColorScheme-Text { color:#fcfcfc; }
  .ColorScheme-Background { color:#141416; }
</style>"""


def pin(w, h):
    """Invisible rectangle so the element boundaries match exactly."""
    return f'<rect width="{w}" height="{h}" fill="#000" fill-opacity="0"/>'


def layers(bg):
    """bg may be an attribute string or a list (layers, bottom first)."""
    return bg if isinstance(bg, list) else [bg]


def corner(r, bg, border):
    """Top-left corner; the other corners are created by rotation."""
    disk = f"M 0,{r} A {r},{r} 0 0 1 {r},0 L {r},{r} Z"
    ring = (f"M 0,{r} A {r},{r} 0 0 1 {r},0 L {r},1 "
            f"A {r-1},{r-1} 0 0 0 1,{r} Z")
    out = pin(r, r) + "".join(f'<path d="{disk}" {b}/>' for b in layers(bg))
    if border:
        out += f'<path d="{ring}" {border}/>'
    return out


def frame(prefix, x0, y0, r, bg, border):
    """Nine parts of a frame starting at position (x0, y0)."""
    e = EDGE
    parts = []
    rot = {"topleft": 0, "topright": 90, "bottomright": 180, "bottomleft": 270}
    pos = {"topleft": (0, 0), "topright": (r + e, 0),
           "bottomright": (r + e, r + e), "bottomleft": (0, r + e)}
    for name, deg in rot.items():
        x, y = pos[name]
        parts.append(
            f'<g id="{prefix}{name}" transform="translate({x0+x},{y0+y}) '
            f'rotate({deg},{r/2},{r/2})">{corner(r, bg, border)}</g>')

    def edge(name, x, y, w, h, line):
        body = pin(w, h) + "".join(f'<rect width="{w}" height="{h}" {b}/>' for b in layers(bg))
        if border and line:
            lx, ly, lw, lh = line
            body += f'<rect x="{lx}" y="{ly}" width="{lw}" height="{lh}" {border}/>'
        parts.append(f'<g id="{prefix}{name}" transform="translate({x0+x},{y0+y})">{body}</g>')

    edge("top", r, 0, e, r, (0, 0, e, 1))
    edge("bottom", r, r + e, e, r, (0, r - 1, e, 1))
    edge("left", 0, r, r, e, (0, 0, 1, e))
    edge("right", r + e, r, r, e, (r - 1, 0, 1, e))
    edge("center", r, r, e, e, None)
    return "\n".join(parts)


def shadow(x0, y0, r):
    """Shadow: all parts are s+r wide; the inner part (r) lies under
    the panel and stays transparent; only the outer s px are a gradient."""
    s, o, e = SHADOW, SHADOW_OPACITY, EDGE
    c = s + r
    k = r / c
    # transparent under the panel (otherwise it shows through), gradient from the panel edge
    stops = (f'<stop offset="{max(k - 0.001, 0):.4f}" stop-color="#000" stop-opacity="0"/>'
             f'<stop offset="{k:.4f}" stop-color="#000" stop-opacity="{o}"/>'
             f'<stop offset="{k + 0.4*(1-k):.4f}" stop-color="#000" stop-opacity="{o*0.35:.3f}"/>'
             f'<stop offset="1" stop-color="#000" stop-opacity="0"/>')
    defs = "".join([
        f'<linearGradient id="sg-top" x1="0" y1="1" x2="0" y2="0">{stops}</linearGradient>',
        f'<linearGradient id="sg-bottom" x1="0" y1="0" x2="0" y2="1">{stops}</linearGradient>',
        f'<linearGradient id="sg-left" x1="1" y1="0" x2="0" y2="0">{stops}</linearGradient>',
        f'<linearGradient id="sg-right" x1="0" y1="0" x2="1" y2="0">{stops}</linearGradient>',
        f'<radialGradient id="sg-c" cx="{c}" cy="{c}" r="{c}" gradientUnits="userSpaceOnUse">{stops}</radialGradient>',
    ])
    parts = []
    for name, deg, x, y in [("topleft", 0, 0, 0), ("topright", 90, c + e, 0),
                            ("bottomright", 180, c + e, c + e),
                            ("bottomleft", 270, 0, c + e)]:
        parts.append(f'<g id="shadow-{name}" transform="translate({x0+x},{y0+y}) '
                     f'rotate({deg},{c/2},{c/2})">{pin(c, c)}'
                     f'<rect width="{c}" height="{c}" fill="url(#sg-c)"/></g>')
    for name, x, y, w, h in [("top", c, 0, e, c), ("bottom", c, c + e, e, c),
                             ("left", 0, c, c, e), ("right", c + e, c, c, e)]:
        parts.append(f'<g id="shadow-{name}" transform="translate({x0+x},{y0+y})">'
                     f'{pin(w, h)}<rect width="{w}" height="{h}" fill="url(#sg-{name})"/></g>')
    parts.append(f'<g id="shadow-center" transform="translate({x0+c},{y0+c})">{pin(e, e)}</g>')
    return defs, "\n".join(parts)


def hints(x0, y0, pad):
    tiny = "1e-08"
    items = [
        ("hint-top-margin", 4, pad), ("hint-bottom-margin", 4, pad),
        ("hint-left-margin", pad, 4), ("hint-right-margin", pad, 4),
        ("hint-top-inset", 4, tiny), ("hint-bottom-inset", 4, tiny),
        ("hint-left-inset", tiny, 4), ("hint-right-inset", tiny, 4),
        ("hint-tile-center", 5, 5),
        ("shadow-hint-top-margin", 2, SHADOW), ("shadow-hint-bottom-margin", 2, SHADOW),
        ("shadow-hint-left-margin", SHADOW, 2), ("shadow-hint-right-margin", SHADOW, 2),
        ("shadow-hint-top-inset", 2, SHADOW), ("shadow-hint-bottom-inset", 2, SHADOW),
        ("shadow-hint-left-inset", SHADOW, 2), ("shadow-hint-right-inset", SHADOW, 2),
    ]
    out = []
    for i, (name, w, h) in enumerate(items):
        out.append(f'<rect id="{name}" x="{x0 + i*30}" y="{y0}" width="{w}" '
                   f'height="{h}" fill="#f00" fill-opacity="0"/>')
    return "\n".join(out)


def build(radius, pad, variant):
    dim, opacity = variant
    bg = [f'class="ColorScheme-Background" fill="currentColor" fill-opacity="{opacity}"']
    if dim and opacity < 1:
        # the backing is the window colour itself: dark under a dark scheme,
        # light under a light one, so bright or dark windows behind only
        # shine through muted in both modes
        bg.insert(0, f'class="ColorScheme-Background" fill="currentColor" fill-opacity="{dim}"')
    border = (f'class="ColorScheme-Text" fill="currentColor" '
              f'fill-opacity="{BORDER_OPACITY}"')
    mask = 'fill="#000"'
    sdefs, sbody = shadow(0, 200, radius)
    body = "\n".join([
        frame("", 0, 0, radius, bg, border),
        frame("mask-", 100, 0, radius, mask, None),
        sbody,
        hints(0, 320, pad),
    ])
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<svg xmlns="http://www.w3.org/2000/svg" width="560" height="360" '
            f'viewBox="0 0 560 360">\n<defs>{STYLE}\n{sdefs}</defs>\n{body}\n</svg>\n')


HEADING_RADIUS = 12      # = radius of dialogs/background: the footer fills its corners
HEADING_PAD = 6
FOOTER_DIM = 0.12        # darkening of the footer strip (mild enough for light schemes)


def heading(r):
    """widgets/plasmoidheading: nine parts each for header-* and footer-*."""
    e = EDGE
    line = 'class="ColorScheme-Text" fill="currentColor" fill-opacity="0.08"'
    dark = f'fill="#000" fill-opacity="{FOOTER_DIM}"'
    disk = f"M 0,{r} A {r},{r} 0 0 1 {r},0 L {r},{r} Z"
    parts = []

    def part(name, x, y, w, h, inner=""):
        parts.append(f'<g id="{name}" transform="translate({x},{y})">{pin(w, h)}{inner}</g>')

    # header: transparent, hairline along the bottom
    x0, y0 = 0, 0
    for name, x, y, w, h, bottom in [
            ("topleft", 0, 0, r, r, False), ("top", r, 0, e, r, False), ("topright", r + e, 0, r, r, False),
            ("left", 0, r, r, e, False), ("center", r, r, e, e, False), ("right", r + e, r, r, e, False),
            ("bottomleft", 0, r + e, r, r, True), ("bottom", r, r + e, e, r, True),
            ("bottomright", r + e, r + e, r, r, True)]:
        inner = f'<rect y="{h - 1}" width="{w}" height="1" {line}/>' if bottom else ""
        part(f"header-{name}", x0 + x, y0 + y, w, h, inner)

    # footer: dark strip with a hairline on top, rounded bottom corners
    x0, y0 = 60, 0
    for name, x, y, w, h in [
            ("top", r, 0, e, r), ("left", 0, r, r, e), ("center", r, r, e, e),
            ("right", r + e, r, r, e), ("bottom", r, r + e, e, r)]:
        inner = f'<rect width="{w}" height="{h}" {dark}/>'
        if name == "top":
            inner += f'<rect width="{w}" height="1" {line}/>'
        part(f"footer-{name}", x0 + x, y0 + y, w, h, inner)
    for name, x in [("topleft", 0), ("topright", r + e)]:
        part(f"footer-{name}", x0 + x, y0, r, r,
             f'<rect width="{r}" height="{r}" {dark}/><rect width="{r}" height="1" {line}/>')
    for name, x, deg in [("bottomleft", 0, 270), ("bottomright", r + e, 180)]:
        parts.append(f'<g id="footer-{name}" transform="translate({x0 + x},{y0 + r + e}) '
                     f'rotate({deg},{r/2},{r/2})">{pin(r, r)}<path d="{disk}" {dark}/></g>')

    hint = [("hint-top-margin", 4, HEADING_PAD), ("hint-bottom-margin", 4, HEADING_PAD),
            ("hint-left-margin", HEADING_PAD, 4), ("hint-right-margin", HEADING_PAD, 4)]
    for i, (name, w, h) in enumerate(hint):
        parts.append(f'<rect id="{name}" x="{i * 30}" y="80" width="{w}" height="{h}" fill="#f00" fill-opacity="0"/>')
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<svg xmlns="http://www.w3.org/2000/svg" width="140" height="100" viewBox="0 0 140 100">\n'
            f'<defs>{STYLE}</defs>\n' + "\n".join(parts) + "\n</svg>\n")


def write(theme, radius_of):
    """The frames of one theme; radius_of(radius) gives its corners."""
    path = theme / "widgets/plasmoidheading.svgz"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(gzip.compress(heading(radius_of(HEADING_RADIUS)).encode(), mtime=0))
    print(path.relative_to(theme.parent.parent))
    for variant, values in VARIANTS.items():
        for name, (radius, pad) in FRAMES.items():
            path = theme / f"{variant}{name}.svgz"
            path.parent.mkdir(parents=True, exist_ok=True)
            svg = build(radius_of(radius), pad, values).encode()
            path.write_bytes(gzip.compress(svg, mtime=0))
            print(path.relative_to(theme.parent.parent))


def main():
    write(THEME, lambda r: r)
    # the same with square corners, for "Rounded corners" switched off; a
    # corner piece needs a size, one pixel looks square
    square = THEME.parent / "rebreeze-square"
    for f in THEME.rglob("*"):
        if f.is_file():
            to = square / f.relative_to(THEME)
            to.parent.mkdir(parents=True, exist_ok=True)
            to.write_bytes(f.read_bytes())
    meta = square / "metadata.json"
    meta.write_text(meta.read_text().replace('"Id": "rebreeze"', '"Id": "rebreeze-square"')
                    .replace('"Name": "ReBreeze"', '"Name": "ReBreeze (square)"')
                    .replace("rounded, semi-transparent", "square, semi-transparent"))
    write(square, lambda r: 1)


if __name__ == "__main__":
    main()
