# ReBreeze.Ui

The building blocks every ReBreeze app shares, so settings, task manager,
file manager and store look like one family. Built on Qt Quick Controls and
Kirigami's units and colours, but with its own calm, rounded surfaces
instead of Kirigami's pages and cards.

To see every building block live, with the code to use it, start the
UI Gallery: `./gallery.sh run` (`apps/gallery`).

## Use it in an app

```cmake
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(my-app)
```

```qml
import ReBreeze.Ui
```

No registration in C++ is needed: the files are put under
`qrc:/qt/qml/ReBreeze/Ui`, where the QML engine looks by default.

## What is in it

| Type | What for |
|---|---|
| `Style` (singleton) | Colours, radii, sizes and durations – use these instead of own values |
| `SidebarHeader` | Top of the navigation: round badge (initial or icon), title, subtitle, buttons |
| `SearchField` | Search field with magnifier; Escape clears it |
| `NavItem` | Navigation entry with icon, name and the accent pill |
| `NavHighlight` | Just the background of a navigation entry, for own entries |
| `PageTitle` | Large page title with a line below and buttons on the right |
| `SectionLabel` | Title above a group of cards |
| `SettingCard` | Card row: icon, title, description, chevron or own control |
| `SwitchCard` | Card with a switch |
| `ComboCard` | Card with a drop-down list |
| `ExpanderCard` | Card that opens downwards with dependent rows |
| `WheelGuard` | Keeps the mouse wheel from changing a slider while scrolling |
| `PillTabs` | Tabs in a soft frame (pages of a window, light/dark …); the pill with its accent bar slides to the chosen one |
| `ContentSurface` | The rounded page surface right of the navigation |
| `ScrollPage` | Scrolling page with a centred column of limited width |
| `Card` | Plain card with a column for own content |
| `CardBackground` | Just the card background (hover, pressed, current), for own controls |
| `InfoRow` | Label and value in a row, for facts in a card |
| `UsageBar` | Fill bar (disk, memory) that grows in and turns red when nearly full |
| `Tile` | Clickable tile with icon, name, detail and an optional usage bar |
| `PreviewTile` | Clickable tile with a preview on top and a name below (themes, splash) |
| `AccentButton` | Filled button in the accent colour (the main action) |
| `SliderCard` | Card with a slider and its value |
| `SpinCard` | Card with a number field |
| `TextCard` | Card with a text field (`accepted(text)` when the user is done) |
| `RadioCard` | Card with a group of exclusive choices |
| `ColorCard` | Card with a colour swatch and the colour dialog |
| `PathCard` | Card with a folder or file and a button to pick another |
| `Notice` | Message in a page (information, warning, error) with an optional button |
| `FormDialog` | Dialog with the shared look: Enter confirms, Escape cancels |
| `ConfirmDialog` | A question or message on a `FormDialog` |
| `PinnedHeader` | The page title that stays at the top of a `ScrollPage` once it has scrolled away |
| `Chevron` | The small arrow of cards and expanders |
| `WindowGlass` | See-through, blurred window ground (Mica) with its own frame |
| `TitleBar` | The app's own title bar: app icon, window title, own content, window buttons; drag moves, double click maximizes |
| `WindowButtons` | Minimize, maximize/restore and close of an own title bar (close turns red) |
| `TabStrip` | Tabs of a window with several pages: +, optional ⌄ menu, close and middle-click close, drag to reorder (or out), scrolling when full, title bar mode |
| `BarButton` | Flat button of a tool or command bar: icon (text in the tool tip with its key) or icon and text, optional menu arrow |

### Tabs: `TabStrip`

Used by Files, Text Editor and Terminal. The app keeps the tabs in a
`ListModel` and passes it as `model`; `pages` is the `Repeater` that makes
the pages from it (optional). What a tab shows comes from `tabInfo`, a
function `(index, model, page)` returning `{ title, icon, modified,
toolTip, surface }` (any may be left out; without `tabInfo` the model's
roles `title`, `iconName`, `modified`, `toolTip` are used). `modified`
shows a dot instead of the close button, `surface` is the colour of the
page below, which the active tab grows out of.

