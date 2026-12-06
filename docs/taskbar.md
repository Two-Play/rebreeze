# Animated taskbar

[← back to the README](../README.md)

`plasmoid/org.kde.rebreeze.tasks` is its own taskbar based on KDE's task model,
written entirely in QML (no compiling, survives Plasma updates):

- the active pill glides to the neighboring icon (stretching like Windows 11);
  for icons further away it shrinks and grows again under the new one
- when an app starts, a small pill bounces back and forth under its icon
- unpinned apps fly in from below and fly out again when closed; the bar
  smoothly adjusts its width
- hover and click animations, pulsing for "attention"
- pin, group and reorder by dragging
- progress (installing, downloading, copying) as a bar under the icon, plus a
  tinted background, colored like Windows: green while running, orange paused or
  waiting for you, red failed (paused/error come from KDE's job display, e.g. Dolphin,
  Discover). Counters (unread messages, mails) as a badge
- the start menu button gets the same hover area as the app icons
- tooltip with a live preview of each window (click brings it to the front, × or
  middle click closes it) and media controls when the app is playing something
- right click: the app's jump list (e.g. "New private window"), places, recently used
  files, pin, "More" (move, size, keep on top, fullscreen, all desktops), minimize,
  maximize, close
- middle click opens a new window, the mouse wheel switches between the windows of
  an app, holding a file briefly over the icon brings the window to the front

The taskbar uses progress, counters and jump lists directly from KDE's own taskbar
library (`taskbar.sh` links it). If it is missing, the taskbar runs without these
three extras. Not included: showing and muting audio that is playing.

```bash
./taskbar.sh enable     # replace the KDE taskbar in the panel (pinned apps stay)
./taskbar.sh disable    # back to the KDE taskbar
```
