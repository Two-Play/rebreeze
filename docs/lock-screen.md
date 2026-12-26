# Lock screen and log-out dialog

[← back to the README](../README.md)

Plasma's lock screen and its log-out dialog in the look of the
[sign-in screen](sign-in.md): the shell package
`shell/org.kde.rebreeze.lockscreen`, switched on with `./lockscreen.sh`.
Made for and tried with **Plasma 6.8** on Wayland.

![Lock view](screenshots/lock-screen.png)
![Sign-in view](screenshots/lock-screen-sign-in.png)
![Log-out dialog](screenshots/lock-screen-logout.png)

```bash
./lockscreen.sh test            # try it in a throw-away session; locks nothing
./lockscreen.sh enable          # install and switch on (from the next sign-in)
./lockscreen.sh status          # what is installed, what the running session uses
./lockscreen.sh disable         # Plasma's own screens come back
```

No sudo, nothing outside the home folder. The settings app has a switch for
it under *Lock screen › ReBreeze lock screen*; like `enable` and `disable`
it takes effect at the next sign-in.

If unlocking should ever fail: `Ctrl+Alt+F3`, sign in on the text console,
`loginctl unlock-session`, then `./lockscreen.sh disable`.

## What it does

**Lock view.** The wallpaper chosen for the lock screen (settings app or
Plasma's module; `kscreenlockerrc`), sharp, with a large clock and the date,
the battery state on a laptop, and the media controls (title, artist,
previous / play / next) when something plays and Plasma's setting *Media
controls* is on. A key press, a click, a touch (so also a swipe) or the mouse wheel brings the
sign-in view;
a typed character goes straight into the password field.

**Sign-in view.** The wallpaper blurred and dimmed, the user's picture and
name, the password field with a button that shows what was typed, and below
it:

- a hint when Caps Lock is on,
- a clear message for a wrong password ("Wrong password. Try again."; after
  three failures it points to Caps Lock and the keyboard layout),
- what PAM itself says, word for word – for instance that the account is
  locked after too many attempts – and, when PAM makes the next attempt
  wait, a countdown; a password typed meanwhile is sent when PAM asks again,
- the fingerprint reader's and the smart card's prompts, if the greeter
  reports such a way to unlock; the other ways it offers can be chosen,
- an *Unlock* button in place of the field for an account without a password.

Bottom left the keyboard layout (click or Return: the next one), bottom
right *Switch user*, *Sleep*, *Hibernate*, *Restart* and *Shut down*, each
only if the session allows it. Restart and shut down ask first, because
programs may be open behind the lock. Escape empties the field, then returns
to the lock view; so do 30 seconds without input, and what was typed is
forgotten.

**Log-out dialog** (`contents/logout/Logout.qml`, shown by
`ksmserver-logout-greeter`): Sleep, Hibernate, Restart, Shut down, Log out,
Cancel over the dimmed desktop; with pending offline updates also "Install
updates and restart / shut down". Asked for one action (the start menu's
"Restart"), it shows that action with a 30-second countdown, which any key
stops. It names where a restart leads if not back here (firmware setup, boot
menu, another boot entry) and warns when other users are signed in.

Both screens are usable with the keyboard alone (Tab, Shift+Tab, arrow keys
in the dialog, Return/Space, Escape), show a focus ring on every control, and
name every control for screen readers. They scale with the screen (tried at
100 % and 200 %, down to 1280×720 at 200 %) and always use light text on the
dimmed wallpaper, in the light and the dark colour scheme alike; the accent
is the scheme's highlight colour. German texts:
`translations/de/LC_MESSAGES/rebreeze-lockscreen.po`.

Not there: a count of waiting notifications. Plasma's lock screen has no
such thing and gives the greeter no access to notifications; nothing of
their content is shown either. The virtual keyboard button of Plasma's lock
screen is not included.

## How Plasma picks its lock screen, and what ReBreeze does

In earlier Plasma releases the lock screen was part of the global theme (the
look-and-feel package). **In Plasma 6.8 it is part of the shell package**:
`kscreenlocker_greet` loads `contents/lockscreen/LockScreen.qml`, and
`ksmserver-logout-greeter` loads `contents/logout/Logout.qml`, from the
package of type `Plasma/Shell` named by

