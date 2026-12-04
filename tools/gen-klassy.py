#!/usr/bin/env python3
"""Erzeugt klassy/Anthrazit.klpw und klassy/anthrazit.klassyrc.

Basis ist Klassys Windows-11-Preset „Defenestrated 11“ aus genau der
Klassy-Version, die installiert ist, denn Schlüsselnamen ändern sich zwischen
Versionen (z. B. ActiveTitleBarOpacity → TitleBarOpacityActive).

    git clone https://github.com/paulmcauley/klassy /tmp/klassy
    git -C /tmp/klassy checkout v$(rpm -q --qf '%{VERSION}' klassy)
    python3 tools/gen-klassy.py /tmp/klassy
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Anthrazit-Änderungen gegenüber „Defenestrated 11“. Je Einstellung sind alle
# bekannten Schlüsselnamen aufgeführt; gesetzt wird nur, was die Version kennt.
OVERRIDES = {
    "WindowCornerRadius": "12",
    # halbtransparente Titelleiste mit Blur
    "ActiveTitleBarOpacity": "88", "TitleBarOpacityActive": "88",
    "InactiveTitleBarOpacity": "94", "TitleBarOpacityInactive": "94",
    "BlurTransparentTitleBars": "true",
    # Nicht die Transparenz der Titelleiste auf den App-Kopfbereich übertragen:
    # das macht Klassy per eigenem Hintergrund und bricht dabei den Blur von
    # Apps, die selbst Blur anfordern (z. B. Konsole mit transparentem Profil).
    "ApplyOpacityToHeader": "false",
    # dezenterer Hover-Hintergrund der normalen Buttons
    "ButtonBackgroundOpacityActive": "12", "ButtonBackgroundOpacityInactive": "12",
    # feine helle Kontur statt Schwarz auf Schwarz
    "WindowOutlineContrastOpacityActive": "18", "WindowOutlineContrastOpacityInactive": "10",
    "ShadowStrength": "200", "ShadowStrengthActive": "200", "ShadowStrengthInactive": "110",
}

# Diese gehören zu KWin, nicht zu Klassy (setzt install.sh in kwinrc)
KWIN_KEYS = ("KwinBorderSize", "KwinButtonsOnLeft", "KwinButtonsOnRight")

STYLE = """[Style]
FrameCornerRadius=FCR_Custom
FrameCustomCornerRadius=5
ButtonGradient=false
MenuOpacity=72
ViewDrawFocusIndicator=true
MenuItemDrawStrongFocus=true
"""


def schema(kcfg_text):
    """Schlüssel → Gruppe, inklusive parametrisierter Einträge Name$(Param)."""
    keys = {}
    for g in re.finditer(r'<group name="([^"]+)">(.*?)</group>', kcfg_text, re.S):
        for e in re.finditer(r'<entry name="([^"]+)"(.*?)</entry>', g.group(2), re.S):
            name = e.group(1)
            if "$(" in name:
                base = name.split("$(")[0]
                for v in re.findall(r"<value>([^<]+)</value>", e.group(2)):
                    keys[base + v] = g.group(1)
            else:
                keys[name] = g.group(1)
    return keys


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    src = Path(sys.argv[1])
    keys = schema((src / "libbreezecommon/breezesettingsdata.kcfg").read_text())
    version = re.search(r'set\(PROJECT_VERSION "([^"]+)"\)',
                        (src / "CMakeLists.txt").read_text()).group(1)

    base = {}
    for line in (src / "kdecoration/config/presets/Defenestrated_11.klpw").read_text().splitlines():
        if "=" in line and not line.startswith("[") and not line.startswith("version="):
            k, v = line.split("=", 1)
            base[k] = v
    for k, v in OVERRIDES.items():
        if k in keys:
            base[k] = v

    unknown = [k for k in base if k not in keys and k not in KWIN_KEYS]
    for k in unknown:
        del base[k]
    if unknown:
        print("ignoriert (unbekannt in dieser Version):", ", ".join(unknown))

    out = ROOT / "klassy"
    out.mkdir(exist_ok=True)
    preset = [f"[Klassy Window Decoration Preset File]\nversion={version}\n",
              "[Windeco Preset Anthrazit]"]
    preset += [f"{k}={v}" for k, v in sorted(base.items())]
    (out / "Anthrazit.klpw").write_text("\n".join(preset) + "\n")

    groups = {}
    for k, v in sorted(base.items()):
        if k in keys:
            groups.setdefault(keys[k], []).append(f"{k}={v}")
    rc = [f"# Klassy {version} – Einstellungen für Anthrazit (Basis: Preset „Defenestrated 11“).",
          "# Generiert von tools/gen-klassy.py. install.sh nutzt das als Rückfallebene,",
          "# falls der Preset-Import scheitert; [Style] wird immer gesetzt.", ""]
    for g in sorted(groups):
        rc += [f"[{g}]", *groups[g], ""]
    rc.append(STYLE)
    (out / "anthrazit.klassyrc").write_text("\n".join(rc))
    print(f"klassy/Anthrazit.klpw und klassy/anthrazit.klassyrc für Klassy {version} erzeugt")


if __name__ == "__main__":
    main()
