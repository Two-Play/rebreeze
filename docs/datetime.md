# Date and time in the panel

[← back to the README](../README.md)

![Calendar popup](screenshots/datetime.png)

`plasmoid/org.kde.rebreeze.datetime` shows the time, and below it the date, as
a button in the panel, in place of KDE's digital clock. It is written entirely
in QML (no compiling, survives Plasma updates).

```bash
./datetime.sh enable     # replace KDE's digital clock in the panel
./datetime.sh disable    # back to KDE's digital clock
```

Only the plugin name of the existing widget is swapped, so the clock keeps its
place in the panel. The previous panel configuration is kept as
`plasma-org.kde.plasma.desktop-appletsrc.rebreeze-datetime.bak`; Plasma
restarts briefly.

## The button

- the time, and the date below it; the digits have one width each, so the
  button does not twitch as the time passes
- it answers the pointer like the task bar, the start button and the quick
  settings: one rounded plate that fades in on hover, gets stronger while
  pressed and stays faintly while the popup is open, and a ring for the
  keyboard focus (`PanelHighlight.qml`); nothing moves or changes size
- the tooltip has the long date, the week number and today's first events

## The popup

- the time with seconds and the long date on top
- a month calendar: today filled with the accent colour, the selected day
  ringed, days of the neighbouring months dimmed, a dot under days with
  events, optionally a column with the ISO week numbers
- the arrows (or the mouse wheel) turn the months; **Today** leads back
- the selected day's events, all-day ones first, with their times
- a footer with **Calendar** (the [ReBreeze calendar](calendar.md), opened on
  the selected day), **Alarms and timers** (the [ReBreeze clock](clock.md), else
  KDE's `kclock`) and the date and time settings (the ReBreeze settings app,
  else System Settings)

Keyboard, with the focus in the calendar: the arrow keys move by a day or a
week (and into the neighbouring month), Page Up/Down by a month, with Shift by
a year, Home or T go to today, Escape closes the popup.

Events come from the [ReBreeze calendar](calendar.md), if it is installed: the
applet asks it for the shown days (`rebreeze-calendar --events FROM TO` prints
them as JSON, without a window) whenever the popup opens or the month changes.
They also come from Plasma's calendar plugins (`org.kde.plasma.workspace.calendar`:
holidays, and PIM events or astronomical events where they are installed).
Which ones are used is chosen in the configuration. Without the module the
calendar works, it just has no events. Titles are shown as plain text.

## Configuration

Right click on the button, **Configure**:

| | |
|---|---|
| Show the date below the time | on |
| Date format | short, long, with the weekday, ISO 8601, or a custom Qt format such as `ddd d MMM` |
| Time | as in the region settings, 24 hours or 12 hours |
| Show seconds in the panel | off (the popup always shows them) |
| Show week numbers | off |
| Events from | Plasma's calendar plugins; holidays by default |

## Tests

```bash
plasmoid/tests/panel.sh datetime [folder for screenshots]
```

loads the applet with `plasmawindowed` in a throw-away session (nested KWin,
private D-Bus and folders), stops its clock at Thursday, 24 December 2026,
09:05:07 and gives it fixed events (`plasmoid/tests/fakes/datetime`): what
the calendar app prints, texts
and formats, week numbers, keyboard and mouse in the calendar, the change of
day at midnight, the panel button's hover, pressed and focus states, and the
configuration page. The links in the footer are not clicked.

Not covered by a test (needs a real panel): `datetime.sh` in a running
session (the script itself is tested with stand-ins in
`tools/tests/scripts.sh`), the size of the button in a panel of another
thickness or a vertical panel, and Plasma's own configuration dialog.
