# Clock

[← back to the README](../README.md)

![Clock](screenshots/clock.png)

`apps/clock` (`rebreeze-clock`) is a clock app in the look of the other
ReBreeze apps: the navigation on the left (Alarms, Timer, Stopwatch, World
clock, Focus, Settings at the bottom, the next alarm just above), the page
on the rounded surface beside it. In a narrow window the navigation shrinks
to its symbols.

- **Alarms**: a card for each alarm with its time, its name, the days it
  repeats on (once, weekdays, weekends, every day or any days) and when it
  rings next ("Rings in 7 h 12 min"), and a switch. A click edits it: the
  time, a name, the days, a sound (one of the system's sounds or any file)
  and the snooze length (or none). An alarm that rang once turns itself off.
- **Ringing**: a notification with **Snooze** and **Dismiss** (critical, so it
  also shows during do not disturb) and a window of its own over everything,
  with the time, the name and two large buttons (S or Space snoozes, D or Esc
  dismisses; closing the window snoozes). The sound plays in a loop. An
  alarm nobody answers falls silent after the ring length of the settings
  (10 minutes) and leaves a "Missed alarm" notification.
- **Timer**: any number of timers at the same time, each with a name (or
  called by its length) and a large ring that empties clockwise. The quick
  lengths 1, 3, 5, 10, 15, 30 minutes and 1 hour start a timer with one
  click; **Add timer** takes hours, minutes, seconds and a name. Each timer
  has start/pause, reset, **+1 min** and a small window that stays above all
  others. When a timer runs out its card pulses red, a notification offers
  **Restart** and **Stop**, and the alarm sound plays (at most for the ring
  length).
- **Stopwatch**: hundredths of a second, start/stop, laps with lap and total
  time, the best lap in green and the worst in red, and **Copy laps** (a
  table with tabs, for a spreadsheet). Space starts and stops, L takes a
  lap, R resets. It runs on a steady clock: setting the time does not
  change it.
- **World clock**: the local time large, then a card per city with an
  analogue face (light by day, dark at night) or the time in digits, the
  country, today/tomorrow/yesterday and the difference to the local time
  ("−6 h", "+5 h 30 min"), and a sun or a moon. Day and night come from the
  sun's height at the place, computed from the coordinates in
  `/usr/share/zoneinfo/zone1970.tab`. **Add city** searches all IANA time
  zones (`QTimeZone`) by city, country or zone name. A right click moves or
  removes a city.
- **Focus**: work and break in rounds (25 / 5 minutes, a 15-minute long
  break after 4 rounds, all adjustable), a ring for the phase, skip and
  reset, and today's sessions against a daily goal.
- **Settings**: 12 or 24 hours (by default as the language has it), the
  default alarm sound (also used by timers), the snooze length for new
  alarms, the ring length, the theme (as the system, light or dark – for
  this app only), and the own title bar (like Files and Terminal). Below,
  what happens with the window closed, during sleep and during do not
  disturb.

Everything is kept in `~/.config/rebreeze-clockrc`: the settings in
`[General]`, alarms in `[Alarms][<id>]`, timers in `[Timers][<id>]` (a
running timer keeps running across a restart: it counts down to a moment
on the wall clock), the cities in `[World]` and today's focus sessions in
`[Focus]`.

## In the background

Alarms and timers must ring while the window is closed. The clock does it
like the notifications service: one process, started at sign-in by a
systemd user unit.

- `./clock.sh install` installs the app to `~/.local` and the unit
  `~/.config/systemd/user/rebreeze-clock.service`, enables it for
  `graphical-session.target` and starts it. It runs `rebreeze-clock
  --background`: no window, no tray icon, a few MB of memory, one check a
  second.
- Starting the clock from the start menu while it runs only asks it (D-Bus,
  `org.kde.rebreeze.clock`) to open its window; closing the window hides it
  again. `--page timer` (and the desktop file's actions) open a page.
- Without the unit, the clock rings only while it is open, and closing the
  window quits it. The Alarms page and the settings say so.
- `./clock.sh uninstall` stops and removes the unit and the app; the
  alarms stay in the settings file.

## During sleep

A sleeping computer runs no programs: nothing rings while it sleeps.

- The clock arms a `timerfd` on the wall clock for the next alarm or
  timer. When the computer wakes up, it fires at once and everything that
  was due is handled (logind's `PrepareForSleep` and a jump of the wall
  clock against the steady one also trigger a check).
- An alarm up to an hour late rings at once, with "late: the computer was
  asleep" in its notification and window. One more than an hour late (or
  due while the computer was off) is not rung but reported as a "Missed
  alarm". Timers end late and ring then.
- **Waking the computer** needs the timer on `CLOCK_REALTIME_ALARM`, which
  the kernel only grants to programs with the capability `CAP_WAKE_ALARM`.
  The clock tries it at start; with it the computer wakes for the next
  alarm or timer, and the settings say "Alarms wake the computer". A user
  program does not have it, and a user unit cannot give it
  (`WakeSystem=` in a systemd *user* timer is refused for the same reason;
  KDE's alarm app uses a root helper for the RTC). An administrator can
  grant it to the installed program:

  ```bash
  sudo setcap cap_wake_alarm+ep ~/.local/bin/rebreeze-clock
  ```

  `clock.sh` never does this. Whether the firmware then wakes from
  suspend-to-RAM is up to the hardware; from hibernation it usually does
  not.

## Do not disturb

The clock reads Plasma's do not disturb (`plasmanotifyrc`, `[DoNotDisturb]
Until`), the same setting the ReBreeze notifications service and its bell
use. **Alarms always ring**: their notification is critical (shown during
do not disturb) and the sound and the ring window come anyway. Timers and
focus phases only send a normal notification, which the server keeps
quiet, and play no sound; the Alarms page shows a note while it is on.

## Tests

```bash
./clock.sh test [folder for screenshots]
```

- `tests/clocktest.cpp` (unit test, its own temporary configuration
  folder): when alarms ring – once, repeat days, the change to and from
  summer time in Berlin (02:30 on the night the clocks go forward rings at
  03:30; on the night they go back it rings once, at the first 02:30) –
  snooze, dismiss, falling silent and missed alarms, alarms kept and read
  back; several timers ending, pause, +1 min, two ending at once, a timer
  surviving a restart; the stopwatch's laps, best and worst, the copied
  table; world clock differences in winter and summer, against another
  local zone, today/tomorrow, the search, sunrise in Berlin; focus rounds;
  the settings written and read back.
- `tests/pages.qml` drives the window in a throw-away session (nested KWin,
  private D-Bus, private configuration, data and runtime folders) on a
  **test clock**: `REBREEZE_CLOCK_TEST` (only in the test build, see
  README.md) makes `ClockSource` a fake clock
  that starts on Monday, 7 December 2026, 06:00 in Berlin and only moves
  when the test calls `Clock.advance()` or `Clock.setNow()`. It adds
  alarms in the dialog, lets them ring (notification, ring window, sound
  chosen), snoozes through the notification's button, dismisses in the ring
  window, turns on do not disturb as Plasma writes it, runs three timers
  to their end, opens a mini window, takes laps, searches cities, runs a
  focus session, changes the settings and the title bar, and lets the
  computer "sleep" through an alarm. It runs in dark, light and German.
  No sound is played in the tests (`System.muted`); the test checks which
  sound would play.

What only the real desktop shows: the sound itself (QtMultimedia, through
PipeWire), the notification server's buttons, the ring window over a
full-screen app, the mini window kept above others by KWin, waking from
sleep, and the start at sign-in.
