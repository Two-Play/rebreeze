/*
    Start page: what ReBreeze.Ui is, how an app uses it, and a tile for
    every group of building blocks.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Gallery
import ReBreeze.Ui
import ReBreeze.Ui.Native

ScrollPage {
    id: page
    signal openPage(string id, string sample)

    PageTitle {
        title: i18n("ReBreeze UI")
        subtitle: i18n("The building blocks every ReBreeze app shares, so they look like one family")
        AccentButton {
            objectName: "startButton"
            text: i18n("Start with cards")
            icon.name: "go-next"
            onClicked: page.openPage("cards", "")
        }
    }

    Notice {
        type: "info"
        title: i18n("Everything here is live")
        text: i18n("Each sample uses the real building block. Change the colour scheme at the bottom left to see it in light and dark; the code below each sample is what an app writes.")
    }

    SectionLabel { text: i18n("Groups") }
    GridLayout {
        Layout.fillWidth: true
        columns: page.columnWidth > Kirigami.Units.gridUnit * 34 ? 2 : 1
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2
        Repeater {
            model: QQC2.ApplicationWindow.window ? QQC2.ApplicationWindow.window.pages.filter(p => p.id !== "home") : []
            delegate: Tile {
                required property var modelData
                objectName: "group-" + modelData.id
                name: modelData.name
                detail: modelData.summary
                iconName: modelData.icon
                maskIcon: true
                Layout.fillWidth: true
                onClicked: page.openPage(modelData.id, "")
            }
        }
    }

    SectionLabel { text: i18n("Use it in an app") }
    Card {
        QQC2.Label {
            text: i18n("Add the library to the app's CMakeLists.txt, select the style in main.cpp and import it in QML. No registration in C++ is needed.")
            wrapMode: Text.Wrap
            color: Style.text
            Layout.fillWidth: true
        }
        CodeView {
            open: true
            Layout.fillWidth: true
            code: `
                # CMakeLists.txt
                include(\${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
                rebreeze_add_ui(my-app)

                // main.cpp (a QApplication: the menus are real QMenus)
                QQuickStyle::setStyle(u"ReBreeze.Style"_s);

                // Main.qml
                import ReBreeze.Ui
                ApplicationWindow {
                    id: win
                    color: Style.windowBackground
                    WindowGlass { window: win }
                }`
        }
    }

    SectionLabel { text: i18n("About this window") }
    Card {
        InfoRow { label: i18n("Building blocks"); value: String(QQC2.ApplicationWindow.window ? QQC2.ApplicationWindow.window.catalog.length : 0) }
        InfoRow { label: i18n("Colours"); value: Style.dark ? i18n("Dark") : i18n("Light") }
        InfoRow { label: i18n("Colour scheme"); value: Gallery.scheme === "" ? i18n("The system's") : Gallery.scheme }
        InfoRow { label: i18n("Accent"); value: String(Style.accent) + (Palette.valid ? "" : i18n(" (from the selection colour)")) }
        InfoRow { label: i18n("See-through"); value: Style.glass ? (Style.blur ? i18n("On, with blur") : i18n("On")) : i18n("Off") }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
