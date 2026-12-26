/*
    One entry of a backup in the list: a symbol for its kind, the name,
    (in search results) the folder it is in and the backup it is from, the
    size and when it was changed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

QQC2.ItemDelegate {
    id: row

    property var entry: ({})
    property bool showPlace: false
    property var backupTime: null

    function iconFor(e) {
        if (e.dir) return "folder";
        const ext = (e.name || "").split(".").pop().toLowerCase();
        if (["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp"].indexOf(ext) >= 0) return "image-x-generic";
        if (["mp3", "ogg", "flac", "wav", "opus"].indexOf(ext) >= 0) return "audio-x-generic";
        if (["mp4", "mkv", "webm", "avi", "mov"].indexOf(ext) >= 0) return "video-x-generic";
        if (["pdf"].indexOf(ext) >= 0) return "application-pdf";
        if (["zip", "tar", "gz", "xz", "zst", "7z", "iso"].indexOf(ext) >= 0) return "package-x-generic";
        if (["cpp", "h", "py", "js", "qml", "rs", "sh", "c"].indexOf(ext) >= 0) return "text-x-script";
        return "text-x-generic";
    }

    Keys.onReturnPressed: row.doubleClicked()

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: row.iconFor(row.entry)
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
        }
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            Layout.minimumWidth: Kirigami.Units.gridUnit * 5
            QQC2.Label {
                text: row.entry.name || ""
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }
            QQC2.Label {
                visible: row.showPlace
                text: {
                    const p = row.entry.path || "";
                    const where = Format.pretty(p.substring(0, p.lastIndexOf("/")) || "/");
                    return row.backupTime ? i18nc("folder · backup date", "%1 · backup of %2", where, Format.date(row.backupTime)) : where;
                }
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }
        }
        QQC2.Label {
            visible: !row.entry.dir
            text: Format.size(row.entry.size || 0)
            color: Style.subText
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: Kirigami.Units.gridUnit * 4
        }
        QQC2.Label {
            // only where there is room
            visible: row.width > Kirigami.Units.gridUnit * 24
            text: row.entry.mtime ? Format.date(row.entry.mtime) : ""
            color: Style.subText
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: Kirigami.Units.gridUnit * 7.5
            elide: Text.ElideRight
        }
    }
}
