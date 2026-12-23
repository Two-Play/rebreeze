/*
    Details pane on the right (Alt+P): a large preview
    and the facts of the selected item, a summary of several, or the
    folder itself when nothing is selected.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.ScrollView {
    id: pane

    required property Item tab
    readonly property var folder: tab.folder
    readonly property int count: tab.isHome ? 0 : folder.selectionCount
    // the one selected item (re-read when the selection or the item changes)
    property var item: ({})
    function refresh() {
        const rows = tab.isHome ? [] : folder.selectedRows();
        item = rows.length === 1 ? folder.get(rows[0]) : {};
    }
    // the other side after F6, and the first look
    onTabChanged: refresh()
    Component.onCompleted: refresh()
    Connections {
        target: pane.folder
        function onSelectionChanged() { pane.refresh(); }
        function onDataChanged() { pane.refresh(); }
    }
    Connections {
        target: pane.tab
        function onUrlChanged() { pane.refresh(); }
    }

    QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
    contentWidth: availableWidth
    // sized by the layout, not by the content
    implicitWidth: Kirigami.Units.gridUnit * 10
    implicitHeight: Kirigami.Units.gridUnit * 10

    ColumnLayout {
        width: pane.availableWidth
        spacing: Kirigami.Units.largeSpacing

        Item {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit
            implicitHeight: Kirigami.Units.gridUnit * 9
            FileIcon {
                anchors.centerIn: parent
                size: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 9)
                iconName: pane.count === 1 ? (pane.item.iconName || "") : pane.count > 1 ? "edit-select-all" : pane.tab.iconName
                url: pane.count === 1 && pane.item.targetUrl ? pane.item.targetUrl : ""
                modified: pane.item.modified
                canPreview: pane.count === 1 && pane.item.canPreview === true
            }
        }

        QQC2.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 4
            elide: Text.ElideRight
            font.weight: Font.DemiBold
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
            textFormat: Text.PlainText
            text: pane.count === 1 ? (pane.item.name || "")
                : pane.count > 1 ? i18np("%1 item selected", "%1 items selected", pane.count)
                : pane.tab.title
        }
        QQC2.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            color: Style.subText
            text: pane.count === 1 ? (pane.item.typeText || "")
                : pane.count > 1 ? pane.folder.selectionSize
                : pane.tab.isHome ? "" : i18np("%1 item", "%1 items", pane.folder.count)
        }

        Rectangle {
            visible: pane.count === 1
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            implicitHeight: facts.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Style.radius
            color: Style.card
            border.color: Style.cardBorder

            GridLayout {
                id: facts
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                columns: 1
                rowSpacing: Kirigami.Units.smallSpacing
                Fact { label: i18n("Size"); value: pane.item.sizeText || "" }
                Fact { label: i18n("Date modified"); value: pane.item.modifiedText || "" }
                Fact { label: i18n("Date created"); value: pane.item.created || "" }
                Fact { label: i18n("Last opened"); value: pane.item.accessed || "" }
                Fact { label: i18n("Location"); value: pane.item.localPath ? pane.item.localPath.substring(0, pane.item.localPath.lastIndexOf("/")) || "/" : "" }
                Fact { label: i18n("Owner"); value: pane.item.owner || "" }
                Fact { label: i18n("Permissions"); value: pane.item.permissions || "" }
            }
        }

        QQC2.Button {
            visible: pane.count >= 1
            Layout.alignment: Qt.AlignHCenter
            text: i18n("Properties")
            icon.name: "document-properties"
            onClicked: Files.properties(pane.folder.selectedUrls())
        }
        Item { Layout.fillHeight: true }
    }

    component Fact: ColumnLayout {
        property string label
        property string value
        visible: value !== ""
        spacing: 0
        Layout.fillWidth: true
        QQC2.Label {
            text: parent.label
            color: Style.subText
            font: Kirigami.Theme.smallFont
        }
        QQC2.Label {
            text: parent.value
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            Layout.fillWidth: true
        }
    }
}
