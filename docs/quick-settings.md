# Tidying the tray and quick settings

[← back to the README](../README.md)

```bash
./tray.sh quick    # Windows 11 layout: one quick settings button, date below the time
./tray.sh group    # only network, volume, battery, notifications fixed; the rest into the ^ menu
./tray.sh reset    # KDE default, without the quick settings button
```

`./tray.sh quick` adds `plasmoid/org.kde.rebreeze.quicksettings` right of the
tray: network, volume and battery as one button (scroll = volume, middle click
= mute). A click opens the quick settings: tiles for Wi-Fi, Bluetooth, airplane
mode, power saver, night light and do not disturb, sliders for brightness and
volume, and pages for networks (with password entry), Bluetooth devices, sound
outputs and power modes. Tiles only appear when the hardware is there. The
covered tray items move into the ^ menu, where they keep working (volume keys,
battery warnings). Plasma restarts briefly; the previous panel configuration is
kept as `plasma-org.kde.plasma.desktop-appletsrc.rebreeze-tray.bak`.