```qml
TabStrip {
    model: tabModel; pages: pageRepeater; currentIndex: win.currentIndex
    window: win; titleBar: win.ownFrame          // own frame: window buttons, drag moves
    tabInfo: (index, model, page) => ({ title: model.title, icon: "text-plain", modified: model.modified })
    newText: i18n("New document"); newShortcut: "Ctrl+N"; closeShortcut: "Ctrl+W"
    moreText: i18n("Recent files and settings")   // the ⌄ beside +
    moreEntries: () => [{ id: "settings", text: i18n("Settings"), icon: "configure" }]
    onMoreTriggered: id => …
    onActivated: i => win.currentIndex = i
    onCloseRequested: i => win.closeTab(i)
    onNewRequested: win.newTab()
    onMoveRequested: (from, to) => win.moveTab(from, to)
    onTabMenuRequested: (i, item, x, y) => tabMenu.popup(item, x, y, entries)
}
```

| Property | Default | What for |
|---|---|---|
| `minTabWidth`, `maxTabWidth` | 4, 13 grid units | How far tabs shrink and grow; below the minimum the row scrolls (wheel: neighbour tab) with the current tab in view |
| `leadingSpace` | 3 small spacings | Space left of the first tab |
| `closable` | true | Close buttons, middle click closes |
| `animateClose` | false | The tab slides away before `closeRequested` (only when nothing asks first) |
| `detachable` | false | A tab dragged far above or below the strip sends `detachRequested(index)` |
| `newOnMiddleClick` | true | Middle click on the free space opens a new tab |
| `idleChipOpacity` | 0 | How visible the chip of inactive tabs is without hover |
| `outline` | false | The active tab outlined when the window is see-through |
| `showNewButton` | true | The + button |

Read-only for the app and its tests: `count`, `tabWidth`, `tabsRoom`,
`tabsOverflow`, `scrollX`, `dragIndex`, `dragOut`, `moreMenu`,
`windowButtons`; `tabAt(i)`, `openMoreMenu()`, `closeAnimated(i)`. Object
names: `tab-<i>`, `newTab`, `moreMenu`, `tabsContent`, `windowButtons`,
`closeTab`, `modifiedDot`. Keyboard: the arrow keys, Home and End move
between tabs, the menu key asks for the tab's menu.

### Drop-down boxes with icons

The `ReBreeze.Style` ComboBox shows its list as the shared `NativeMenu`.
ComboBox and SpinBox ignore the mouse wheel (`wheelEnabled: false`) so that
scrolling a page never changes a setting; set it to `true` to get it back.
`iconRole` names the role with each entry's icon – a theme icon's name or
a picture file (absolute path or `file://`). The list then shows the icons
(the chosen entry in bold instead of a round mark), and the box the icon
of the chosen entry. `ComboCard` does it by itself for entries with `icon`.

```qml
ComboBox { model: apps; textRole: "name"; valueRole: "id"; iconRole: "icon" }
ComboCard { model: [{ text: "Firefox", value: "firefox", icon: "firefox" }, …] }
```

### Style tokens

- **Text:** `text`, `subText`, `accent`, `accentText` (text on the accent), `negative`, `neutral`, `positive`, `dark`
- **Surfaces:** `window`, `content`, `card`, `cardHover`, `cardPressed`, `cardBorder`, `field`, `fieldBorder`, `separator`, `track`
- **Navigation and selection:** `navHover`, `navSelected`, `selected`, `selectedHover`, `selectedBorder`, `dropTarget`, `accentSoft`
- **Shapes and motion:** `radius`, `radiusSmall`, `radiusLarge`, `sidebarWidth`, `pillWidth`, `titleSize`, `navHeight`, `rowHeight`, `animDuration`, `fast`
- **Chips:** `chip`, `chipHover`, `chipBorder`
- **Glass:** `glass`, `blur`, `windowRadius`, `blurStrength`, `glassWindowOpacity`, `glassRaisedOpacity`, `glassContentOpacity`, `micaTint`, `windowBackground`, `raised`, `raisedSolid`, `surfaceBackground`
- **Helpers:** `alpha(colour, opacity)`, `luminance(colour)`, `glassy(colour, opacity)`

