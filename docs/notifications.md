# Notifications

`apps/notifications` is the notification service of the desktop
(`org.freedesktop.Notifications`) in the ReBreeze look: popups at the bottom
right, a bell in the tray and a notification centre behind it.
`./notifications.sh install` puts it in place of Plasma's popups and bell,
`./notifications.sh uninstall` brings those back.

![The popups](screenshots/notifications-popups.png)

## The popups

- Up to four at once, the newest at the bottom; critical ones first, with a
  red line, and they stay until closed.
- At most two of one app. More of the same app wait, and its newest popup
  counts them ("+3 more"): a click on the count puts all of them into the
  notification centre and opens it. Other apps and critical notifications
  are not held back.
- With two or more, a small bar on top closes all of them at once. They are
  not thrown away: they lie in the notification centre.
- The time a popup stays runs out as a thin line along its bottom edge. It
  pauses while the pointer is on the popup and while a reply is written.
- The app's actions are buttons of equal width. An app that takes a reply
  (KDE's inline reply: the action `inline-reply`, answered with the signal
  `NotificationReplied`) gets a text field in the popup; the popups take
  the keyboard only while that field is open.
- A progress (the hint `value`) is a bar with the percentage, "Done" at 100.
- A swipe to the right or the cross dismisses one; a click runs the app's
  default action.

## The notification centre

![The notification centre](screenshots/notifications-centre.png)

- What left its popup, newest on top, grouped by app. A group shows its
  three newest; "Show 5 more" in its header opens the rest. The header also
  mutes the app and clears its notifications.
- The bell in the header switches do not disturb; a line below says why it
  is quiet and until when.
- The sliders open the settings in the same window:
  - **Do not disturb**: on or off, for one hour, or until tomorrow morning.
    This is Plasma's own setting (`plasmanotifyrc`), so the quick settings
    tile and Plasma see the same state.
  - **Quiet hours**: do not disturb at the same time every day (also over
    midnight).
  - **Popups by app**: a muted app never pops up, not even with a critical
    notification; what it sends lies in the list, already marked as seen.
- Quiet hours and muted apps are stored in `~/.config/rebreezenotificationsrc`.

The centre is a window of the notification service, not part of the date
applet's popup: the service owns the list (it runs before plasmashell and
without it), the bell shows what is unread, and it works with Plasma's own
clock as well as with [the ReBreeze one](datetime.md).

## Not covered

- File copies and other jobs of KDE apps (`org.kde.JobViewServer`) are
  still shown by Plasma; only progress sent as a notification appears here.
- The quiet hours have one span for every day.

## Tests

`./notifications.sh test` builds a test build and runs
`apps/notifications/tests/pages.qml` in a throw-away session (nested KWin,
private D-Bus and folders): the service's side of the specification, the
popups, the reply, grouping, muting, the quiet hours and the centre.
