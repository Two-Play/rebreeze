# Calendar

[← back to the README](../README.md)

![Calendar](screenshots/calendar.png)

`apps/calendar` (`rebreeze-calendar`) is a calendar in the look of the other
ReBreeze apps: on the left **New event**, a small month, the calendars with
their colours and the settings; beside it the tool bar (today, back and
forward, what is shown, the views, search) and the view on the rounded
surface. In a narrow window the sidebar makes room (F9 or the button brings
it over the view), the views become a list to choose from and the week shows
three days.

```bash
./calendar.sh run        # build in the toolbox and start it
./calendar.sh install    # install to ~/.local, with the background part for reminders
./calendar.sh uninstall
```

- **Views**: month (six weeks, as many events per day as fit and "+ 2 more",
  which leads to the day), week and day (a time line with a line for now;
  events at the same time share the width; all-day events in a row on top)
  and agenda (the next three months as a list). Today is marked, week
  numbers can be switched on; the first day of the week and the 12 or 24
  hour format come from the region settings.
- **Moving around**: the arrow buttons, the wheel over the view, the small
  month, and the keyboard: `1` to `4` choose the view, `T` goes to today,
  Page Up/Down a month, week or day back and forward, the arrow keys choose
  a day (and a time in the week and day view), Tab goes through the events,
  Escape gives the keyboard back to the days.
- **Events** are made with **New event** (Ctrl+N), Enter or a double click
  on a day or a time, or by dragging over a time range. The dialog has the
  title, the place, start and end (dates and times can be typed loosely:
  `1230`, `9`, `24.12.`), all day, the calendar, repetition, a reminder and
  notes. A click on an event shows its details, Enter or a double click
  edits it, Delete removes it. In the week and day view an event is dragged
  to another time or day and made longer or shorter at its lower edge; with
  the keyboard Ctrl+arrows move it and Ctrl+Shift+Up/Down change its length.
- **Repetition**: every day, week (on chosen days), month or year, every so
  many of them, for ever, until a day or a number of times. Changing or
  deleting one event of a series asks: only this one, this and the following,
  or all. Rules this dialog cannot show (from other programs) are kept as
  they are.
- **Time zones**: events are kept in the time zone they were planned in. An
  event at 9:00 stays at 9:00 across the change to and from summer time; an
  event from another zone shows in local time, with a note naming its zone.
  There is no time zone chooser: new events are in the system's zone.
- **Reminders**: a notification (the ReBreeze notifications service or any
  other, `org.freedesktop.Notifications`) at the start or minutes, hours or
  days before, with **Open**, which shows the day. See "In the background".
- **Calendars**: any number, each with a name and a colour, shown or hidden
  with a click. The menu of a calendar renames it, imports into it, exports
  it or removes it (after a question; undo brings it back).
- **Holidays** (if `KHolidays` is installed): the public holidays of a
  region as a calendar of their own, chosen in the settings.
- **Search** (Ctrl+F) lists the events whose title, place or notes contain
  the text, a year back and two years ahead.
- **Settings**: week numbers, the hour the day view starts at, the calendar,
  length and reminder of new events, the holidays' region, the theme (as the
  system, light or dark, for this app only; needs `KColorScheme` at build
  time) and the own title bar.
- **Undo** (Ctrl+Z, or the bar at the bottom after a change): the last 20
  changes to events and calendars of this session.

## Where the events are

One iCalendar file per calendar, in
`~/.local/share/rebreeze-calendar/calendars/<id>.ics`, and `calendars.json`
beside them with each calendar's name, colour and whether it is shown. They
are read and written with `KCalendarCore`, the library KDE's own calendar
programs use. No account and no service (Akonadi) is needed, and nothing is
read from the calendars of other programs.

- A `.ics` file put into the folder shows up as a calendar; one changed by
  another program (a sync tool, an editor) is read again at once.
- **Import** (the + beside "Calendars", a calendar's menu, or
  `rebreeze-calendar file.ics`) copies the events of a file into a new or a
  chosen calendar; **Export** writes a calendar as one file.
