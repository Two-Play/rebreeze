/*
    The older versions of one file: each different version once, with the
    backup it is in, its size and when it was changed. The chosen one goes
    back to its place, as a copy next to the file or in its place (the
    current one then goes to the trash).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

FormDialog {
    id: dialog

    property int current: 0
    readonly property var chosen: Timeline.versions.length > current ? Timeline.versions[current] : null
    signal restoreVersion(var entry, string mode)

    function openFor(path) {
        current = 0;
        Timeline.findVersions(path);
        open();
    }

    title: i18n("Older versions of “%1”", Timeline.versionsPath.substring(Timeline.versionsPath.lastIndexOf("/") + 1))
    contentWidth: Kirigami.Units.gridUnit * 26
    acceptText: i18n("Restore as a copy")
    acceptIcon: "document-revert"
    acceptEnabled: chosen !== null
    otherText: i18n("Replace the file")
    otherIcon: "edit-undo"
    onAccepted: restoreVersion(chosen, "keep")
    onOther: {
        restoreVersion(chosen, "replace");
        close();
    }

    QQC2.Label {
        text: Timeline.busy && Timeline.versions.length === 0 ? i18n("Looking through the backups…")
            : Timeline.versions.length === 0 ? i18n("No backup has this file.")
            : i18np("1 version in the backups", "%1 different versions in the backups", Timeline.versions.length)
        color: Style.subText
        Layout.fillWidth: true
    }
    ListView {
        objectName: "versionList"
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, Kirigami.Units.gridUnit * 14)
        clip: true
        model: Timeline.versions
        delegate: QQC2.ItemDelegate {
            required property var modelData
            required property int index
            width: ListView.view.width
            highlighted: dialog.current === index
            onClicked: dialog.current = index
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: "view-history"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: i18n("Changed %1", Format.date(modelData.mtime))
                        font.weight: highlighted ? Font.DemiBold : Font.Normal
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: i18n("In the backup of %1", Format.date(modelData.time))
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        Layout.fillWidth: true
                    }
                }
                QQC2.Label {
                    text: Format.size(modelData.size)
                    color: Style.subText
                }
            }
        }
    }
}