1. `ShellPackage` in the group `[Shell]` of `plasmashellrc`, else
2. the environment variable `PLASMA_DEFAULT_SHELL`, else
3. `org.kde.plasma.desktop`.

ReBreeze's global theme (`look-and-feel/org.kde.rebreeze.desktop`, applied
by `install.sh`) therefore has no say in this any more, and it is left as it
is.

**Why not switch the setting.** `plasmashell` – the desktop itself – reads
the same `ShellPackage`. Switching it would change far more than the lock
screen:

- the desktop keeps its panels and widgets in a file named after the shell
  (`plasma-<shell>-appletsrc`): with another shell package it starts from an
  empty layout, the user's panels seem gone;
- the shell package also carries the desktop's default layout, the panel
  and desktop views, the widget explorer, the "edit mode" toolbars, the
  on-screen display and the layout templates. A package that only has a lock
  screen falls back to Plasma's for all of them (`X-Plasma-FallbackPackage`),
  but every one of them would from then on be looked up through our package;
- the settings module for the lock screen and a later global theme change
  would see a shell they do not know.

A copy of Plasma's whole shell package with only two folders replaced was
ruled out as well: it would freeze the desktop's own QML at the copied
version, and links into the system's package are refused by the package
loader.

**What `./lockscreen.sh enable` does instead.** Only the two programs that
show these screens get the name of the package, through the environment
variable, and the setting stays untouched:

| Program | started by | how it gets `PLASMA_DEFAULT_SHELL=org.kde.rebreeze.lockscreen` |
|---|---|---|
| `kscreenlocker_greet` | KWin, with KWin's environment | a drop-in for `plasma-kwin_wayland.service`: `~/.config/systemd/user/plasma-kwin_wayland.service.d/rebreeze-lockscreen.conf` |
| `ksmserver-logout-greeter` | D-Bus (`org.kde.LogoutPrompt`) | a service file of the user that goes before Plasma's: `~/.local/share/dbus-1/services/org.kde.LogoutPrompt.service` |

