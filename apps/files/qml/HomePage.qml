/*
    Start page "Home": quick access folders as tiles,
    the drives with how full they are, and the recently used files.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui.Native
import ReBreeze.Ui

QQC2.ScrollView {
    id: home

    required property Item tab
    // "~" for the user's own home folder (not any folder that starts like it)
    function shortPath(path) {
        const h = decodeURIComponent(Files.homeUrl.toString().substring(7)).replace(/\/$/, "");
        return path === h || path.startsWith(h + "/") ? "~" + path.substring(h.length) : path;
    }
    // the selected recent file, -1 none
    property int recentCurrent: -1

    QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
    contentWidth: availableWidth
    // sized by the layout, not by the content
    implicitWidth: Kirigami.Units.gridUnit * 10
    implicitHeight: Kirigami.Units.gridUnit * 10

    FolderModel {
        id: recent
        url: "recentlyused:/files"
        sortKey: "modified"
        descending: true
    }

    ColumnLayout {
        width: home.availableWidth
        spacing: Kirigami.Units.largeSpacing

        Section { text: i18n("Quick access") }

        Flow {
            id: quick
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.smallSpacing
            readonly property real tileWidth: {
                const min = Kirigami.Units.gridUnit * 12;
                const n = Math.max(1, Math.floor((width + spacing) / (min + spacing)));
                return Math.floor((width - (n - 1) * spacing) / n);
            }
            Repeater {
                model: Places
                delegate: PlaceTile {
                    required property int index
                    required property string section
                    required property var model
                    visible: section === "quick"
                    width: visible ? quick.tileWidth : 0
                    height: visible ? implicitHeight : 0
                    name: model.name
                    iconName: model.iconName
                    detail: model.url.startsWith("file:") ? home.shortPath(decodeURIComponent(model.url.substring(7))) : model.url
                    onClicked: { const i = index; Qt.callLater(() => home.tab.openPlace(i)); }
                    onMiddleClicked: home.tab.openInNewTab(model.url, true)
                }
            }
        }

        Section { text: i18n("Drives") }

        Flow {
            id: drives
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.smallSpacing
            readonly property real tileWidth: {
                const min = Kirigami.Units.gridUnit * 16;
                const n = Math.max(1, Math.floor((width + spacing) / (min + spacing)));
                return Math.floor((width - (n - 1) * spacing) / n);
            }
            Repeater {
                model: Places.drives
                delegate: PlaceTile {
                    required property var modelData
                    width: drives.tileWidth
                    name: modelData.name
                    big: true
                    iconName: modelData.locked ? "object-locked" : modelData.iconName
                    detail: modelData.locked ? i18n("Locked – click to unlock")
                        : modelData.mounted ? modelData.freeText : i18n("Not mounted – click to open")
                    usage: modelData.used
                    onClicked: { const r = modelData.row; Qt.callLater(() => home.tab.openPlace(r)); }
                    onMiddleClicked: home.tab.openInNewTab(modelData.url, true)
                }
            }
        }

        Section {
            text: i18n("Recent")
            visible: recent.count > 0
        }

        Rectangle {
            visible: recent.count > 0
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.gridUnit
            implicitHeight: recentList.implicitHeight + Kirigami.Units.smallSpacing * 2
            radius: Style.radius
            color: Style.card
            border.color: Style.cardBorder

            Column {
                id: recentList
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Kirigami.Units.smallSpacing
                Repeater {
                    model: recent
                    delegate: QQC2.AbstractButton {
                        id: entry
                        required property int index
                        required property var model
                        visible: index < 20
                        width: recentList.width
                        height: visible ? Style.rowHeight + 4 : 0
                        readonly property bool current: home.recentCurrent === index
                        Accessible.role: Accessible.ListItem
                        Accessible.name: model.name
                        Accessible.selected: current
                        hoverEnabled: true
                        focusPolicy: Qt.StrongFocus
                        onPressed: {
                            home.recentCurrent = index;
                            forceActiveFocus();
                        }
                        onDoubleClicked: home.tab.openFiles([model.targetUrl])
                        onClicked: if (Files.singleClick) home.tab.openFiles([model.targetUrl])
                        Keys.onReturnPressed: home.tab.openFiles([model.targetUrl])
                        Keys.onEnterPressed: home.tab.openFiles([model.targetUrl])
                        Keys.onUpPressed: if (index > 0) { home.recentCurrent = index - 1; nextItemInFocusChain(false).forceActiveFocus(); }
                        Keys.onDownPressed: if (index < Math.min(recent.count, 20) - 1) { home.recentCurrent = index + 1; nextItemInFocusChain(true).forceActiveFocus(); }
                        Keys.onEscapePressed: home.recentCurrent = -1
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: point => {
                                home.recentCurrent = entry.index;
                                recentMenu.url = entry.model.targetUrl;
                                recentMenu.popup(entry, point.position.x, point.position.y, [
                                    { id: "open", text: i18n("Open"), icon: "document-open", bold: true },
                                    { id: "location", text: i18n("Open file location"), icon: "folder-open" },
                                    { id: "copyPath", text: i18n("Copy path"), icon: "edit-copy-path" },
                                    { separator: true },
                                    { id: "properties", text: i18n("Properties"), icon: "document-properties" }]);
                            }
                        }
                        background: Rectangle {
                            radius: Style.radius - 1
                            color: entry.current ? (entry.hovered ? Style.selectedHover : Style.selected)
                                : entry.down || entry.hovered ? Style.navHover : "transparent"
                            border.width: entry.current ? 1 : 0
                            border.color: Style.selectedBorder
                        }
                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing * 2
                            FileIcon {
                                Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                                size: Kirigami.Units.iconSizes.small
                                iconName: entry.model.iconName
                                url: entry.model.targetUrl
                                Layout.preferredWidth: size
                                Layout.preferredHeight: size
                            }
                            QQC2.Label {
                                text: entry.model.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                Layout.preferredWidth: parent.width * 0.4
                            }
                            QQC2.Label {
                                text: entry.model.modifiedText
                                color: Style.subText
                                elide: Text.ElideRight
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                            }
                            QQC2.Label {
                                text: entry.model.folder
                                textFormat: Text.PlainText
                                color: Style.subText
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                            }
                        }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
    }

    // a real QMenu like Dolphin's
    NativeMenu {
        id: recentMenu
        translucent: Style.blur
        property url url
        onTriggered: id => {
            switch (id) {
            case "open": return home.tab.openFiles([url]);
            case "location":
                home.tab.folder.expectNew(url, false);
                return home.tab.navigate(Files.parentUrl(url));
            case "copyPath": return Files.copyPath([url]);
            case "properties": return Files.properties([url]);
            }
        }
    }

    // the same section title as in the other apps
    component Section: SectionLabel {
        Layout.leftMargin: Kirigami.Units.gridUnit
    }

    // a place or drive as a card
    // a place or drive; the middle button opens it in a new tab
    component PlaceTile: Tile {
        id: tile
        signal middleClicked()
        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: tile.middleClicked()
        }
    }
}
