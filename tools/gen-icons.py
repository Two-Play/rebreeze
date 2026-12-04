#!/usr/bin/env python3
"""Erzeugt das Icon-Theme „Anthrazit“: Breeze Dark mit fest eingefärbten Ordnern.

Breeze färbt Ordner-Icons mit der Auswahlfarbe des Farbschemas ein. Anthrazit
nutzt als Auswahl eine gedämpfte, dunkle Akzentfläche – Ordner wären damit
dunkel und auf der Auswahl unsichtbar. Deshalb bekommen die Ordner hier eine
feste, kräftige Variante der Akzentfarbe. Alle anderen Icons erbt das Theme
von Breeze Dark.

Ausführen (macht install.sh):
    python3 tools/gen-icons.py --accent Eisblau --out ~/.local/share/icons/Anthrazit
"""
import argparse
import re
import shutil
from pathlib import Path

BREEZE = Path("/usr/share/icons/breeze-dark")

# Ordnerfarbe je Akzent: kräftiger und heller als die Auswahlfläche
FOLDER = {
    "Platin":    "#b4bccb",
    "Petrol":    "#26b2a0",
    "Bernstein": "#eca032",
    "Eisblau":   "#5494fa",
}

# Nur diese Ordner enthalten farbige Icons (16–24 px sind einfarbige Symbole)
DIRS = ["places/32", "places/48", "places/64", "places/96", "mimetypes/32", "mimetypes/64"]

TAG = re.compile(r"<[^<>]*class=\"ColorScheme-Accent\"[^<>]*>")


def recolor(svg, color):
    def fix(m):
        tag = m.group(0).replace("currentColor", color)
        return tag.replace(' class="ColorScheme-Accent"', "")
    return TAG.sub(fix, svg)


def section(index_text, name):
    m = re.search(r"^\[" + re.escape(name) + r"\]\n(.*?)(?:\n\n|\Z)", index_text, re.S | re.M)
    return f"[{name}]\n{m.group(1).strip()}\n" if m else f"[{name}]\nSize={name.split('/')[1]}\nType=Scalable\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--accent", default="Platin", choices=FOLDER)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    out = Path(args.out).expanduser()
    color = FOLDER[args.accent]

    if out.exists():
        shutil.rmtree(out)
    count = 0
    for d in DIRS:
        src = BREEZE / d
        if not src.is_dir():
            continue
        for f in src.glob("*.svg"):
            if d.startswith("mimetypes") and not f.name.startswith("inode-directory"):
                continue
            text = f.resolve().read_text(errors="replace")
            if "ColorScheme-Accent" not in text:
                continue
            target = out / d / f.name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(recolor(text, color))
            count += 1

    index = (BREEZE / "index.theme").read_text()
    used = [d for d in DIRS if (out / d).is_dir()]
    head = (f"[Icon Theme]\nName=Anthrazit\nComment=Breeze Dark mit Ordnern in {args.accent}\n"
            f"Inherits=breeze-dark,breeze,hicolor\nDirectories={','.join(used)}\n\n")
    (out / "index.theme").write_text(head + "\n".join(section(index, d) for d in used))
    print(f"{count} Ordner-Icons in {color} nach {out}")


if __name__ == "__main__":
    main()
