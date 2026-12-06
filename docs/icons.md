# Icon theme ReBreeze Fluent

[← back to the README](../README.md)

`icons.sh` installs the own icon theme **ReBreeze Fluent**
(`icons/ReBreezeFluent`, drawn by `tools/gen-icon-theme.py`), in a soft,
Windows-11-like look:

- **symbols** (actions, status, toolbars, menus): clear 1 px outlines on a
  16 px grid with round ends. They use KDE's `ColorScheme` stylesheet, so they
  follow light and dark color schemes by themselves
- **folders** with a soft gradient, a sheet of paper peeking out and a small
  sign for the special folders (documents, downloads, pictures, music, …).
  Their color follows the accent (`--folders`); Dolphin's "Change folder
  color" keeps working
- **file types**: a white page with a colored sign per kind (text, code,
  images, video, music, archives, PDF, documents, spreadsheets,
  presentations, packages, disk images, fonts, …), drawn for every file type
  Breeze knows
- **drives and devices**: hard disk, SSD, USB stick, SD card, discs, screen,
  laptop and phone as flat objects; trash; info, warning and error signs
- **KDE apps and settings pages**: rounded tiles with a gradient and a white
  symbol – Dolphin, System Settings, Konsole, Kate, KWrite, Spectacle,
  Discover, Okular, Gwenview, Ark, System Monitor, KCalc, Elisa, Filelight,
  KDE Connect and more, all categories and pages of the System Settings, and
  the ReBreeze apps (`system-file-manager`, `preferences-system`,
  `utilities-system-monitor`)

Only names of system icons and of KDE apps are defined. Every other program
(Firefox, Steam, Flatpaks, AppImages, …) keeps its own icon: the theme falls
back to Breeze Dark, Breeze and hicolor through `Inherits=` and never
contains icons named after other apps.

```bash
./icons.sh install                    # install and activate ([Icons] Theme in kdeglobals)
./icons.sh install --folders Petrol   # Akzent | Platin | Petrol | Bernstein | Eisblau | Gelb | #rrggbb
./icons.sh files                      # only copy the files, activate nothing
./icons.sh uninstall                  # back to the icon theme used before
```

By default (`Akzent`) the folders take the accent colour of the colour scheme
and follow it when it changes (a systemd path unit runs `./icons.sh follow`).
`./install.sh` keeps ReBreeze Fluent when
it is active and recolors its folders to the new accent; `./uninstall.sh`
removes it as well. Open apps show the new icons after a restart.

To change symbols, colors or which names a drawing is used for, edit
`tools/gen-icon-theme.py`, then run
`python3 tools/gen-icon-theme.py --out icons/ReBreezeFluent` and `./icons.sh install`.
