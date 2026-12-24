/*
    The gallery window: the navigation on the left (one entry per group of
    building blocks, a search over all of them, the colour scheme to look
    at them in), the page on the content surface on the right – the same
    frame as the settings app, built only from ReBreeze.Ui.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 40
    minimumHeight: Kirigami.Units.gridUnit * 26
    visible: true
    title: i18n("UI Gallery")
    color: Style.windowBackground
    WindowGlass { window: win }

    // the page shown, one of pages[].id
    property string page: "home"
    // the loaded page (tests)
    readonly property alias pageItem: pageLoader.item
    // a sample to scroll to once the page is there
    property string pendingSample: ""

    readonly property var pages: [
        { id: "home", name: i18n("Home"), icon: "go-home", file: "HomePage.qml",
          summary: i18n("What the library is and how to use it") },
        { id: "style", name: i18n("Colours and sizes"), icon: "color-management", file: "StylePage.qml",
          summary: i18n("The Style tokens: colours, surfaces, radii, motion") },
        { id: "navigation", name: i18n("Navigation"), icon: "sidebar-expand-left", file: "NavigationPage.qml",
          summary: i18n("Sidebar header, entries, tabs, search, chevrons") },
        { id: "cards", name: i18n("Setting cards"), icon: "configure", file: "CardsPage.qml",
          summary: i18n("Rows with a switch, a list, a slider, a field …") },
        { id: "content", name: i18n("Tiles and facts"), icon: "view-grid", file: "ContentPage.qml",
          summary: i18n("Cards, tiles, previews, facts, usage bars") },
        { id: "controls", name: i18n("Buttons and fields"), icon: "input-mouse", file: "ControlsPage.qml",
          summary: i18n("The ReBreeze.Style controls and the native menus") },
        { id: "messages", name: i18n("Messages and dialogs"), icon: "dialog-messages", file: "MessagesPage.qml",
          summary: i18n("Notices on a page, forms and questions in dialogs") },
        { id: "surfaces", name: i18n("Pages and glass"), icon: "window", file: "SurfacesPage.qml",
          summary: i18n("Content surface, scrolling pages, pinned titles, Mica") }
    ]

    // every building block and where it is shown (the search)
    readonly property var catalog: [
        { name: "Style", page: "style", what: i18n("Colours, radii, sizes and durations") },
        { name: "SidebarHeader", page: "navigation", what: i18n("Top of the navigation") },
        { name: "NavItem", page: "navigation", what: i18n("Navigation entry with the accent pill") },
        { name: "NavHighlight", page: "navigation", what: i18n("Background of an own navigation entry") },
        { name: "SearchField", page: "navigation", what: i18n("Search field; Escape clears it") },
        { name: "PillTabs", page: "navigation", what: i18n("Pages of a window as sliding tabs") },
        { name: "TabStrip", page: "navigation", what: i18n("Tabs of a window with several pages") },
        { name: "Chevron", page: "navigation", what: i18n("Arrow for things that open or lead on") },
        { name: "SettingCard", page: "cards", what: i18n("Row with icon, title and a control") },
        { name: "SwitchCard", page: "cards", what: i18n("Card with a switch") },
        { name: "ComboCard", page: "cards", what: i18n("Card with a drop-down list") },
        { name: "SliderCard", page: "cards", what: i18n("Card with a slider") },
        { name: "SpinCard", page: "cards", what: i18n("Card with a number field") },
        { name: "TextCard", page: "cards", what: i18n("Card with a text field") },
        { name: "ColorCard", page: "cards", what: i18n("Card with a colour swatch") },
        { name: "PathCard", page: "cards", what: i18n("Card with a folder or file") },
        { name: "RadioCard", page: "cards", what: i18n("A choice with explanations") },
        { name: "ExpanderCard", page: "cards", what: i18n("Card that opens downwards") },
        { name: "WheelGuard", page: "cards", what: i18n("Wheel scrolls the page, not the slider") },
        { name: "SectionLabel", page: "cards", what: i18n("Title above a group of cards") },
        { name: "Card", page: "content", what: i18n("Plain card for own content") },
        { name: "CardBackground", page: "content", what: i18n("Card look for own controls") },
        { name: "InfoRow", page: "content", what: i18n("Label and value in a row") },
        { name: "UsageBar", page: "content", what: i18n("How full something is") },
        { name: "Tile", page: "content", what: i18n("Tile with icon, name and detail") },
        { name: "PreviewTile", page: "content", what: i18n("Tile with a picture on top") },
        { name: "AccentButton", page: "controls", what: i18n("The one button that matters") },
        { name: "Button", page: "controls", what: i18n("ReBreeze.Style buttons") },
        { name: "ToolButton", page: "controls", what: i18n("Flat buttons with a soft hover") },
        { name: "BarButton", page: "controls", what: i18n("Flat button of a tool or command bar") },
        { name: "TextField", page: "controls", what: i18n("Text fields and text areas") },
        { name: "ComboBox", page: "controls", what: i18n("Drop-down box with a native list") },
        { name: "Slider", page: "controls", what: i18n("Sliders") },
        { name: "NativeMenu", page: "controls", what: i18n("Context and button menus") },
        { name: "Notice", page: "messages", what: i18n("Information, warning, error") },
        { name: "FormDialog", page: "messages", what: i18n("Dialog for a small form") },
        { name: "ConfirmDialog", page: "messages", what: i18n("Asks before something happens") },
        { name: "ContentSurface", page: "surfaces", what: i18n("The rounded page surface") },
        { name: "ScrollPage", page: "surfaces", what: i18n("Scrolling page with a centred column") },
        { name: "PageTitle", page: "surfaces", what: i18n("Large page title with buttons") },
        { name: "PinnedHeader", page: "surfaces", what: i18n("Title bar that stays while scrolling") },
        { name: "WindowGlass", page: "surfaces", what: i18n("See-through window (Mica)") },
        { name: "TitleBar", page: "surfaces", what: i18n("The app's own title bar") },
        { name: "WindowButtons", page: "surfaces", what: i18n("Minimize, maximize and close") },
        { name: "Glass", page: "surfaces", what: i18n("The shared see-through setting") },
        { name: "Palette", page: "style", what: i18n("The accent colour of the scheme") },
        { name: "Icons", page: "style", what: i18n("Single-colour or colourful icons") }
    ]

    function pageInfo(id) {
        return pages.find(p => p.id === id) || pages[0];
    }
    // shows a page, and on it the sample of one building block
    function open(pageId, sample) {
        pendingSample = sample || "";
        if (page === pageId) scrollToSample();
        else page = pageId;
    }
    function findSample(item, name) {
        if (!item) return null;
        if (item.objectName === "sample-" + name) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = findSample(item.children[i], name);
            if (f) return f;
        }
        return null;
    }
    function scrollToSample() {
        const name = pendingSample;
        pendingSample = "";
        const p = pageLoader.item;
        if (name === "" || !p || !p.contentItem) return;
        const s = findSample(p.contentItem, name);
        if (!s) return;
        const f = p.contentItem;
        const y = s.mapToItem(f.contentItem, 0, 0).y - Kirigami.Units.gridUnit * 4;
        f.contentY = Math.max(0, Math.min(y, f.contentHeight - f.height));
        s.flash();
    }

    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: sidebar.focusSearch()
    }
    Shortcut {
        sequences: [StandardKey.Close]
        onActivated: win.close()
    }
    Repeater {
        model: win.pages
        delegate: Item {
            required property var modelData
            required property int index
            Shortcut {
                sequence: "Ctrl+" + (index + 1)
                onActivated: win.open(modelData.id)
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            pages: win.pages
            catalog: win.catalog
            current: win.page
            // a layout fills the width by itself: kept to the navigation's width
            Layout.fillWidth: false
            Layout.preferredWidth: Style.sidebarWidth
            Layout.maximumWidth: Style.sidebarWidth
            Layout.fillHeight: true
            onPageClicked: id => win.open(id)
            onSampleClicked: (id, name) => win.open(id, name)
        }

        ContentSurface {
            Layout.topMargin: Kirigami.Units.smallSpacing

            Loader {
                id: pageLoader
                objectName: "pageLoader"
                anchors.fill: parent
                clip: true
                source: Qt.resolvedUrl(win.pageInfo(win.page).file)

                transform: Translate { id: shift }
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                onLoaded: {
                    if (item.openPage !== undefined) item.openPage.connect(win.open);
                    shift.y = Kirigami.Units.gridUnit;
                    enter.restart();
                    // after the page has laid itself out
                    if (win.pendingSample !== "") scrollLater.restart();
                }
                Timer {
                    id: scrollLater
                    interval: 60
                    onTriggered: win.scrollToSample()
                }
            }
        }
    }
}
