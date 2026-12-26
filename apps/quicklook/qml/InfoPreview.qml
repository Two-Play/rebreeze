/*
    Everything that has no previewer of its own, and folders: a large
    thumbnail where KIO makes one (documents, e-books, …), else the
    file's icon, then its facts – type, size, dates, where it is. A folder
    shows how many things are in it and, once counted, how large it is.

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
    readonly property bool failed: false
    readonly property bool folder: info.kind === "folder"
    readonly property bool missing: info.kind === "missing"
    readonly property var counts: Preview.folder
    readonly property bool hasThumbnail: thumb.status === Image.Ready && thumb.implicitWidth > 1
    readonly property size preferred: Qt.size(Kirigami.Units.gridUnit * 34, Kirigami.Units.gridUnit * (hasThumbnail ? 26 : 19))
    readonly property string detail: folder && counts.items !== undefined ? i18np("1 item", "%1 items", counts.items) : ""

    RowLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.gridUnit * 1.5

        Item {
            Layout.preferredWidth: root.hasThumbnail ? Kirigami.Units.gridUnit * 13 : Kirigami.Units.iconSizes.enormous
            Layout.fillHeight: true
            Image {
                id: thumb
                objectName: "thumbnail"
                anchors.fill: parent
                // KIO's thumbnailers: documents, e-books, and what else they know
                source: root.missing || root.folder ? "" : "image://thumb/" + encodeURIComponent(root.info.url)
                sourceSize: Qt.size(512, 512)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: root.hasThumbnail
            }
            Kirigami.Icon {
                objectName: "bigIcon"
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.enormous
                height: width
                visible: !root.hasThumbnail
                source: root.info.icon || "unknown"
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                objectName: "infoName"
                text: root.info.name || ""
                textFormat: Text.PlainText
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.4
                font.weight: Font.DemiBold
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 3
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: root.missing ? i18n("This file is not there any more.") : (root.info.typeName || "")
                textFormat: Text.PlainText
                color: root.missing ? Style.negative : Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.bottomMargin: Kirigami.Units.largeSpacing
            }
            InfoRow {
                objectName: "sizeRow"
                visible: !root.missing
                label: i18n("Size")
                labelWidth: Kirigami.Units.gridUnit * 6
                value: root.folder ? (root.counts.counting === false ? root.counts.sizeText : i18n("Counting…")) : (root.info.sizeText || "")
            }
            InfoRow {
                objectName: "contentsRow"
                visible: root.folder
                label: i18n("Contains")
                labelWidth: Kirigami.Units.gridUnit * 6
                value: {
                    const c = root.counts;
                    if (c.items === undefined) return "";
                    if (c.items === 0) return i18n("Nothing");
                    if (c.counting !== false) return i18np("1 item", "%1 items", c.items);
                    return i18nc("12 files, 3 folders", "%1, %2", i18np("1 file", "%1 files", c.files), i18np("1 folder", "%1 folders", c.folders));
                }
            }
            InfoRow {
                visible: !root.missing && (root.info.modified || "") !== ""
                label: i18n("Modified")
                labelWidth: Kirigami.Units.gridUnit * 6
                value: root.info.modified || ""
            }
            InfoRow {
                visible: !root.missing && (root.info.created || "") !== ""
                label: i18n("Created")
                labelWidth: Kirigami.Units.gridUnit * 6
                value: root.info.created || ""
            }
            InfoRow {
                label: i18n("Where")
                labelWidth: Kirigami.Units.gridUnit * 6
                value: root.info.folder || ""
            }
        }
    }
}
