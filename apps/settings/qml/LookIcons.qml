/*
    Icon themes of the "Themes" page as a grid of sample icons; a click
    applies one (plasma-changeicons, like KDE's icons module). With full
    on (its own level) themes of the user can be removed and new ones
    installed from an archive.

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

    spacing: 4
    Layout.fillWidth: true

    readonly property var themes: { LookThemes.revision; return LookThemes.iconThemes(); }
    readonly property string current: { Sys.revision; LookThemes.revision; return Sys.read("kdeglobals", "Icons", "Theme", "breeze"); }
    property string search: ""
    function apply(id) {
        if (LookThemes.dryRun) return;
        Sys.start("/usr/libexec/plasma-changeicons", [id]);
        later.restart();
    }
    Timer { id: later; interval: 1500; onTriggered: Sys.touch() }

    Kirigami.SearchField {
        visible: root.full
        Layout.fillWidth: true
        onTextChanged: root.search = text
    }
    GridLayout {
        objectName: "iconGrid"
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: root.themes.filter(t => root.search === "" || t.name.toLowerCase().indexOf(root.search.toLowerCase()) >= 0)
            delegate: PreviewTile {
                id: tile
                required property var modelData
                name: modelData.name
                current: modelData.id === root.current
                onClicked: root.apply(modelData.id)
                QQC2.ToolTip.text: modelData.comment
                QQC2.ToolTip.visible: hovered && modelData.comment !== ""
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                Row {
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: ["folder", "user-home", "utilities-terminal", "internet-web-browser"]
                        delegate: Image {
                            required property string modelData
                            width: Kirigami.Units.iconSizes.medium
                            height: width
                            sourceSize.width: width * 2
                            sourceSize.height: height * 2
                            source: { const f = Sys.themeIcon(tile.modelData.id, modelData); return f ? "file://" + f : ""; }
                            asynchronous: true
                        }
                    }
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
        objectName: "iconsEntry"
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "view-list-icons"
        title: i18n("Icon themes")
        subtitle: i18n("Search, install from a file and remove")
        onClicked: root.openLevel()
    }
    SettingCard {
        visible: root.full
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "document-import"
        title: i18n("Install from a file")
        subtitle: i18n("An icon theme archive (.tar.gz, .tar.bz2, .tar.xz)")
        onClicked: installDialog.open()
    }
    Notice { id: message; visible: text !== ""; text: "" }
    FileDialog {
        id: installDialog
        title: i18n("Install an icon theme")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Theme archives (*.tar.gz *.tgz *.tar.bz2 *.tar.xz)")]
        onAccepted: {
            // unpacked in a thread; LookThemes.archiveInstalled tells how it went
            message.type = "info";
            message.text = i18n("Installing the archive …");
            LookThemes.installArchiveAsync(String(selectedFile), "icons");
        }
        property var archiveDone: Connections {
            target: LookThemes
            function onArchiveInstalled(kind, err) {
                if (kind !== "icons") return;
                message.type = err === "" ? "positive" : "error";
                message.text = err === "" ? i18n("The icon theme was installed.") : i18n("The icon theme could not be installed: %1", err);
            }
        }
    }
    FormDialog {
        id: removeDialog
        property var theme: null
        title: i18n("Remove icon theme")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: LookThemes.removeFolderTheme("icons", theme.id)
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.theme ? i18n("“%1” is moved to the trash.", removeDialog.theme.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
