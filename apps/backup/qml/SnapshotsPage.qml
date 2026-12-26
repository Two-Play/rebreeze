/*
    The system's own snapshots (Btrfs, taken by snapper): of the system
    (/) and of /home. Read-only: the list with the space each one holds,
    the disk's free space with a warning before snapshots fill it, a
    snapshot like a folder, and copying files out of it.

    What would change snapper – the timeline limits, removing snapshots,
    a clean-up – needs the administrator and says so on its button; polkit
    asks for the password.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "snapshotsPage"

    property string message: ""
    property bool messageOk: true
    property var selected: null
    readonly property alias limitsDialog: limitsDialog
    readonly property alias removeDialog: removeDialog
    readonly property bool browsing: Snapper.browsing >= 0
    readonly property var limits: [
        { key: "TIMELINE_LIMIT_HOURLY", name: i18n("Hourly") },
        { key: "TIMELINE_LIMIT_DAILY", name: i18n("Daily") },
        { key: "TIMELINE_LIMIT_WEEKLY", name: i18n("Weekly") },
        { key: "TIMELINE_LIMIT_MONTHLY", name: i18n("Monthly") },
        { key: "TIMELINE_LIMIT_YEARLY", name: i18n("Yearly") }
    ]
    function configName(c) {
        return c.subvolume === "/" || c.name === "conf" || c.name === "root" ? i18n("System (/)") : i18n("Home (%1)", c.subvolume);
    }
    function restoreTo(folder) {
        if (selected) Snapper.restore(Snapper.browsing, selected.path, folder, "keep");
    }

    Connections {
        target: Snapper
        function onRestored(ok, where, msg) {
            page.messageOk = ok;
            page.message = ok ? i18n("Copied to %1", Format.pretty(where)) : msg;
        }
        function onRootDone(ok, msg) {
            page.messageOk = ok;
            page.message = ok ? i18n("Done.") : msg;
        }
    }

    PageTitle {
        title: i18n("System snapshots")
        subtitle: i18n("Taken by the system before updates and on a timeline")
        QQC2.ToolButton {
            icon.name: "view-refresh"
            onClicked: Snapper.refresh()
            QQC2.ToolTip.text: i18n("Refresh")
            QQC2.ToolTip.visible: hovered
            Accessible.name: i18n("Refresh")
        }
    }

    EmptyState {
        visible: !Snapper.available || (Snapper.configs.length === 0 && !Snapper.loading)
        iconName: "camera-photo"
        title: i18n("No system snapshots")
        text: Snapper.error !== "" ? Snapper.error : i18n("This system does not take snapshots with snapper.")
    }

    PillTabs {
        objectName: "configTabs"
        visible: Snapper.configs.length > 1
        model: Snapper.configs.map(c => ({ value: c.name, text: page.configName(c) }))
        value: Snapper.config
        onPicked: v => { page.selected = null; Snapper.config = v; }
        Layout.alignment: Qt.AlignLeft
    }

    Notice {
        objectName: "snapperError"
        visible: Snapper.error !== "" && Snapper.configs.length > 0
        type: "warning"
        text: Snapper.error
        Layout.fillWidth: true
    }
    Notice {
        objectName: "diskLow"
        visible: Snapper.diskLow
        type: "error"
        title: i18n("The disk is nearly full")
        text: Snapper.snapshotsUsed > 0
            ? i18n("Only %1 of %2 are free, and snapshots hold %3. When the disk is full, programs fail and updates break. Lower the timeline limits or remove old snapshots.",
                   Format.size(Snapper.diskFree), Format.size(Snapper.diskTotal), Format.size(Snapper.snapshotsUsed))
            : i18n("Only %1 of %2 are free. When the disk is full, programs fail and updates break. Lower the timeline limits or remove old snapshots.",
                   Format.size(Snapper.diskFree), Format.size(Snapper.diskTotal))
        actionText: i18n("Lower the limits…")
        onAction: limitsDialog.openWith(Snapper.settings)
        Layout.fillWidth: true
    }
    Notice {
        objectName: "message"
        visible: page.message !== ""
        type: page.messageOk ? "info" : "error"
        text: page.message
        Layout.fillWidth: true
    }

    // ---- the disk ----
    Card {
        objectName: "diskCard"
        visible: Snapper.configs.length > 0 && Snapper.diskTotal > 0 && !page.browsing
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            Kirigami.Icon {
                source: "drive-harddisk"
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: implicitWidth
            }
            ColumnLayout {
                Layout.fillWidth: true
                RowLayout {
                    QQC2.Label {
                        text: (Snapper.config, Snapper.subvolume())
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: i18n("%1 free of %2", Format.size(Snapper.diskFree), Format.size(Snapper.diskTotal))
                        color: Snapper.diskLow ? Style.negative : Style.subText
                    }
                }
                UsageBar {
                    value: Snapper.diskTotal > 0 ? 1 - Snapper.diskFree / Snapper.diskTotal : 0
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    objectName: "snapshotsUsed"
                    text: Snapper.snapshotsUsed >= 0 ? i18np("1 snapshot holds %2 of its own", "%1 snapshots hold %2 of their own", Snapper.snapshots.length, Format.size(Snapper.snapshotsUsed))
                                                     : i18np("1 snapshot (the space they hold is not counted: Btrfs quotas are off)", "%1 snapshots (the space they hold is not counted: Btrfs quotas are off)", Snapper.snapshots.length)
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    // ---- timeline limits ----
    SettingCard {
        objectName: "limitsCard"
        visible: Snapper.configs.length > 0 && !page.browsing && Object.keys(Snapper.settings).length > 0
        iconName: "view-calendar-timeline"
        title: i18n("Timeline limits")
        subtitle: Snapper.settings.TIMELINE_CREATE === "no" ? i18n("No timeline snapshots are taken")
            : page.limits.map(l => l.name + " " + (Snapper.settings[l.key] || "0")).join(" · ")
        chevron: false
        QQC2.Button {
            objectName: "changeLimits"
            text: i18n("Change…")
            icon.name: "security-high"
            onClicked: limitsDialog.openWith(Snapper.settings)
            QQC2.ToolTip.text: i18n("Needs the administrator password")
            QQC2.ToolTip.visible: hovered
        }
    }

    // ---- the snapshots ----
    SectionLabel {
        visible: Snapper.snapshots.length > 0 && !page.browsing
        text: i18n("Snapshots")
    }
    Card {
        objectName: "snapshotList"
        visible: Snapper.snapshots.length > 0 && !page.browsing
        padding: 0
        verticalPadding: Kirigami.Units.smallSpacing
        spacing: 0
        Layout.fillWidth: true
        Repeater {
            model: Snapper.snapshots.slice().reverse()
            delegate: QQC2.ItemDelegate {
                required property var modelData
                objectName: "snap-" + modelData.number
                Layout.fillWidth: true
                onClicked: { page.selected = null; page.message = ""; Snapper.browse(modelData.number, ""); }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    QQC2.Label {
                        text: "#" + modelData.number
                        color: Style.subText
                        font.features: { "tnum": 1 }
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        QQC2.Label {
                            text: Format.date(modelData.date)
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: {
                                const what = modelData.description === "timeline" ? i18n("Timeline") : modelData.description;
                                const kind = modelData.type === "pre" ? i18n("before") : modelData.type === "post" ? i18n("after") : "";
                                return kind !== "" ? i18nc("snapshot: what · before/after", "%1 · %2", what, kind) : what;
                            }
                            color: Style.subText
                            font: Kirigami.Theme.smallFont
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                    QQC2.Label {
                        visible: modelData.used >= 0
                        text: Format.size(modelData.used)
                        color: modelData.used > Snapper.diskTotal / 50 ? Style.neutral : Style.subText
                        font.features: { "tnum": 1 }
                    }
                    QQC2.ToolButton {
                        objectName: "remove-" + modelData.number
                        icon.name: "edit-delete"
                        onClicked: removeDialog.ask(modelData.number)
                        QQC2.ToolTip.text: i18n("Remove (needs the administrator password)")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: i18n("Remove")
                    }
                    Kirigami.Icon {
                        source: "go-next"
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: implicitWidth
                    }
                }
            }
        }
    }
    RowLayout {
        visible: Snapper.snapshots.length > 0 && !page.browsing
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        QQC2.Button {
            objectName: "cleanUp"
            text: i18n("Clean up by the limits")
            icon.name: "security-high"
            onClicked: cleanUpDialog.open()
            QQC2.ToolTip.text: i18n("Removes the timeline snapshots beyond the limits. Needs the administrator password.")
            QQC2.ToolTip.visible: hovered
        }
    }

    // ---- one snapshot like a folder ----
    RowLayout {
        visible: page.browsing
        Layout.fillWidth: true
        QQC2.ToolButton {
            objectName: "back"
            icon.name: "go-previous"
            onClicked: { page.selected = null; Snapper.closeBrowse(); }
            QQC2.ToolTip.text: i18n("All snapshots")
            QQC2.ToolTip.visible: hovered
            Accessible.name: i18n("All snapshots")
        }
        QQC2.ToolButton {
            objectName: "snapUp"
            icon.name: "go-up"
            enabled: Snapper.browsePath !== (Snapper.config, Snapper.subvolume())
            onClicked: { page.selected = null; Snapper.browse(Snapper.browsing, Snapper.browsePath.substring(0, Snapper.browsePath.lastIndexOf("/")) || "/"); }
            Accessible.name: i18n("Up")
        }
        QQC2.Label {
            objectName: "snapWhere"
            text: i18n("Snapshot #%1: %2", Snapper.browsing, Format.pretty(Snapper.browsePath))
            font.weight: Font.DemiBold
            elide: Text.ElideMiddle
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: i18n("Read-only")
            color: Style.subText
        }
    }
    Notice {
        visible: page.browsing && Snapper.browseError !== ""
        type: "warning"
        text: Snapper.browseError
        Layout.fillWidth: true
    }
    Card {
        objectName: "snapFiles"
        visible: page.browsing && Snapper.browseError === ""
        padding: 0
        verticalPadding: Kirigami.Units.smallSpacing
        spacing: 0
        Layout.fillWidth: true
        Repeater {
            model: Snapper.entries
            delegate: FileRow {
                required property var modelData
                Layout.fillWidth: true
                entry: modelData
                highlighted: page.selected !== null && page.selected.path === modelData.path
                onClicked: page.selected = modelData
                onDoubleClicked: if (modelData.dir) { page.selected = null; Snapper.browse(Snapper.browsing, modelData.path); }
            }
        }
        QQC2.Label {
            visible: Snapper.entries.length === 0
            text: i18n("This folder is empty")
            color: Style.subText
            padding: Kirigami.Units.largeSpacing
        }
    }
    RowLayout {
        visible: page.browsing && page.selected !== null
        Layout.fillWidth: true
        QQC2.Label {
            text: page.selected ? Format.pretty(page.selected.path) : ""
            color: Style.subText
            elide: Text.ElideMiddle
            Layout.fillWidth: true
        }
        QQC2.Button {
            objectName: "snapCopyTo"
            text: i18n("Copy to…")
            icon.name: "folder-open"
            onClicked: folderDialog.open()
        }
        AccentButton {
            objectName: "snapRestore"
            visible: page.selected !== null && Snapper.canRestoreInPlace(page.selected.path)
            text: i18n("Restore a copy")
            icon.name: "document-revert"
            onClicked: Snapper.restore(Snapper.browsing, page.selected.path, "", "keep")
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    Dialogs.FolderDialog {
        id: folderDialog
        title: i18n("Copy to")
        currentFolder: "file://" + Format.home()
        onAccepted: page.restoreTo(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")))
    }
    LimitsDialog {
        id: limitsDialog
        objectName: "limitsDialog"
        limits: page.limits
    }
    ConfirmDialog {
        id: cleanUpDialog
        objectName: "cleanUpDialog"
        title: i18n("Clean up the snapshots?")
        text: i18n("The timeline snapshots beyond the limits are removed: their files can no longer be restored. This needs the administrator password.")
        acceptText: i18n("Clean up")
        acceptIcon: "security-high"
        destructive: true
        onAccepted: Snapper.cleanUp()
    }
    ConfirmDialog {
        id: removeDialog
        objectName: "removeDialog"
        property int number: -1
        function ask(n) { number = n; open(); }
        title: i18n("Remove snapshot #%1?", number)
        text: i18n("Its files can no longer be restored, and the space it holds is freed. This needs the administrator password.")
        acceptText: i18n("Remove")
        acceptIcon: "security-high"
        destructive: true
        onAccepted: Snapper.removeSnapshots([number])
    }
}
