/*
    Pages and glass: the frame of a ReBreeze window – the content surface,
    scrolling pages, titles that stay pinned, and the see-through look.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Ui.Native

ScrollPage {
    id: page

    PageTitle {
        objectName: "surfacesTitle"
        title: i18n("Pages and glass")
        subtitle: i18n("Scroll down: this title stays at the top in a smaller size (PinnedHeader)")
        QQC2.Button { text: i18n("A button"); icon.name: "configure" }
    }

    Sample {
        title: "ContentSurface"
        description: i18n("The surface right of the navigation that holds the pages, rounded only in the top-left corner, towards the window. Put it in a RowLayout next to the navigation; this window is built that way.")
        code: `
            RowLayout {
                ColumnLayout { Layout.preferredWidth: Style.sidebarWidth; NavItem { … } }
                ContentSurface { Loader { anchors.fill: parent; … } }
            }`
        // a small window: navigation and surface
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Kirigami.Units.gridUnit * 10
            radius: Style.radius
            color: Style.window
            border.color: Style.cardBorder
            clip: true
            RowLayout {
                anchors.fill: parent
                anchors.topMargin: Kirigami.Units.largeSpacing
                spacing: 0
                ColumnLayout {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    Layout.fillHeight: true
                    spacing: 2
                    NavItem { text: i18n("Home"); iconName: "go-home"; selected: true }
                    NavItem { text: i18n("Settings"); iconName: "configure" }
                    Item { Layout.fillHeight: true }
                }
                ContentSurface {
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.gridUnit
                        spacing: Kirigami.Units.smallSpacing * 2
                        Kirigami.Heading { text: i18n("Home"); level: 2 }
                        SettingCard { title: i18n("A card on the surface"); iconName: "view-list-details" }
                        Item { Layout.fillHeight: true }
                    }
                }
            }
        }
    }

    Sample {
        title: "ScrollPage"
        description: i18n("A page that scrolls as a whole, its content in a centred column with a maximum width, so lines stay readable on wide windows. Every page of this gallery is one.")
        code: `
            ScrollPage {
                PageTitle { title: i18n("Sound") }
                SectionLabel { text: i18n("Output") }
                SliderCard { … }
            }`
        InfoRow { label: "maximumWidth"; value: Math.round(page.maximumWidth) + " px" }
        InfoRow { label: "columnWidth"; value: Math.round(page.columnWidth) + " px" }
        InfoRow { label: "columnSpacing"; value: page.columnSpacing + " px" }
    }

    Sample {
        title: "PageTitle"
        description: i18n("The large title of a page with a short line below and room for buttons on the right. In a ScrollPage it stays pinned at the top once scrolled away; pinned: false turns that off.")
        code: `
            PageTitle {
                title: i18n("Default apps"); subtitle: i18n("…")
                Button { text: i18n("Reset") }
            }`
        PageTitle {
            title: i18n("Default apps")
            subtitle: i18n("Which app opens links, mails and files")
            pinned: false
            Layout.topMargin: 0
            Layout.bottomMargin: 0
            QQC2.Button { text: i18n("Reset"); icon.name: "edit-reset" }
        }
    }

    Sample {
        title: "PinnedHeader"
        description: i18n("The bar that stays at the top of a scrolling page once its title has scrolled away. With glass on, the page scrolling under it is really blurred. ScrollPage shows one by itself; other scrolling views put it in themselves.")
        code: `
            ScrollView {
                id: view
                PinnedHeader { view: view; shown: view.contentItem.contentY > titleBottom; Label { … } }
            }`
        QQC2.ScrollView {
            id: mini
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 9
            contentWidth: availableWidth
            clip: true
            PinnedHeader {
                view: mini
                leftMargin: Kirigami.Units.gridUnit
                shown: mini.contentItem.contentY > miniTitle.height
                Kirigami.Heading { text: i18n("A list"); level: 3; Layout.fillWidth: true }
            }
            ColumnLayout {
                width: mini.availableWidth - Kirigami.Units.gridUnit * 2
                x: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Heading { id: miniTitle; text: i18n("A list"); level: 1; Layout.topMargin: Kirigami.Units.largeSpacing }
                QQC2.Label { text: i18n("Scroll in this box"); color: Style.subText }
                Repeater {
                    model: 12
                    delegate: SettingCard {
                        required property int index
                        title: i18n("Row %1", index + 1)
                        iconName: "view-list-details"
                    }
                }
            }
        }
    }

    Sample {
        title: "WindowGlass"
        description: i18n("Makes a window take part in the see-through look (Mica): while the shared setting is on, the window shows the wallpaper under it, strongly blurred and tinted. Colour the window with Style.windowBackground and its surfaces with the glass tokens.")
        code: `
            ApplicationWindow {
                id: win
                color: Style.windowBackground
                WindowGlass { window: win }
            }`
        Swatches {
            Swatch { name: "windowBackground"; color: Style.windowBackground }
            Swatch { name: "surfaceBackground"; color: Style.surfaceBackground }
            Swatch { name: "raised"; color: Style.raised }
            Swatch { name: "raisedSolid"; color: Style.raisedSolid }
        }
    }

    // stands in for the window in the title bar samples: the buttons do nothing
    QtObject {
        id: fakeWindow
        property string title: i18n("Sample window")
        property bool maximized: false
        function toggleMaximized() { maximized = !maximized; }
        function showMinimized() {}
        function close() {}
        function startSystemMove() {}
    }

    Sample {
        title: "TitleBar"
        description: i18n("The app's own title bar, when the user chose it in the settings: the app's icon and the window title, own content in between, the window buttons on the right. Dragging moves the window, a double click maximizes it. The window needs maximized and toggleMaximized().")
        code: `
            TitleBar { window: win; visible: win.ownFrame; Layout.fillWidth: true }
            TitleBar { window: win; iconSource: "accessories-calculator"; QQC2.ToolButton { … } }`
        TitleBar {
            objectName: "titleBarSample"
            window: fakeWindow
            Layout.fillWidth: true
        }
    }

    Sample {
        title: "WindowButtons"
        description: i18n("Only the window buttons, for title bars of their own (the tab strip of Files, Text Editor and Terminal uses them): wide and flat, close turns red.")
        code: `WindowButtons { window: win; height: parent.height; anchors.right: parent.right }`
        row: true
        Item { Layout.fillWidth: true }
        WindowButtons {
            window: fakeWindow
            height: Kirigami.Units.gridUnit * 2
        }
    }

    Sample {
        title: "Glass"
        description: i18n("ReBreeze.Ui.Native: the shared see-through setting, the same for every ReBreeze app and read live. It is changed in the Settings app; the gallery only shows it.")
        code: `
            import ReBreeze.Ui.Native
            visible: Glass.active          // or Style.glass, Style.blur`
        InfoRow { label: "Glass.available"; value: String(Glass.available) }
        InfoRow { label: "Glass.transparency"; value: String(Glass.transparency) }
        InfoRow { label: "Glass.blur"; value: String(Glass.blur) }
        InfoRow { label: "Glass.blurStrength"; value: String(Glass.blurStrength) }
        InfoRow { label: "Glass.active"; value: String(Glass.active) }
        InfoRow { label: "Glass.rounded"; value: String(Glass.rounded) }
        InfoRow { label: "Glass.cornerRadius"; value: String(Glass.cornerRadius) }
    }

    component Swatches: GridLayout {
        Layout.fillWidth: true
        columns: page.columnWidth > Kirigami.Units.gridUnit * 34 ? 2 : 1
        columnSpacing: Kirigami.Units.gridUnit
        rowSpacing: Kirigami.Units.smallSpacing * 2
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
