#!/usr/bin/env python3
"""Erzeugt die Anthrazit-Farbschemata (eins pro Akzentfarbe) nach colors/.

Alle Werte sind hier zentral definiert. Nach einer Änderung einfach
`python3 tools/gen-colors.py` ausführen und neu installieren.
"""
from pathlib import Path

# --- Grundflächen (neutrales Anthrazit, kein Blaustich) -------------------
WINDOW = "30,31,34"          # #1E1F22
WINDOW_ALT = "38,39,43"      # #26272B
VIEW = "22,22,24"            # #161618  Listen, Eingabefelder
VIEW_ALT = "27,27,30"        # #1B1B1E  alternierende Zeilen
HEADER = "24,25,27"          # #18191B  Titelleiste/Werkzeugleiste
HEADER_INACTIVE = "30,31,34"
BUTTON = "42,43,47"          # #2A2B2F
BUTTON_ALT = "58,59,64"      # #3A3B40  gedrückte/gecheckte Buttons
TOOLTIP = "38,39,43"
COMPLEMENTARY = "20,20,22"   # #141416  Panel/Sperrbildschirm

# --- Text -----------------------------------------------------------------
FG = "237,237,239"           # #EDEDEF  14,1:1 auf Fenster
FG_INACTIVE = "166,167,173"  # #A6A7AD   6,9:1 auf Fenster
LINK = "143,180,255"         # #8FB4FF
VISITED = "195,166,255"      # #C3A6FF
NEGATIVE = "255,107,107"     # #FF6B6B
NEUTRAL = "240,180,90"       # #F0B45A
POSITIVE = "95,211,141"      # #5FD38D

# Auswahl: getönte, gedämpfte Akzentfläche mit heller Schrift (wie Windows 11)
# statt voller Akzentfarbe. So bleiben Ordner-Icons (in Akzentfarbe) auf der
# Auswahl sichtbar und die Auswahl blendet nicht.
SELECTION_MIX = 0.40   # Anteil Akzent, Rest Listen-Hintergrund
ON_SELECTION = FG
ON_SELECTION_INACTIVE = "205,206,210"


def mix(a, b, t):
    a = [int(x) for x in a.split(",")]
    b = [int(x) for x in b.split(",")]
    return ",".join(str(round(x * t + y * (1 - t))) for x, y in zip(a, b))

ACCENTS = {
    # Name: (Akzent, gedämpfter Akzent für BackgroundAlternate)
    "Platin":    ("228,228,231", "92,92,98"),
    "Petrol":    ("94,196,182",  "36,84,78"),
    "Bernstein": ("240,180,90",  "102,74,34"),
    "Eisblau":   ("143,180,255", "48,66,104"),
}


def group(name, bg, bg_alt, accent, fg=FG, fg_inactive=FG_INACTIVE,
          link=LINK, visited=VISITED, neg=NEGATIVE, neu=NEUTRAL, pos=POSITIVE,
          active=None):
    return f"""[{name}]
BackgroundAlternate={bg_alt}
BackgroundNormal={bg}
DecorationFocus={accent}
DecorationHover={accent}
ForegroundActive={active or accent}
ForegroundInactive={fg_inactive}
ForegroundLink={link}
ForegroundNegative={neg}
ForegroundNeutral={neu}
ForegroundNormal={fg}
ForegroundPositive={pos}
ForegroundVisited={visited}
"""


def scheme(accent_name, accent, accent_dim):
    scheme_id = f"Anthrazit{accent_name}"
    parts = [
        "# Anthrazit – modernes, neutrales Dark Theme auf Breeze/Klassy-Basis",
        "# Generiert von tools/gen-colors.py – nicht von Hand bearbeiten.",
        "",
        """[ColorEffects:Disabled]
Color=56,56,56
ColorAmount=0
ColorEffect=0
ContrastAmount=0.55
ContrastEffect=1
IntensityAmount=0.1
IntensityEffect=2

[ColorEffects:Inactive]
ChangeSelectionColor=true
Color=112,111,110
ColorAmount=0.025
ColorEffect=2
ContrastAmount=0.1
ContrastEffect=2
Enable=false
IntensityAmount=0
IntensityEffect=0
""",
        group("Colors:Button", BUTTON, BUTTON_ALT, accent),
        group("Colors:Complementary", COMPLEMENTARY, accent_dim, accent),
        group("Colors:Header", HEADER, WINDOW, accent),
        group("Colors:Header][Inactive", HEADER_INACTIVE, HEADER, accent),
        group("Colors:Selection", mix(accent, VIEW, SELECTION_MIX), accent_dim, accent,
              fg=ON_SELECTION, fg_inactive=ON_SELECTION_INACTIVE,
              active=ON_SELECTION),
        group("Colors:Tooltip", TOOLTIP, WINDOW, accent),
        group("Colors:View", VIEW, VIEW_ALT, accent),
        group("Colors:Window", WINDOW, WINDOW_ALT, accent),
        f"""[General]
ColorScheme={scheme_id}
Name=Anthrazit ({accent_name})
shadeSortColumn=true

[KDE]
contrast=6

[WM]
activeBackground={HEADER}
activeBlend={FG}
activeForeground={FG}
inactiveBackground={HEADER_INACTIVE}
inactiveBlend={FG_INACTIVE}
inactiveForeground={FG_INACTIVE}
""",
    ]
    return scheme_id, "\n".join(parts)


def main():
    out = Path(__file__).resolve().parent.parent / "colors"
    out.mkdir(exist_ok=True)
    for name, (accent, dim) in ACCENTS.items():
        scheme_id, text = scheme(name, accent, dim)
        (out / f"{scheme_id}.colors").write_text(text)
        print(f"colors/{scheme_id}.colors")


if __name__ == "__main__":
    main()
