/*
    Global themes of the "Themes" page: a grid of their pictures. A click
    asks which parts of the theme to use (colours, application style,
    window frame and its size and buttons, icons, Plasma style, pointer,
    fonts, task switcher, start screen, and the desktop layout), as KDE's
    global theme module does. With full on (its own level) themes of the
    user can be removed and the current look saved as a new theme.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    property bool full: false
    signal openLevel()
    signal openPage(string id)
    // for tests: the apply dialog
    readonly property alias applyDialog: applyDialog

    spacing: 4
    Layout.fillWidth: true

    readonly property var themes: { LookThemes.revision; return LookThemes.globalThemes(); }
    readonly property string current: { Sys.revision; LookThemes.revision; return Sys.read("kdeglobals", "KDE", "LookAndFeelPackage", ""); }
    readonly property var partNames: ({
        colors: i18n("Colours"), widgetStyle: i18n("Application style"), decoration: i18n("Window frame"),
        borderSize: i18n("Window frame size"), titlebarLayout: i18n("Title bar buttons"), icons: i18n("Icons"),
        plasmaTheme: i18n("Plasma style"), cursors: i18n("Pointer"), fonts: i18n("Fonts"),
        windowSwitcher: i18n("Task switcher"), splash: i18n("Start screen"), layout: i18n("Desktop layout: panels, widgets and window placement")
    })

    QQC2.Label {
        text: i18n("A global theme changes colours, icons, pointer, window style and more in one go. You choose which parts to use.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    GridLayout {
        objectName: "globalGrid"
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: root.themes
            delegate: PreviewTile {
                id: tile
                required property var modelData
                implicitHeight: Kirigami.Units.gridUnit * 8
                name: modelData.name
                current: modelData.id === root.current
                onClicked: applyDialog.ask(modelData)
                QQC2.ToolTip.text: modelData.description
                QQC2.ToolTip.visible: hovered && modelData.description !== ""
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                Image {
                    anchors.fill: parent
                    source: tile.modelData.preview ? Nav.fileUrl(tile.modelData.preview) : ""
                    sourceSize.width: 360
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                QQC2.RoundButton {
                    visible: root.full && tile.modelData.removable && !tile.current && (tile.hovered || tile.visualFocus || tile.activeFocus || hovered || activeFocus)
                    anchors.top: parent.top
                    anchors.right: parent.right
                    icon.name: "edit-delete"
                    width: Kirigami.Units.gridUnit * 1.5; height: width
                    onClicked: { removeDialog.theme = tile.modelData; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SettingCard {
        visible: !root.full
        objectName: "globalEntry"
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "games-config-theme"
        title: i18n("More global theme settings")
        subtitle: i18n("Install, remove, save your current look as a theme")
        onClicked: root.openLevel()
    }
    ColumnLayout {
        visible: root.full
        spacing: 4
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        SettingCard {
            iconName: "document-save"
            title: i18n("Save the current look as a theme")
            subtitle: i18n("Colours, styles, icons, pointer, fonts and the panel layout")
            onClicked: saveDialog.open()
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Install from a file")
            subtitle: i18n("A global theme archive")
            onClicked: installDialog.open()
        }
        SettingCard {
            iconName: "weather-clear-night"
            title: i18n("Light by day, dark at night")
            subtitle: i18n("Switch between a light and a dark global theme by itself")
            onClicked: root.openPage("@daynight")
        }
        Notice { id: message; visible: text !== ""; text: "" }
    }

    // ---- Apply: which parts ------------------------------------------------
    FormDialog {
        id: applyDialog
        property var theme: null
        property var chosen: []
        function ask(theme) {
            applyDialog.theme = theme;
            // everything but the desktop layout, which would replace the panels
            chosen = theme.parts.filter(p => p !== "layout");
            open();
        }
        function toggle(part, on) {
            const list = chosen.filter(p => p !== part);
            if (on) list.push(part);
            chosen = list;
        }
        title: theme ? i18n("Use “%1”", theme.name) : ""
        acceptText: i18n("Apply")
        acceptEnabled: chosen.length > 0
        onAccepted: { LookThemes.applyGlobalTheme(theme.id, chosen); Sys.touch(); }
        QQC2.Label {
            text: applyDialog.theme && applyDialog.theme.parts.length > 0 ? i18n("Use these parts of the theme:")
                                                                         : i18n("This theme contains nothing that could be applied.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Repeater {
            model: applyDialog.theme ? applyDialog.theme.parts : []
            delegate: QQC2.CheckBox {
                required property string modelData
                text: root.partNames[modelData] || modelData
                checked: applyDialog.chosen.indexOf(modelData) >= 0
                onToggled: applyDialog.toggle(modelData, checked)
            }
        }
        Notice {
            visible: applyDialog.chosen.indexOf("layout") >= 0
            type: "warning"
            text: i18n("The desktop layout replaces your panels, desktops and widgets with those of the theme.")
        }
    }
    FormDialog {
        id: removeDialog
        property var theme: null
        title: i18n("Remove global theme")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: LookThemes.removePackage(theme.id, "Plasma/LookAndFeel")
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.theme ? i18n("“%1” is deleted for good.", removeDialog.theme.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
    FormDialog {
        id: saveDialog
        property string preview: ""
        title: i18n("Save the current look")
        acceptText: i18n("Save")
        acceptEnabled: saveName.text.trim() !== ""
        onAccepted: {
            const err = LookThemes.saveCurrentTheme(saveName.text.trim(), preview);
            message.type = err === "" ? "positive" : "error";
            message.text = err === "" ? i18n("The theme was saved.")
                         : err === "exists" ? i18n("A theme with this name already exists.") : i18n("The theme could not be saved.");
        }
        QQC2.TextField { id: saveName; placeholderText: i18n("Name"); Layout.fillWidth: true; Accessible.name: i18n("Name") }
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                text: saveDialog.preview === "" ? i18n("No preview picture") : saveDialog.preview.split("/").pop()
                elide: Text.ElideMiddle
                color: Style.subText
                Layout.fillWidth: true
            }
            QQC2.Button { text: i18n("Picture…"); onClicked: previewPicker.open() }
        }
    }
    FileDialog {
        id: previewPicker
        title: i18n("Choose a preview picture")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Pictures (*.png *.jpg *.jpeg *.webp)")]
        onAccepted: saveDialog.preview = Nav.localPath(selectedFile)
    }
    FileDialog {
        id: installDialog
        title: i18n("Install a global theme")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Theme archives (*.tar.gz *.tgz *.tar.bz2 *.tar.xz *.zip)")]
        onAccepted: {
            const err = LookThemes.installPackage(String(selectedFile), "Plasma/LookAndFeel");
            message.type = err === "" ? "positive" : "error";
            message.text = err === "" ? i18n("The theme was installed.") : i18n("The theme could not be installed: %1", err);
        }
    }
}