`plasmashell` is a service of its own and never sees the variable; KWin does
not read it. The package is copied to
`~/.local/share/plasma/shells/org.kde.rebreeze.lockscreen` (it declares
Plasma's desktop shell as its fall-back package).

Both entries go through a small **guard** (`~/.local/share/rebreeze/lockscreen/guard`).
At every sign-in it hands out the package only if

- the package is complete,
- the switch in the settings app is on (`rebreezerc`, `[LockScreen] Enabled`),
- `plasmashellrc` names no other desktop shell, and
- Plasma is still of the series the lock screen was tried with
  (`X-ReBreeze-TestedPlasma` in `metadata.json`, now 6.8). After a system
  update to another series Plasma's own screens are used until this package
  has been tried with it; `./lockscreen.sh status` says so.

The only setting that may be touched: if `plasmashellrc` has `ShellPackage`
written out with its default value (`org.kde.plasma.desktop`, or empty), the
variable would be ignored. `enable` then saves the file to
`~/.local/share/rebreeze/lockscreen/backup/` and removes that one line –
which changes nothing for the desktop – and `disable` puts it back. With
another shell named there (Plasma Mobile, Bigscreen), `enable` refuses.

`disable` removes the drop-in, the D-Bus file, the package, the guard and
the catalog; `uninstall.sh` calls it.

Limits of this way: it needs Plasma started through systemd (the default)
on Wayland. Started otherwise (`startkderc`: `systemdBoot=false`, or X11),
KWin does not get the variable and Plasma's lock screen stays; nothing
breaks. The running session keeps the lock screen it started with.

## It must never weaken locking

- The lock screen decides nothing. Whether the session is unlocked is
  decided by PAM in the greeter; the QML only passes on what was typed and
  shows what comes back. `Qt.quit()` ends the greeter only after PAM agreed.
- Nothing on it starts a program or opens a file or a link. Its controls
  are: the password, the ways to unlock the greeter offers, the keyboard
  layout, switch user (Plasma's own session switch), sleep, hibernate,
  restart and shut down (through Plasma's session management, with the
  rights of the session), and the media keys.
- No notification content. Texts from outside (PAM, the player's title, the
  user name) are shown as plain text, never as markup.
- **A broken theme falls back, it does not unlock.** The greeter checks the
  package (`X-Plasma-APIVersion` at least 2) and then loads `LockScreen.qml`;
  if that fails it logs "Failed to load lockscreen QML, falling back to
  built-in locker" and shows the plain lock screen compiled into it. If even
  that fails, the greeter ends and the lock service starts it again, and
  after several failures shows its emergency text ("the screen locker is
  broken … `loginctl unlock-session`"); the session stays locked throughout.
  So everything the greeter must be able to rely on is loaded at start
  (`LockScreen.qml`, `LockUi.qml`, `components/`), where an error triggers
  that fall-back, and everything that depends on Plasma's private modules
  (session actions, Caps Lock state, keyboard layouts, battery, media,
  on-screen display, list of ways to unlock) lives in `parts/` and is loaded
  on its own: if one of them fails, only that part is missing.
- `LockScreen.qml` first checks that the greeter offers the interface it
  was written for; if not, it loads Plasma's own lock screen from the
  system's shell package.
- The log-out dialog: on an error in `Logout.qml` the program loads the
  dialog of the fall-back package, Plasma's own.

## Tests

```bash
./lockscreen.sh test [folder for screenshots]     # = shell/org.kde.rebreeze.lockscreen/tests/run.sh
tools/tests/scripts.sh                             # lockscreen.sh with stand-ins, in a private home
```

`tests/run.sh` starts the real `kscreenlocker_greet --testing` (an ordinary
window that locks nothing) in a throw-away session: a nested
`kwin_wayland --virtual`, a private D-Bus session, private configuration,
data, cache and runtime folders, and no system bus. Because the greeter
talks to PAM even in testing mode, it runs in a `bwrap` sandbox that shows
it another `/etc/passwd` (the user is "tester", *Test User*) and another
`/etc/pam.d`: test stacks that compare with a test password. The real
account, the real PAM configuration and the fingerprint service are never
asked, and no real password is typed. A driver, added to the test's copy of
the package only, sends real key and mouse events. The runs:

| Run | checks |
|---|---|
| `main-dark` | lock view, key / typed character / click / Escape, tab order and screen-reader names, focus ring, layout switch, restart and shut down ask first, show password, wrong password (message, field emptied, still locked), three failures, empty password, return to the lock view when idle, the test password unlocks |
| `layout-light`, `layout-small` | 1920×1080 at 200 % in the light scheme, 1280×720 at 200 % in German: everything inside the screen, nothing overlaps, no fingerprint hint without a reader |
| `attempts` | PAM pauses 5 s and locks the account after two failures: the failure is reported at once, the countdown shows, the next password waits, PAM's text is shown |
| `fingerprint` | a second PAM stack stands in for the reader: its prompt shows, "the finger" unlocks |
| `no-password` | PAM agrees without asking: the Unlock button |
| `broken-part` | a syntax error in `parts/Sessions.qml`: the lock screen works, without power buttons |
| `pristine` | the package exactly as installed loads without warnings |
| `broken` | a syntax error in `LockUi.qml`: the greeter reports the fall-back and stays up, locked |
| `mismatch` | an interface the lock screen does not know: Plasma's own lock screen is loaded |
| `logout-dark`, `logout-light` | the dialog (`ksmserver-logout-greeter --windowed`): actions by what the session allows, tab and arrow keys, names, countdown and what stops it, German texts, Escape closes. What the dialog would ask for is kept inside the test. |
| `logout-pristine`, `logout-broken` | loads as installed; with a syntax error Plasma's dialog comes instead |

What these tests cannot show, and what has to be tried on a real system (a
virtual machine first):

- real locking through KWin and logind (`loginctl lock-session`, Meta+L,
  lock on idle, lock on suspend and resume), where the greeter is no window
  but the lock surface, on one screen and on several;
- that the drop-in reaches the greeter (after the sign-in that follows
  `enable`: `./lockscreen.sh status`) and that the D-Bus file is picked up
  for the log-out dialog;
- the real PAM stack: `pam_faillock` after too many attempts, the delay
  after a failure, an expired password, fingerprint with a real reader, a
  smart card;
- switch user, and restart / shut down from the lock screen with and
  without other users signed in;
- the grace time ("moving the mouse right after locking unlocks"), the
  on-screen display for volume and brightness keys, media keys;
- the blur with software rendering (a virtual machine without 3D).
