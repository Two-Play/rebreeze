/*
    The large card on top of the overview: a symbol for the state, the
    last and the next backup, a running backup's progress, and the target
    with how full it is and how much the backups take.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

Card {
    id: hero

    readonly property bool failed: Backups.lastError !== ""
    readonly property bool stale: (Format.tick, Backups.stale)
    readonly property bool good: Format.valid(Backups.lastSuccess) && !failed && !stale
    spacing: Kirigami.Units.largeSpacing

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.gridUnit

        Rectangle {
            implicitWidth: Kirigami.Units.gridUnit * 3.5
            implicitHeight: implicitWidth
            radius: width / 2
            color: Style.alpha(hero.failed ? Style.negative : hero.good ? Style.positive : Style.neutral, Style.dark ? 0.2 : 0.14)
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.medium
                height: width
                source: Backups.running ? "backup" : hero.failed ? "dialog-error-symbolic" : hero.good ? "emblem-ok-symbolic" : "dialog-warning-symbolic"
                isMask: true
                color: hero.failed ? Style.negative : hero.good ? Style.positive : Style.neutral
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                objectName: "headline"
                text: Backups.running ? (Backups.phase === "cleanup" ? i18n("Cleaning up old backups…") : i18n("Backing up…"))
                    : hero.failed ? i18n("The last backup failed")
                    : hero.stale ? i18n("Your backup is out of date")
                    : Format.valid(Backups.lastSuccess) ? i18n("Your files are backed up")
                    : i18n("Not backed up yet")
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                font.weight: Font.DemiBold
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            QQC2.Label {
                objectName: "lastLine"
                text: Format.tick, Format.valid(Backups.lastSuccess)
                    ? i18n("Last backup: %1 (%2)", Format.date(Backups.lastSuccess), Format.relative(Backups.lastSuccess))
                    : i18n("Last backup: none yet")
                color: Style.subText
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            QQC2.Label {
                objectName: "nextLine"
                text: Format.tick, Settings.schedule === "plug" || (Settings.targetKind === "drive" && !Backups.targetReady) ? i18n("Next backup: when the drive is plugged in")
                    : Settings.schedule === "manual" ? i18n("Next backup: when you start it")
                    : Format.valid(Backups.nextRun) ? i18n("Next backup: %1", Backups.nextRun <= new Date(Format.nowMs() + 60000) ? i18n("now") : Format.relative(Backups.nextRun))
                    : ""
                visible: text !== ""
                color: Style.subText
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }
    }

    // a running backup
    ColumnLayout {
        visible: Backups.running
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        UsageBar {
            objectName: "progress"
            value: Backups.progress
            warnAt: 2
            indeterminate: Backups.progress <= 0 || Backups.phase === "cleanup"
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: Backups.currentFile !== "" ? Format.pretty(Backups.currentFile) : " "
            color: Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideMiddle
            Layout.fillWidth: true
        }
    }

    Kirigami.Separator { Layout.fillWidth: true; opacity: 0.6 }

    // the target
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: Settings.targetKind === "drive" ? "drive-removable-media" : Settings.targetKind === "network" ? "folder-network" : "folder"
            implicitWidth: Kirigami.Units.iconSizes.medium
            implicitHeight: implicitWidth
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                Layout.fillWidth: true
                QQC2.Label {
                    text: Settings.targetName !== "" ? Settings.targetName : Format.pretty(Settings.targetPath)
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                }
                QQC2.Label {
                    objectName: "targetSpace"
                    visible: Backups.targetTotal > 0
                    text: i18n("%1 free of %2", Format.size(Backups.targetFree), Format.size(Backups.targetTotal))
                    color: Style.subText
                }
            }
            UsageBar {
                visible: Backups.targetTotal > 0
                value: Backups.targetTotal > 0 ? 1 - Backups.targetFree / Backups.targetTotal : 0
                Layout.fillWidth: true
            }
            QQC2.Label {
                objectName: "repoLine"
                text: !Backups.targetReady ? i18n("Not reachable right now")
                    : Backups.repoSize >= 0 ? i18n("Backups take %1 · %2", Format.size(Backups.repoSize),
                                                    Settings.engineInUse === "restic" ? (Settings.encrypted ? i18n("restic, encrypted") : i18n("restic"))
                                                                                       : i18n("rsync, plain folders"))
                    : ""
                visible: text !== ""
                color: Style.subText
                font: Kirigami.Theme.smallFont
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }
    }
}
