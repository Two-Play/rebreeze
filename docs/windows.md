# Window management: snap layouts, window switcher, overview

Three parts that bring window management to the Windows 11 model. All
three are plain QML and JavaScript packages for KWin: nothing is compiled,
nothing has to be built again after a KWin update.

```bash
./windows.sh enable                 # install and switch on all three
./windows.sh enable snap switcher   # or only some of them
./windows.sh disable [part …]       # every setting back as it was before
./windows.sh status
./windows.sh uninstall              # disable, then remove the packages
./windows.sh test                   # kwin/tests/windows/run.sh, see "Tests"
```

| Part | What it is | Where |
|---|---|---|
| `snap` | snap layouts: flyout (Meta+Z), bar at the top edge, snap assist | KWin effect `kwin/rebreeze-snap` |
| `switcher` | the window switcher (Alt+Tab) in the ReBreeze look | tabbox layout `kwin/tabbox/rebreeze` |
| `overview` | Meta+Tab opens the overview, desktops in one row, Meta+Ctrl+D / Meta+Ctrl+F4 | settings of KWin, KWin script `kwin/rebreeze-desktops` |

`enable` writes down every setting before it changes it
(`~/.local/share/rebreeze-windows/previous`); `disable` puts each one back,
or removes the key when there was none. `./uninstall.sh` calls
`./windows.sh uninstall`. KWin keeps its list of packages for 30 seconds,
so right after the first install `enable` may wait up to half a minute until
KWin sees the new effect.

The Multitasking page of the settings app shows switches for the snap
layouts once the effect is installed (on/off, the assist, the bar at the top
edge), and offers "ReBreeze" in its list of task switchers.

## 1. Snap layouts

![The flyout](screenshots/windows-flyout.png)

- **Meta+Z** opens a flyout below the title bar of the active window with
  the layouts that fit the screen it is on:

  | Screen | Layouts |
  |---|---|
  | landscape | halves · 2/3 + 1/3 · half + two stacked · quarters |
  | landscape, 1600 or wider | also thirds · 1/4 + 1/2 + 1/4 |
  | portrait | two rows · 2/3 + 1/3 rows · row + two side by side · quarters |
  | portrait, 1600 or taller | also three rows |

- Keyboard: arrow keys move between the areas (by position), Tab and
  Shift+Tab walk through all of them, Return or Space places the window,
  Escape closes. Digits are a shortcut: the first digit is the layout, the
  second the area (Meta+Z, 2, 1 = the wide left area). The current area is
  filled in the accent colour and carries a focus ring.
- Mouse: hover, click. A click beside the flyout closes it.
- **Snap assist**: after a window is placed, the remaining areas are offered
  one after the other, each with the windows that are not placed yet (icon,
  title, live picture; most recently used first). Arrow keys and Return, or a
  click; Escape or a click elsewhere ends it. Windows from other screens are
  offered too and are brought over.

  ![Snap assist](screenshots/windows-assist.png)

- **Dragging a window to the top edge** shows the same layouts as a bar at
  the top of the screen the pointer is on. Moving over an area outlines it on
  the screen; dropping there places the window and starts the assist. The bar
  appears in the middle 60 % of the width; beside it the top edge still
  maximises, the side edges still tile to halves and corners (KWin's own).

  ![The bar at the top edge](screenshots/windows-bar.png)

- **Dragging a placed window away** gives it back the size it had before it
  was placed (also when it was maximised in between), under the pointer at
  the same share of its width – as KWin does for its own tiles.
- **Resizing** a placed window: when the resize ends, the windows that
  shared the moved edge follow, so the layout stays closed.
- Areas are computed from KWin's "maximise area" of the screen and desktop:
  panels are respected, every screen has its own areas. When screens change,
  placed windows are fitted again.
- Settings (`kwinrc`, group `Effect-rebreeze-snap`): `TopBar` (true),
  `Assist` (true), `Gap` (0, pixels between areas, at most 32).

How it is built: the flyout and the assist are a `SceneEffect`, because that
is the only thing a script can show in KWin 6.8 that gets the keyboard. A
scene replaces the picture of the screen, so it draws the desktop itself
from the windows' live pictures (as KWin's tile editor does). During a move
the pointer belongs to the move and no scene can be shown: the bar is a
plain window without input that follows `Workspace.cursorPos`. KWin's own
tiles are not used: quick tiles have no thirds, and custom tiles are the
user's saved layout, which a script should not rewrite.

### What KWin does not allow from a script

**Hovering the maximise button.** The scripting API has no object for the
decoration or its buttons, and no signal for the pointer entering one. A
script cannot learn that the pointer rests on the maximise button; guessing
it from the title bar's geometry (button order from `kwinrc`, sizes from
Klassy's settings) would break with every decoration setting, with
client-side decorated windows and at other scales, and was not built.

What it would need: a small compiled KWin plugin (C++, built against the
KWin headers like [ReBreeze Glass](glass-effect.md), so version-locked in
the same way) that takes `window->decoration()`, finds the
`KDecoration3::DecorationButton` of type Maximize, watches `hovered` with
a delay of about half a second and then triggers the registered shortcut
"ReBreeze Snap Layouts". About a day of work plus its tests; it could live
in the glass plugin, so there is still only one thing to rebuild after a
KWin update. Windows that draw their own title bar (GTK apps) have no such
button in any case.