- **Follow an address**: a calendar that is fetched from an `https://` or
  `http://` address (or a file) now, with **Read again now** in its menu and
  when its copy is older than six hours. It cannot be changed here. Nothing is sent but the request for the file.
- Writes are atomic (a temporary file that replaces the old one). Before the
  first change to a file in a session, the file as it was is kept as
  `<id>.ics~`.
- Files are parsed in a worker thread: a huge calendar does not freeze the
  window. A file over 32 MB is refused. A file that is damaged or cut off is
  shown with a warning, is not written to and is left exactly as it is.
- Titles, places and notes from files are shown as plain text. In notes,
  only `http://`, `https://` and `mailto:` addresses become links.

## In the panel

The [date and time applet](datetime.md) shows these events in its popup: it
runs `rebreeze-calendar --events 2026-12-01 2026-12-31`, which prints the
shown calendars' events of these days as JSON (title, place, start, end, all
day, colour) and quits, without a window and without writing anything. The
popup's **Calendar** link opens the app on the selected day:
`rebreeze-calendar --date 2026-12-24`.

A compiled plugin for Plasma's own calendar (`org.kde.plasma.calendar`
event plugins) was not built: plasmashell only loads those from the
system's plugin folder, which this project does not write to.

## In the background

Reminders must come while the window is closed. The calendar does it like
the clock: one process, started at sign-in by a systemd user unit.

- `./calendar.sh install` installs the app to `~/.local` and the unit
  `~/.config/systemd/user/rebreeze-calendar.service`, and starts it. It runs
  `rebreeze-calendar --background`: no window, one check at the time of the
  next reminder (at least every hour, and when a file changes).
- Starting the calendar while it runs only asks it (D-Bus,
  `org.kde.rebreeze.calendar`) to open its window; closing the window hides
  it again.
- Without the unit, reminders only come while the window is open. The
  settings say which of the two is the case.
- Reminders that were due while the computer was off or asleep are shown at
  the next start, as long as their event is not over yet. The time of the last
  check is kept in `~/.local/state/rebreeze-calendar/last-reminder`.

## Tests

```bash
./calendar.sh test [folder for screenshots]
```

- `tests/calendartest.cpp` (unit test, temporary folders, Berlin time):
  dates and typed times; events saved and read back; daily, weekly (chosen
  days, until a day), monthly and yearly repetition; the same local time
  across the change of the clocks and on the day itself; an event planned in
  New York; changing one event of a series, this and the following, and all
  from a later one; deleting and undo; the layout of overlapping events;
  holidays; awkward but valid files (folded lines, other line ends, a
  floating time, an unknown zone, `RDATE`, `EXDATE`, a series with
  exceptions), broken, empty and too large files, an event every minute for
  ever, a calendar with 20 000 events; a file changed by another program;
  import, export, a followed file; the read-only mode of `--events`; links
  in notes; reminders, also those missed.
- `tests/pages.qml` drives the window in a throw-away session (nested KWin,
  private D-Bus, private configuration, data and runtime folders) on a
  **test clock** (Thursday, 24 December 2026, 09:05 in Berlin; only in the
  test build, see README.md) with test calendars: the four views with keys,
  mouse and wheel; events made in the dialog, with a double click and with a
  drag; moved and made longer with the mouse and the keyboard; a series
  changed and deleted for one, the following and all; undo; details and
  links; search; calendars hidden, added, removed; a broken file and one
  with 6000 events put into the folder; a file changed from outside; import
  and a followed file; a reminder and its **Open**; the settings, the own
  title bar and a narrow window. It runs in dark, light and German.
  `tests/run.sh` then asks the program for the events of a day as the date
  applet does.

What only the real desktop shows: the date applet in the real panel with the
installed app, reminders across a real sign-out and sign-in (the systemd
unit), the notification's **Open** button in a real notification server, the
file dialogs for import and export, and following an address on the network
(the tests only use a local file).
