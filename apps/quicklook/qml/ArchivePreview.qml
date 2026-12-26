/*
    An archive (zip, tar.gz, 7z, …): what is in it, folders and files with
    their sizes, through KIO's archive workers – the same ones the file
    manager opens archives as folders with. Nothing is unpacked.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.QuickLook
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property var summary: Preview.entriesInfo
    readonly property bool loading: Preview.entriesLoading
    readonly property bool failed: false
    readonly property alias list: list
    readonly property size preferred: Qt.size(Kirigami.Units.gridUnit * 40, Kirigami.Units.gridUnit * 28)
    readonly property string detail: {
        if (summary.count === undefined) return "";
        const parts = [];
        if (summary.files > 0 || summary.folders === 0) parts.push(i18np("1 file", "%1 files", summary.files));
        if (summary.folders > 0) parts.push(i18np("1 folder", "%1 folders", summary.folders));
        return i18nc("3 files, 1 folder · 12 MB unpacked", "%1 · %2 unpacked", parts.join(", "), summary.sizeText);
    }

    ListView {
        id: list
        objectName: "archiveList"
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        clip: true
        model: Preview.entries
        boundsBehavior: Flickable.StopAtBounds
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        delegate: Item {
            id: row
            required property var modelData
            width: ListView.view.width
            height: Style.rowHeight
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.largeSpacing + row.modelData.depth * Kirigami.Units.gridUnit
                anchors.rightMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    source: row.modelData.icon
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: row.modelData.sizeText
                    color: Style.subText
                    font.features: { "tnum": 1 }
                }
            }
        }
        footer: QQC2.Label {
            width: ListView.view.width
            visible: root.summary.listed !== undefined && root.summary.listed < root.summary.count
            height: visible ? implicitHeight + Kirigami.Units.largeSpacing * 2 : 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Style.subText
            text: i18n("and %1 more", (root.summary.count || 0) - (root.summary.listed || 0))
        }
    }

    QQC2.BusyIndicator {
        anchors.centerIn: parent
        running: root.loading
        visible: running
    }
    // empty, or KIO could not read it
    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 4
        visible: !root.loading && list.count === 0 && root.summary.count !== undefined
        Kirigami.Icon {
            source: root.info.icon
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.huge
            Layout.preferredHeight: Kirigami.Units.iconSizes.huge
        }
        QQC2.Label {
            objectName: "archiveMessage"
            text: root.summary.error ? i18n("The archive cannot be read: %1", root.summary.error) : i18n("The archive is empty.")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            color: Style.subText
            Layout.fillWidth: true
        }
    }
}
