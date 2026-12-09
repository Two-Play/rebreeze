# ReBreeze.Ui

The building blocks every ReBreeze app shares, so settings, task manager,
file manager and store look like one family. Built on Qt Quick Controls and
Kirigami's units and colours, but with its own Windows-11-like surfaces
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

### Drop-down boxes with icons

The `ReBreeze.Style` ComboBox shows its list as the shared `NativeMenu`.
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
- **Helpers:** `alpha(colour, opacity)`, `navIcon(id)`

Spacing and icon sizes still come from `Kirigami.Units`.

An app may add its own layer on top (like `Look` in the file manager for
its see-through surfaces), but should build it from `Style`.
