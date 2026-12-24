/*
    Plasma styles (the look of panels, the start menu and pop-ups) as a
    grid, each with a pop-up background drawn from the style's own
    picture. A click applies one with plasma-apply-desktoptheme; styles
    can be filtered, installed from a file and removed, like in KDE's
    Plasma style module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ksvg as KSvg
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    spacing: 4
    Layout.fillWidth: true

    readonly property var styles: { LookThemes.revision; return LookThemes.plasmaStyles(); }
    readonly property string current: { Sys.revision; LookThemes.revision; return Sys.read("plasmarc", "Theme", "name", "default"); }
    property string filter: "all"
    function apply(id) {
        if (LookThemes.dryRun) { Sys.write("plasmarc", "Theme", "name", id); return; }
        Sys.start("plasma-apply-desktoptheme", [id]);
        later.restart();
    }
    Timer { id: later; interval: 1500; onTriggered: Sys.touch() }
    // a picture of the style, .svgz or .svg
    function svg(style, name) {
        const base = style.path + "/" + name;
        return Sys.exists(base + ".svgz") ? base + ".svgz" : (Sys.exists(base + ".svg") ? base + ".svg" : "");
    }

    ComboCard {
        iconName: "view-filter"
        title: i18n("Show")
        model: [
            { value: "all", text: i18n("All styles") },
            { value: "light", text: i18n("Light styles") },
            { value: "dark", text: i18n("Dark styles") },
            { value: "follows", text: i18n("Follow the colour scheme") }
        ]
        value: root.filter
        onActivated: v => root.filter = v
    }
    GridLayout {
        objectName: "plasmaGrid"
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Repeater {
            model: root.styles.filter(s => root.filter === "all" || (root.filter === "follows" ? s.followsColors
                                           : !s.followsColors && s.dark === (root.filter === "dark")))
            delegate: PreviewTile {
                id: tile
                required property var modelData
                readonly property string frameImage: root.svg(modelData, "widgets/background")
                implicitHeight: Kirigami.Units.gridUnit * 6.5
                name: modelData.id === "default" ? "Breeze" : modelData.name
                current: modelData.id === root.current
                onClicked: root.apply(modelData.id)
                QQC2.ToolTip.text: modelData.followsColors ? i18n("Follows the colour scheme") : modelData.description
                QQC2.ToolTip.visible: hovered && QQC2.ToolTip.text !== ""
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                Item {
                    anchors.fill: parent
                    clip: true
                    KSvg.FrameSvgItem {
                        anchors.fill: parent
                        anchors.margins: -Math.min(margins.left, Kirigami.Units.largeSpacing)
                        visible: tile.frameImage !== ""
                        imagePath: tile.frameImage
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Repeater {
                            model: [0.7, 0.5, 0.6]
                            delegate: Rectangle {
                                required property real modelData
                                width: tile.width * 0.5 * modelData; height: 4; radius: 2
                                color: tile.modelData.dark ? "white" : Style.text
                                opacity: 0.5
                            }
                        }
                    }
                }
                QQC2.RoundButton {
                    visible: tile.modelData.removable && !tile.current && (tile.hovered || tile.visualFocus || tile.activeFocus || hovered || activeFocus)
                    anchors.top: parent.top
                    anchors.right: parent.right
                    icon.name: "edit-delete"
                    width: Kirigami.Units.gridUnit * 1.5; height: width
                    onClicked: { removeDialog.style = tile.modelData; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "document-import"
        title: i18n("Install from a file")
        subtitle: i18n("A Plasma style archive (.zip, .tar.gz …)")
        onClicked: installDialog.open()
    }
    Notice { id: message; visible: text !== ""; text: "" }
    FileDialog {
        id: installDialog
        title: i18n("Install a Plasma style")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Theme archives (*.zip *.tar.gz *.tgz *.tar.bz2 *.tar.xz)")]
        onAccepted: {
            const err = LookThemes.installPackage(String(selectedFile), "Plasma/Theme");
            message.type = err === "" ? "positive" : "error";
            message.text = err === "" ? i18n("The style was installed.") : i18n("The style could not be installed: %1", err);
        }
    }
    FormDialog {
        id: removeDialog
        property var style: null
        title: i18n("Remove Plasma style")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: LookThemes.removePackage(style.id, "Plasma/Theme")
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.style ? i18n("“%1” is deleted for good.", removeDialog.style.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
