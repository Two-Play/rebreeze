#!/usr/bin/env python3
"""Generates the icon theme 'ReBreeze': Breeze Dark with fixed-color folders.

Breeze tints folder icons with the selection color of the color scheme. ReBreeze
uses a muted, dark accent area as its selection, so folders would be
dark and invisible on the selection. Therefore the folders get a
fixed, strong variant of the accent color. The theme inherits all other icons
from Breeze Dark.

Run (done by install.sh):
    python3 tools/gen-icons.py --accent Eisblau --out ~/.local/share/icons/ReBreeze
"""
import argparse
import re
import shutil
from pathlib import Path

BREEZE = Path("/usr/share/icons/breeze-dark")

# Folder color per accent: stronger and lighter than the selection area
FOLDER = {
    "Platin":    "#b4bccb",
    "Petrol":    "#26b2a0",
    "Bernstein": "#eca032",
    "Eisblau":   "#3a9be6",
}

# Only these directories contain colored icons (16–24 px are monochrome symbols)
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
    ap.add_argument("--light", action="store_true", help="for a light colour scheme: inherit Breeze instead of Breeze Dark")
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
    inherits = "breeze,breeze-dark,hicolor" if args.light else "breeze-dark,breeze,hicolor"
    base = "Breeze" if args.light else "Breeze Dark"
    head = (f"[Icon Theme]\nName=ReBreeze\nComment={base} with folders in {args.accent}\n"
            f"Inherits={inherits}\nDirectories={','.join(used)}\n\n")
    (out / "index.theme").write_text(head + "\n".join(section(index, d) for d in used))
    print(f"{count} folder icons in {color} written to {out}")


if __name__ == "__main__":
    main()
