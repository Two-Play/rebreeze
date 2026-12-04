#!/usr/bin/env python3
"""Erzeugt die Rahmen-SVGs des Plasma-Themes „Anthrazit“.

Plasma setzt Panels, Popups und Tooltips aus neun Teilen zusammen
(topleft, top, …, center). Dieses Skript zeichnet diese Teile mit
einstellbarem Radius, Deckkraft und Haarlinien-Rahmen, dazu passende
mask-* (Blur-Bereich) und shadow-* Elemente.

Alles, was nicht hier erzeugt wird, fällt auf breeze-dark zurück.
Ausführen: python3 tools/gen-plasma-svgs.py
"""
import gzip
from pathlib import Path

THEME = Path(__file__).resolve().parent.parent / "desktoptheme" / "anthrazit"

# Datei: (Radius, Innenabstand)
FRAMES = {
    "widgets/panel-background": (14, 4),
    "dialogs/background": (12, 6),
    "widgets/tooltip": (8, 6),
}

# Je Variante: (Abdunklung, Deckkraft der Fensterfarbe)
#   Basis (Compositing ohne Blur), translucent (mit Blur), opaque/solid (deckend)
# Acryl-Prinzip wie bei Windows: unter der Fensterfarbe liegt eine halbdunkle
# schwarze Schicht. Helle Fenster dahinter scheinen so nur gedämpft durch –
# über Weiß ergibt das etwa #343436 statt Hellgrau, über Dunkel bleibt es dunkel.
# (KWin 6.8 hat keinen eigenen Kontrast-Effekt mehr, der das übernehmen könnte.)
VARIANTS = {"": (0.5, 0.88), "translucent/": (0.45, 0.80),
            "opaque/": (0, 1.0), "solid/": (0, 1.0)}

BORDER_OPACITY = 0.10   # weiße Haarlinie (ColorScheme-Text)
SHADOW = 12             # Schattengröße in px
SHADOW_OPACITY = 0.32
EDGE = 10               # Länge der gekachelten Kantenstücke

STYLE = """<style type="text/css" id="current-color-scheme">
  .ColorScheme-Text { color:#fcfcfc; }
  .ColorScheme-Background { color:#1e1f22; }
</style>"""


def pin(w, h):
    """Unsichtbares Rechteck, damit die Elementgrenzen exakt stimmen."""
    return f'<rect width="{w}" height="{h}" fill="#000" fill-opacity="0"/>'


def layers(bg):
    """bg darf ein Attribut-String oder eine Liste (Schichten, unten zuerst) sein."""
    return bg if isinstance(bg, list) else [bg]


def corner(r, bg, border):
    """Ecke oben links; die anderen Ecken entstehen durch Rotation."""
    disk = f"M 0,{r} A {r},{r} 0 0 1 {r},0 L {r},{r} Z"
    ring = (f"M 0,{r} A {r},{r} 0 0 1 {r},0 L {r},1 "
            f"A {r-1},{r-1} 0 0 0 1,{r} Z")
    out = pin(r, r) + "".join(f'<path d="{disk}" {b}/>' for b in layers(bg))
    if border:
        out += f'<path d="{ring}" {border}/>'
    return out


def frame(prefix, x0, y0, r, bg, border):
    """Neun Teile eines Rahmens ab Position (x0, y0)."""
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
    """Schatten: alle Teile sind s+r stark; der innere Teil (r) liegt unter
    dem Panel und bleibt transparent, nur die äußeren s px sind Verlauf."""
    s, o, e = SHADOW, SHADOW_OPACITY, EDGE
    c = s + r
    k = r / c
    # unter dem Panel transparent (sonst scheint es durch), ab Panelkante Verlauf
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
        bg.insert(0, f'fill="#000" fill-opacity="{dim}"')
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


def main():
    for variant, values in VARIANTS.items():
        for name, (radius, pad) in FRAMES.items():
            path = THEME / f"{variant}{name}.svgz"
            path.parent.mkdir(parents=True, exist_ok=True)
            svg = build(radius, pad, values).encode()
            path.write_bytes(gzip.compress(svg, mtime=0))
            print(path.relative_to(THEME.parent.parent))


if __name__ == "__main__":
    main()
