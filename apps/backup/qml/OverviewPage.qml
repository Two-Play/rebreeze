/*
    The state of the backup at a glance: when the last one ran and the
    next one runs, where it goes and how full that is, a running backup's
    progress, anything that needs attention (a failure, an old backup, no
    restic, no background part), the backups at the target with the space
    each needed and would free, and the history.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "overviewPage"

    signal openPage(string name)

    // the message of the last run in this window
    property string message: ""
    property bool messageOk: true
    Connections {
        target: Backups
        function onFinished(ok, msg) {
            page.messageOk = ok;
            page.message = ok ? (msg !== "" ? i18n("Backed up, with a warning: %1", msg) : i18n("Backup finished.")) : msg;
        }
    }

    PageTitle {
        title: i18n("Backup")
        subtitle: Settings.configured ? i18n("Your files, kept safe on %1", targetName()) : ""
        AccentButton {
            objectName: "backupNow"
            visible: Settings.configured
            enabled: !Backups.running
            text: Backups.running ? i18n("Backing up…") : i18n("Back up now")
            icon.name: "backup"
            onClicked: Backups.backupNow()
        }
    }

    function targetName() {
        if (Settings.targetName !== "") return Settings.targetName;
        if (Settings.targetKind === "drive") return i18n("the backup drive");
        return Format.pretty(Settings.targetPath);
    }

    // ---- not set up -----------------------------------------------------------------
    EmptyState {
        objectName: "notConfigured"
        visible: !Settings.configured
        iconName: "backup"
        title: i18n("No backup yet")
        text: i18n("Choose where your files go: a USB drive, a folder or a network share. Backups then run by themselves.")
        AccentButton {
            objectName: "setUp"
            text: i18n("Set up backup…")
            icon.name: "configure"
            onClicked: page.openPage("setup")
        }
    }

    // ---- what needs attention -------------------------------------------------------
    Notice {
        objectName: "resultNotice"
        // a missing drive has its own notice below
        visible: page.message !== "" && !Backups.running && (page.messageOk || !driveNotice.visible)
        type: page.messageOk ? "info" : "error"
        text: page.message
        Layout.fillWidth: true
    }
    Notice {
        objectName: "errorNotice"
        visible: Settings.configured && Backups.lastError !== "" && page.message === "" && !Backups.running
        type: "error"
        title: i18n("The last backup failed")
        text: Backups.lastError
        actionText: i18n("Try again")
        onAction: Backups.backupNow()
        Layout.fillWidth: true
    }
    Notice {
        objectName: "staleNotice"
        visible: (Format.tick, Backups.stale) && !Backups.running
        type: "warning"
        title: i18n("No recent backup")
        text: Format.valid(Backups.lastSuccess)
            ? i18n("The last backup was %1. Files changed since then are not safe yet.", (Format.tick, Format.relative(Backups.lastSuccess)))
            : i18n("There has been no backup since it was set up.")
        actionText: i18n("Back up now")
        onAction: Backups.backupNow()
        Layout.fillWidth: true
    }
    Notice {
        id: driveNotice
        objectName: "driveNotice"
        visible: Settings.configured && Settings.targetKind === "drive" && !Backups.targetReady
        type: "info"
        title: i18n("The backup drive is not plugged in")
        text: Settings.schedule === "plug" ? i18n("The backup starts when you plug it in.")
                                          : i18n("Plug it in to back up and to restore files.")
        Layout.fillWidth: true
    }
    Notice {
        objectName: "pausedNotice"
        visible: Backups.pausedReason !== ""
        type: "info"
        text: Backups.pausedReason === "battery" ? i18n("Scheduled backups wait while the computer runs on battery.")
                                                 : i18n("Scheduled backups wait while the network is metered.")
        Layout.fillWidth: true
    }
    Notice {
        objectName: "resticNotice"
        visible: !Backups.resticInstalled
        type: "info"
        title: i18n("restic is not installed")
        text: i18n("Backups are made with rsync: plain folders on the target, without encryption. Install restic from the Store for encrypted backups that take less space.")
        actionText: i18n("Open the Store")
        onAction: Qt.openUrlExternally("appstream://restic")
        Layout.fillWidth: true
    }
    Notice {
        objectName: "backgroundNotice"
        visible: Settings.configured && !System.backgroundInstalled && Settings.schedule !== "manual"
        type: "info"
        text: i18n("Scheduled backups need the background part, which is not installed. Until then, back up from here.")
        Layout.fillWidth: true
    }

    // ---- status ---------------------------------------------------------------------
    StatusHero {
        objectName: "status"
        visible: Settings.configured
        Layout.fillWidth: true
    }

    // ---- backups at the target --------------------------------------------------------
    SectionLabel {
        visible: Settings.configured && Backups.snapshots.length > 0
        text: i18np("1 backup at the target", "%1 backups at the target", Backups.snapshots.length)
    }
    Notice {
        objectName: "pruneNotice"
        visible: Backups.pruneCount > 0 && !Backups.running
        type: "info"
        text: i18np("1 backup is older than the rules keep.", "%1 backups are older than the rules keep.", Backups.pruneCount)
        actionText: i18n("Clean up now")
        onAction: Backups.cleanUp()
        Layout.fillWidth: true
    }
    Card {
        objectName: "snapshotList"
        visible: Settings.configured && Backups.snapshots.length > 0
        padding: 0
        verticalPadding: Kirigami.Units.smallSpacing
        spacing: 0
        Layout.fillWidth: true
        Repeater {
            // newest first, at most the last 12
            model: Backups.snapshots.slice().reverse().slice(0, 12)
            delegate: RowLayout {
                required property var modelData
                required property int index
                objectName: "snapshot-" + index
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.gridUnit
                Layout.rightMargin: Kirigami.Units.largeSpacing
                implicitHeight: Style.rowHeight * 1.5
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: "backup"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                    isMask: true
                    color: modelData.kept ? Style.subText : Style.neutral
                }
                QQC2.Label {
                    text: Format.day(modelData.time) + ", " + Format.time(modelData.time)
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                QQC2.Label {
                    objectName: "added"
                    visible: modelData.added >= 0
                    text: i18nc("space a backup needed", "+%1", Format.size(modelData.added))
                    color: Style.subText
                    font.features: { "tnum": 1 }
                    QQC2.ToolTip.text: i18n("The space this backup needed on the target")
                    QQC2.ToolTip.visible: addedHover.hovered
                    HoverHandler { id: addedHover }
                }
                QQC2.Label {
                    objectName: "frees"
                    visible: modelData.frees >= 0
                    text: i18nc("space removing a backup frees", "frees %1", Format.size(modelData.frees))
                    color: Style.subText
                    font.features: { "tnum": 1 }
                    QQC2.ToolTip.text: i18n("Removing this backup would free this much")
                    QQC2.ToolTip.visible: freesHover.hovered
                    HoverHandler { id: freesHover }
                }
                QQC2.Label {
                    visible: !modelData.kept
                    text: i18n("goes at the next clean-up")
                    color: Style.neutral
                    font: Kirigami.Theme.smallFont
                }
            }
        }
    }

    // ---- history ----------------------------------------------------------------------
    SectionLabel {
        visible: Backups.history.length > 0
        text: i18n("History")
    }
    Card {
        objectName: "history"
        visible: Backups.history.length > 0
        padding: 0
        verticalPadding: Kirigami.Units.smallSpacing
        spacing: 0
        Layout.fillWidth: true
        Repeater {
            model: Backups.history.slice(0, 8)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.gridUnit
                Layout.rightMargin: Kirigami.Units.largeSpacing
                implicitHeight: Style.rowHeight * 1.5
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: modelData.ok ? "emblem-ok-symbolic" : "dialog-error-symbolic"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                    isMask: true
                    color: modelData.ok ? Style.positive : Style.negative
                }
                QQC2.Label {
                    text: Format.day(modelData.time) + ", " + Format.time(modelData.time)
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                    elide: Text.ElideRight
                }
                QQC2.Label {
                    text: modelData.ok
                        ? (modelData.removed > 0 ? i18np("Done, 1 old backup removed", "Done, %1 old backups removed", modelData.removed) : i18n("Done"))
                        : modelData.error
                    color: modelData.ok ? Style.subText : Style.negative
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