Labels of the shared types show plain text (no markup); a text from a
file, a network or another program is safe to pass in.

Spacing and icon sizes still come from `Kirigami.Units`.

An app may add its own layer on top (like `Look` in the file manager for
its see-through surfaces), but should build it from `Style`.

## C++: test switches only in the test build (`testhooks.h`)

`rebreeze-ui.cmake` defines the CMake option `REBREEZE_TEST_HOOKS` (default
OFF). With `-DREBREEZE_TEST_HOOKS=ON` – the test build of `tools/build.sh`,
`~/.cache/rebreeze/<app>-test-build` – every target of the app's folder,
the unit tests too, is compiled with `REBREEZE_TEST_HOOKS` defined. An app
reads its test switches only through `testhooks.h`:

```cpp
#include "testhooks.h"

int main(int argc, char **argv)
{
    // "<program> --has-test-hooks": 0 in a test build, 1 otherwise (tests/run.sh asks)
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    …
    const QString test = TEST_ENV("REBREEZE_MYAPP_TEST");   // always empty without the option
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;                                     // test-only classes and registrations
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.MyApp", 1, 0, "TestTools", &testTools);
#endif
```

`TEST_ENV` is a macro, so a normal build does not even contain the
variable's name (`strings <program> | grep REBREEZE_` shows no switch). Never
install a test build: `rebreeze_install` refuses one.

## C++: work that takes a while (`async.h`)

Programs, D-Bus calls and slow functions must not freeze the window.
`async.h` (comes along with `rebreeze_add_ui`) starts them and hands the
result later to a callback in the caller's thread. Each helper takes a
context object (usually `this`): once it is destroyed, the callback is
dropped and a program still running is killed. No framework, three
functions:

```cpp
#include "async.h"

// a program: exit code, output, errors, time limit (ms), optional input
Async::run(this, u"flatpak"_s, {u"ps"_s, u"--columns=application"_s}, [this](const Async::ProcessResult &r) {
    if (r.ok()) use(r.out);          // ok(): started, no time-out, exit code 0
    else if (r.timedOut) …;          // also: r.started, r.exitCode, r.err
}, 3000 /*, "input"_ba */);

// a D-Bus call (QDBusPendingCallWatcher underneath); -1: D-Bus's 25 s
Async::call(this, QDBusConnection::systemBus(), msg, [this](const Async::Reply &r) {
    if (r.ok) use(r.value<QStringList>());   // value<T>(i): argument i as T
    else report(r.error);                    // r.errorName: …NoReply on a time-out
}, 5000);
// a property: Async::propertyMessage(service, path, interface, name),
// read with r.value<QVariant>()

// a plain function in the thread pool, the result in the caller's thread
Async::onWorker(this, [path] { return QImage(path); }, [this](const QImage &img) { show(img); });
```

- Follow-up steps that need the answer go into the callback; nothing
  after the call may assume it is done.
- The function given to `onWorker` runs in another thread: it must only
  use what it was given by value, never the context object. It runs to
  its end even when the context object is gone; only the callback is
  dropped.
- Not worth it for quick local calls (well under 100 ms).

Tested in `tests/asynctest.cpp` (run with `tests/run.sh`): success,
failure, time limit and a context object destroyed before the answer, for
all three; the D-Bus part against a private peer-to-peer connection, no
session or system bus.