Other limits:

- The flyout and the assist take the whole screen as a scene; KWin's blur
  does not apply inside a scene, so the glass panel blurs the scene's own
  picture of the desktop.
- Windows tiled by KWin itself (Meta+arrow, side edges) are left to KWin;
  they are offered in the assist like any other window.
- Neighbours follow a resize when it ends, not while it is going on.
- A panel that changes its height while windows are placed is not noticed
  until the screen layout changes.

## 2. Window switcher

![The window switcher with 14 windows](screenshots/windows-switcher.png)

`kwin/tabbox/rebreeze` is a layout for KWin's task switcher: a centred
glass panel (the Plasma dialog background of the ReBreeze style), per window
its icon, title and a large live picture, the chosen one framed in the
accent colour. Keys and mouse are KWin's own: Alt+Tab / Alt+Shift+Tab, arrow
keys, release to activate, Escape to cancel, click to activate, a close
button on the entry under the pointer.

The pictures start at 16 grid units and shrink in steps down to 8 until the
rows fit into 90 % of the width and 80 % of the height of the screen; with
more windows than that the list scrolls and keeps the chosen entry visible.

`enable switcher` sets `kwinrc [TabBox] LayoutName=rebreeze` and
`HighlightWindows=false` (otherwise KWin hides all other windows behind the
panel while switching).

## 3. Overview and virtual desktops

What KWin's overview lets us set without forking it (`kwinrc
[Effect-overview]`): the screen edge that opens it, whether minimised
windows are shown, whether typing filters windows, the layout of the window
grid – and its shortcuts. **Not** settable or themable: where the desktop
bar is (always at the top), the search field, the window labels, sizes and
spacing. Its QML is compiled into KWin; only the colours follow the colour
scheme.

`enable overview` therefore sets up what is there:

- **Meta+Tab** opens the overview (taken from "walk through windows", which
  keeps Alt+Tab; Meta+W keeps working),
- desktops in **one row** that does not wrap around from the last to the
  first,
- no hot corner for the overview,
- **Meta+Ctrl+D** makes a desktop right of the current one and goes there,
  **Meta+Ctrl+F4** closes the current one (its windows move to the
  neighbour); KWin's own Meta+Ctrl+Left/Right switch between them.

### A faithful Windows 11 task view

Desktops as a strip of live pictures at the bottom, "New desktop" at its
end, windows in rows above it, renaming and reordering in place: that needs
an effect of our own. It can be a QML `SceneEffect` like the snap layouts –
window pictures, desktop pictures, moving windows between desktops by drag
and drop, search and keyboard navigation are all available to QML – so no
C++ and no rebuild after KWin updates. The cost is that KWin's overview
would be re-implemented rather than adjusted: window layout, animations in
and out, touchpad gestures (a script cannot follow a gesture finger by
finger; only "gesture finished" is available) and several screens. Roughly
a week of work with tests. **Not built**; say so if it is wanted.

## Keyboard, schemes, scale, language

Everything can be used with the keyboard alone and shows where the focus
is. Colours come from the colour scheme (dark and light), sizes from grid
units, so the parts scale with the screen (tested at 100 % and 200 %).
The texts are English in the code and German in
`translations/de/LC_MESSAGES/rebreeze-windows.po`.

![The flyout in the light scheme at 200 %](screenshots/windows-flyout-light.png)

## Tests

`kwin/tests/windows/run.sh` (or `./windows.sh test`) runs three throw-away
sessions – a nested `kwin_wayland --virtual`, a private D-Bus session,
private configuration, data, cache and runtime folders – and uses
`./windows.sh` itself in there. Pointer and keys are made up through KWin's
fake-input protocol, the windows are plain coloured Wayland windows
(`client.py`, pure Python, nothing is built).

| Scenario | Checks |
|---|---|
| `main` (1280x800, bottom panel, dark) | geometry of every area of every layout, above the panel · flyout by keys, arrows and mouse · assist offer, its order, three-area layouts · old size when dragged away, also after maximising · the bar, its target outline, drop on an area · KWin's own maximise beside the bar · neighbour follows a resize · switcher shows, is centred, frames the choice, walks both ways, Escape, click, 14 windows in rows · Meta+Tab overview · desktop shortcuts · `disable` gives every setting and shortcut back, unloads cleanly, no complaint in KWin's log · `uninstall` |
| `wide` (two screens 1920x1080) | thirds and 1/4 + 1/2 + 1/4 · areas on the second screen · the assist brings a window over from the other screen · the bar on the screen the pointer is on |
| `scaled` (200 %, light) | areas in logical pixels · the switcher inside the screen |

`tools/tests/scripts.sh` checks `windows.sh` against stand-ins: what it
writes, that a second `enable` does not forget the original values, single
parts, the shortcuts, and that nothing is touched when KWin does not answer.

What the nested session cannot show, and a real session (or the test VM)
has to:

- a real pointer: how the bar and the flyout feel while dragging, touchpad
  and touch screen,
- real applications: windows with minimum sizes larger than an area, apps
  with their own title bar, XWayland windows,
- real panels (the tests use a stand-in panel of fixed height) and screens
  with different scale factors side by side,
- together with ReBreeze Glass: the glass effect is a compiled plugin and
  was not loaded in these tests,
- the switches on the settings page (QML only, not run here).
