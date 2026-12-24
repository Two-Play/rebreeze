/*
    Buttons and fields: the ReBreeze.Style controls (Qt Quick Controls as
    every ReBreeze app has them), AccentButton and the native menus.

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

    property string browser: "firefox"
    property string lastMenu: ""
    property int clicks: 0

    PageTitle {
        title: i18n("Buttons and fields")
        subtitle: i18n("Qt Quick Controls in the ReBreeze style: soft fills on hover, focus frames only for the keyboard")
    }

    Notice {
        type: "info"
        text: i18n("These are the plain QtQuick.Controls types. The style is chosen once in main.cpp: QQuickStyle::setStyle(\"ReBreeze.Style\").")
    }

    Sample {
        title: "AccentButton"
        description: i18n("The one button that matters on a page (Install, Update all, Restart): filled with the accent colour, its symbol and text in the colour readable on it. As tall as a normal button.")
        code: `AccentButton { text: i18n("Install"); icon.name: "download"; onClicked: … }`
        row: true
        AccentButton {
            objectName: "accentSample"
            text: i18n("Install")
            icon.name: "download"
            onClicked: page.clicks++
        }
        AccentButton { text: i18n("Update all") }
        AccentButton { text: i18n("Not now"); enabled: false }
        QQC2.Button { text: i18n("A normal button next to it") }
        QQC2.Label { text: i18n("Clicked %1 times", page.clicks); color: Style.subText }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "Button"
        description: i18n("Buttons fill softly on hover instead of an accent outline. highlighted marks the default button of a dialog.")
        code: `
            Button { text: i18n("Open"); icon.name: "document-open" }
            Button { text: i18n("Save"); highlighted: true }`
        row: true
        QQC2.Button { text: i18n("Open"); icon.name: "document-open" }
        QQC2.Button { text: i18n("Save"); icon.name: "document-save"; highlighted: true }
        QQC2.Button { text: i18n("Toggle"); checkable: true }
        QQC2.Button { text: i18n("Off"); enabled: false }
        QQC2.Button { icon.name: "configure"; Accessible.name: i18n("Settings") }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "ToolButton"
        description: i18n("Flat buttons for toolbars and the title bar; the soft fill shows on hover and while checked.")
        code: `ToolButton { icon.name: "window-pin"; checkable: true }`
        row: true
        QQC2.ToolButton { icon.name: "go-previous"; Accessible.name: i18n("Back") }
        QQC2.ToolButton { icon.name: "go-next"; Accessible.name: i18n("Forward") }
        QQC2.ToolButton { icon.name: "view-refresh"; Accessible.name: i18n("Reload") }
        QQC2.ToolButton { icon.name: "window-pin"; checkable: true; checked: true; Accessible.name: i18n("Pin") }
        QQC2.ToolButton { text: i18n("With text"); icon.name: "list-add" }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "BarButton"
        description: i18n("A flat button of a tool or command bar, as in Files, Image Viewer and 3D Viewer: only the icon, with the name and the key in the tool tip, or icon and text, optionally with a menu arrow. The selection colour while pressed or checked, an accent frame for the keyboard.")
        code: `
            BarButton { icon.name: "zoom-in"; text: i18n("Zoom in"); shortcut: "Ctrl++"; onClicked: … }
            BarButton { icon.name: "view-sort"; text: i18n("Sort"); showText: true; showArrow: true }`
        row: true
        BarButton { objectName: "barButtonSample"; icon.name: "go-previous"; text: i18n("Back"); shortcut: "Alt+Left" }
        BarButton { icon.name: "go-next"; text: i18n("Forward"); shortcut: "Alt+Right"; enabled: false }
        BarButton { icon.name: "zoom-in"; text: i18n("Zoom in"); shortcut: "Ctrl++" }
        BarButton { icon.name: "view-list-details"; text: i18n("Details"); checkable: true; checked: true }
        BarButton { icon.name: "list-add"; text: i18n("New"); showText: true; showArrow: true }
        BarButton { icon.name: "view-sort"; text: i18n("Sort"); showText: true }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "TextField"
        description: i18n("Text fields and text areas with the ReBreeze field frame.")
        code: `
            TextField { placeholderText: i18n("Name") }
            TextArea { placeholderText: i18n("A longer text") }`
        QQC2.TextField {
            placeholderText: i18n("Name")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        }
        QQC2.TextField {
            text: i18n("Cannot be changed")
            enabled: false
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        }
        QQC2.TextArea {
            placeholderText: i18n("A longer text over several lines")
            wrapMode: TextEdit.Wrap
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 4
        }
    }

    Sample {
        title: "ComboBox"
        description: i18n("A drop-down box whose list is a native menu (like every context menu), with the chosen entry placed over the box. iconRole puts an icon in front of every entry and in the box – a theme icon's name or a picture file.")
        code: `
            ComboBox {
                model: [{ id: "firefox", name: "Firefox", icon: "firefox" }, …]
                textRole: "name"; valueRole: "id"
                iconRole: "icon"                  // icons in the list and the box
            }`
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.ComboBox {
                objectName: "iconCombo"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                model: [{ id: "firefox", name: "Firefox", icon: "firefox" },
                        { id: "editor", name: i18n("Text editor"), icon: "accessories-text-editor" },
                        { id: "konqueror", name: "Konqueror", icon: "konqueror" },
                        { id: "files", name: i18n("Files"), icon: "system-file-manager" },
                        { id: "terminal", name: i18n("Terminal"), icon: "utilities-terminal" }]
                textRole: "name"
                valueRole: "id"
                iconRole: "icon"
                currentIndex: model.findIndex(a => a.id === page.browser)
                onActivated: index => page.browser = model[index].id
            }
            QQC2.Label { text: i18n("With icons"); color: Style.subText }
        }
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.ComboBox {
                objectName: "plainCombo"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                model: [i18n("Small"), i18n("Medium"), i18n("Large")]
                currentIndex: 1
            }
            QQC2.Label { text: i18n("Without: round marks"); color: Style.subText }
        }
    }

    Sample {
        title: "Slider"
        description: i18n("Sliders with the ReBreeze handle; put a WheelGuard inside on scrolling pages.")
        code: `Slider { from: 0; to: 100; WheelGuard {} }`
        QQC2.Slider { from: 0; to: 100; value: 40; Layout.preferredWidth: Kirigami.Units.gridUnit * 16; WheelGuard {} }
        QQC2.Slider { from: 0; to: 10; stepSize: 1; snapMode: QQC2.Slider.SnapAlways; value: 3; Layout.preferredWidth: Kirigami.Units.gridUnit * 16; WheelGuard {} }
        RowLayout {
            spacing: Kirigami.Units.gridUnit
            QQC2.Switch { text: i18n("Switch"); checked: true }
            QQC2.CheckBox { text: i18n("Check box"); checked: true }
            QQC2.RadioButton { text: i18n("Radio button"); checked: true }
            QQC2.SpinBox { from: 0; to: 99; value: 7 }
        }
    }

    Sample {
        title: "NativeMenu"
        description: i18n("Context and button menus as real menus: they may reach past the window, KWin places them, and they look the same in every app – round corners, roomy entries, accent marks, blur when the window is see-through. Entries: icon, check mark, radio group, shortcut hint, submenu, a row of large symbols.")
        code: `
            NativeMenu { id: menu; onTriggered: id => … }
            MouseArea {
                acceptedButtons: Qt.RightButton
                onClicked: menu.popupAtCursor(this, [
                    { iconRow: [{ id: "cut", icon: "edit-cut", text: i18n("Cut") }, …] },
                    { id: "open", text: i18n("Open"), icon: "document-open", bold: true },
                    { id: "hidden", text: i18n("Hidden files"), checkable: true, checked: false },
                    { separator: true },
                    { text: i18n("Sort by"), items: [{ id: "name", text: i18n("Name"), radio: "sort", checked: true }, …] }
                ])
            }
            ToolButton { onClicked: menu.toggle(this, 0, height, entries) }   // a button's menu`
        row: true
        Rectangle {
            id: menuArea
            objectName: "menuArea"
            implicitWidth: Kirigami.Units.gridUnit * 16
            implicitHeight: Kirigami.Units.gridUnit * 5
            radius: Style.radius
            color: Style.card
            border.color: Style.cardBorder
            QQC2.Label {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: i18n("Right-click here")
                color: Style.subText
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: page.showContextMenu(true)
            }
        }
        QQC2.Button {
            id: menuButton
            objectName: "menuButton"
            text: i18n("Menu")
            icon.name: "application-menu"
            onClicked: menu.toggle(menuButton, 0, menuButton.height, [
                { id: "new", text: i18n("New window"), icon: "window-new", shortcut: "Ctrl+N" },
                { id: "settings", text: i18n("Settings"), icon: "configure" },
                { separator: true },
                { id: "quit", text: i18n("Quit"), icon: "application-exit", shortcut: "Ctrl+Q" }
            ])
        }
        QQC2.Label {
            text: page.lastMenu === "" ? i18n("Nothing chosen yet") : i18n("Chosen: %1", page.lastMenu)
            color: Style.subText
        }
        Item { Layout.fillWidth: true }
    }

    // the entries of the context menu sample (also for the test)
    readonly property var contextEntries: [
        { iconRow: [{ id: "cut", icon: "edit-cut", text: i18n("Cut") },
                    { id: "copy", icon: "edit-copy", text: i18n("Copy") },
                    { id: "rename", icon: "edit-rename", text: i18n("Rename") },
                    { id: "delete", icon: "edit-delete", text: i18n("Delete") }] },
        { id: "open", text: i18n("Open"), icon: "document-open", bold: true },
        { id: "openWith", text: i18n("Open with"), icon: "system-run", items: [
            { id: "with-firefox", text: "Firefox", icon: "firefox" },
            { id: "with-files", text: i18n("Files"), icon: "system-file-manager" }] },
        { id: "hidden", text: i18n("Show hidden files"), checkable: true, checked: false },
        { separator: true },
        { text: i18n("Sort by"), icon: "view-sort", items: [
            { id: "sort-name", text: i18n("Name"), radio: "sort", checked: true },
            { id: "sort-date", text: i18n("Date"), radio: "sort" },
            { id: "sort-size", text: i18n("Size"), radio: "sort" }] },
        { id: "properties", text: i18n("Properties"), icon: "document-properties", shortcut: "Alt+Return" },
        { id: "never", text: i18n("Not possible here"), enabled: false }
    ]
    function showContextMenu(atCursor) {
        if (atCursor) menu.popupAtCursor(menuArea, contextEntries);
        else menu.popup(menuArea, Kirigami.Units.gridUnit, Kirigami.Units.gridUnit, contextEntries);
    }
    // the menu used by the samples (tests)
    readonly property alias menu: menu
    NativeMenu {
        id: menu
        onTriggered: id => page.lastMenu = id
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
