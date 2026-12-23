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
