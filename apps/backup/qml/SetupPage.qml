/*
    Setting up the backup, as cards like every ReBreeze app: what to back
    up and what to leave out, where it goes (a drive, a folder or a
    network share), the engine and encryption, when it runs, how long
    backups are kept, the warnings, and the window's theme.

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
    objectName: "setupPage"

    readonly property alias passwordDialog: passwordDialog
    readonly property bool restic: Settings.engineInUse === "restic"

    // a target was chosen: read it again
    function targetChanged() {
        Backups.refresh();
    }
    function chooseDrive(d) {
        Settings.targetKind = "drive";
        Settings.targetDrive = d.uuid;
        Settings.targetName = d.name;
        Settings.targetPath = "";
        targetChanged();
    }
    function chooseFolder(path) {
        Settings.targetKind = "folder";
        Settings.targetPath = path;
        Settings.targetName = "";
        targetChanged();
    }
    function chooseNetwork(url) {
        Settings.targetKind = "network";
        Settings.targetPath = url.trim();
        Settings.targetName = "";
        targetChanged();
    }

    PageTitle {
        title: i18n("Setup")
    }

    // ---- what -------------------------------------------------------------------------
    SectionLabel { text: i18n("What to back up"); first: true }
    SwitchCard {
        objectName: "backupHome"
        iconName: "user-home"
        title: i18n("The whole home folder")
        subtitle: Settings.backupHome ? Format.pretty(Format.home()) : i18n("Only the folders below")
        isOn: Settings.backupHome
        onSwitched: on => Settings.backupHome = on
    }
    Card {
        objectName: "sources"
        visible: !Settings.backupHome
        padding: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: Settings.sources
            delegate: RowLayout {
                required property string modelData
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: "folder"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
                QQC2.Label {
                    text: modelData
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                }
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    onClicked: Settings.removeSource(modelData)
                    Accessible.name: i18n("Remove")
                }
            }
        }
        QQC2.Label {
            visible: Settings.sources.length === 0
            text: i18n("No folders chosen yet.")
            color: Style.subText
        }
        QQC2.Button {
            text: i18n("Add a folder…")
            icon.name: "list-add"
            onClicked: sourceDialog.open()
        }
    }

    ExpanderCard {
        objectName: "excludes"
        iconName: "edit-delete-remove"
        title: i18n("Leave out")
        subtitle: i18n("What can be downloaded or made again need not be backed up")
        expanded: true
        Repeater {
            model: Settings.presetList
            delegate: SwitchCard {
                required property var modelData
                objectName: "preset-" + modelData.id
                nested: true
                title: modelData.name
                subtitle: modelData.patterns.join(", ")
                isOn: Settings.presets.indexOf(modelData.id) >= 0
                onSwitched: on => Settings.setPreset(modelData.id, on)
            }
        }
        Repeater {
            model: Settings.excludes
            delegate: SettingCard {
                required property string modelData
                nested: true
                chevron: false
                title: modelData
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    onClicked: Settings.removeExclude(modelData)
                    Accessible.name: i18n("Remove")
                }
            }
        }
        SettingCard {
            nested: true
            chevron: false
            title: i18n("Own rule")
            subtitle: i18n("A path (~/Videos) or a name anywhere (*.iso, node_modules)")
            RowLayout {
                QQC2.TextField {
                    id: ruleField
                    objectName: "ruleField"
                    placeholderText: "*.iso"
                    implicitWidth: Kirigami.Units.gridUnit * 9
                    onAccepted: { Settings.addExclude(text); text = ""; }
                }
                QQC2.Button {
                    text: i18n("Add")
                    enabled: ruleField.text.trim() !== ""
                    onClicked: { Settings.addExclude(ruleField.text); ruleField.text = ""; }
                }
            }
        }
    }

    // ---- where ------------------------------------------------------------------------
    SectionLabel { text: i18n("Where to") }
    PillTabs {
        objectName: "targetKind"
        model: [{ value: "drive", text: i18n("Drive") }, { value: "folder", text: i18n("Folder") }, { value: "network", text: i18n("Network") }]
        value: kindShown
        property string kindShown: Settings.targetKind !== "" ? Settings.targetKind : "drive"
        onPicked: v => kindShown = v
        Layout.alignment: Qt.AlignLeft
        id: kindTabs
    }
    Card {
        objectName: "drives"
        visible: kindTabs.kindShown === "drive"
        padding: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        QQC2.Label {
            visible: Drives.list.length === 0
            text: i18n("Plug in a USB drive. It appears here, and the backup can then run whenever it is plugged in.")
            wrapMode: Text.Wrap
            color: Style.subText
            Layout.fillWidth: true
        }
        Repeater {
            model: Drives.list
            delegate: QQC2.ItemDelegate {
                required property var modelData
                objectName: "drive-" + modelData.uuid
                Layout.fillWidth: true
                highlighted: Settings.targetKind === "drive" && Settings.targetDrive === modelData.uuid
                onClicked: page.chooseDrive(modelData)
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "drive-removable-media"
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: implicitWidth
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        QQC2.Label { text: modelData.name; font.weight: Font.DemiBold; Layout.fillWidth: true }
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: modelData.free !== undefined ? i18n("%1 free of %2", Format.size(modelData.free), Format.size(modelData.size)) : Format.size(modelData.size)
                            color: Style.subText
                            font: Kirigami.Theme.smallFont
                        }
                    }
                    Kirigami.Icon {
                        visible: highlighted
                        source: "emblem-ok-symbolic"
                        color: Style.accent
                        isMask: true
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: implicitWidth
                    }
                }
            }
        }
        // the chosen drive while it is not plugged in
        QQC2.Label {
            visible: Settings.targetKind === "drive" && Settings.targetDrive !== "" && (Drives.list, !Drives.present(Settings.targetDrive))
            text: i18n("Chosen: %1 (not plugged in)", Settings.targetName)
            color: Style.subText
        }
    }
    PathCard {
        objectName: "folderTarget"
        visible: kindTabs.kindShown === "folder"
        iconName: "folder"
        title: i18n("Backup folder")
        subtitle: Settings.targetKind === "folder" ? Format.pretty(Settings.targetPath) : i18n("A folder on another disk, or a mounted share")
        path: Settings.targetKind === "folder" ? Settings.targetPath : ""
        onPicked: p => page.chooseFolder(p)
    }
    TextCard {
        objectName: "networkTarget"
        visible: kindTabs.kindShown === "network"
        iconName: "folder-network"
        title: i18n("Network share")
        subtitle: i18n("sftp://user@server/backups or smb://server/share/backups")
        placeholder: "sftp://…"
        text: Settings.targetKind === "network" ? Settings.targetPath : ""
        fieldWidth: Kirigami.Units.gridUnit * 16
        onAccepted: t => page.chooseNetwork(t)
    }
    Notice {
        visible: kindTabs.kindShown === "network"
        type: "info"
        text: page.restic ? i18n("restic reaches SFTP servers by itself (with your SSH key). Other shares are opened through KIO.")
                          : i18n("Shares are opened through KIO. Pausing on metered networks applies to network targets.")
        Layout.fillWidth: true
    }

    // ---- how --------------------------------------------------------------------------
    SectionLabel { text: i18n("How") }
    ComboCard {
        objectName: "engine"
        iconName: "run-build"
        title: i18n("Backup tool")
        subtitle: page.restic ? i18n("restic %1: deduplicated, compressed, can be encrypted", Backups.resticVersion)
                              : i18n("rsync: plain folders, unchanged files are hard links")
        comboWidth: Kirigami.Units.gridUnit * 12
        model: [{ text: Backups.resticInstalled ? i18n("Automatic (restic)") : i18n("Automatic (rsync)"), value: "auto" },
                { text: "restic", value: "restic" }, { text: "rsync", value: "rsync" }]
        value: Settings.engine
        onActivated: v => { Settings.engine = v; Backups.refresh(); }
    }
    Notice {
        objectName: "resticMissing"
        visible: Settings.engine === "restic" && !Backups.resticInstalled
        type: "warning"
        text: i18n("restic is not installed. Install it from the Store, or choose rsync.")
        actionText: i18n("Open the Store")
        onAction: Qt.openUrlExternally("appstream://restic")
        Layout.fillWidth: true
    }
    SwitchCard {
        objectName: "encrypted"
        iconName: "lock"
        title: i18n("Encrypt the backup")
        subtitle: !page.restic ? i18n("Needs restic")
            : Settings.encrypted ? i18n("Only with the password can the backup be read")
            : i18n("Anyone with the drive can read unencrypted backups")
        enabled: page.restic
        isOn: Settings.encrypted && page.restic
        onSwitched: on => {
            if (on && !Backups.passwordStored) passwordDialog.open();
            else Settings.encrypted = on;
        }
    }
    SettingCard {
        objectName: "passwordCard"
        visible: Settings.encrypted && page.restic
        iconName: "password-copy"
        title: i18n("Password")
        subtitle: Backups.passwordStored ? i18n("The password is in the password store") : i18n("A password is needed")
        onClicked: passwordDialog.open()
    }
    Notice {
        objectName: "recoveryWarning"
        visible: Settings.encrypted && page.restic
        type: "warning"
        title: i18n("Keep the password safe")
        text: i18n("Without the password, nobody can restore an encrypted backup – not even with this computer. Write it down and keep it somewhere other than this computer.")
        Layout.fillWidth: true
    }

    // ---- when -------------------------------------------------------------------------
    SectionLabel { text: i18n("When") }
    ComboCard {
        objectName: "schedule"
        iconName: "view-calendar"
        title: i18n("Back up")
        subtitle: !System.backgroundInstalled && Settings.schedule !== "manual" ? i18n("Needs the background part (backup.sh install)") : ""
        comboWidth: Kirigami.Units.gridUnit * 13
        model: [{ text: i18n("Every hour"), value: "hourly" }, { text: i18n("Every day"), value: "daily" },
                { text: i18n("Every week"), value: "weekly" }, { text: i18n("When the drive is plugged in"), value: "plug" },
                { text: i18n("Only when I start it"), value: "manual" }]
        value: Settings.schedule
        onActivated: v => Settings.schedule = v
    }
    SwitchCard {
        objectName: "pauseBattery"
        iconName: "battery-060"
        title: i18n("Wait while on battery")
        isOn: Settings.pauseOnBattery
        onSwitched: on => Settings.pauseOnBattery = on
    }
    SwitchCard {
        objectName: "pauseMetered"
        iconName: "network-mobile-60"
        title: i18n("Wait on metered networks")
        subtitle: i18n("For network targets")
        isOn: Settings.pauseOnMetered
        onSwitched: on => Settings.pauseOnMetered = on
    }

    // ---- how long ---------------------------------------------------------------------
    SectionLabel { text: i18n("Keep") }
    ExpanderCard {
        objectName: "retention"
        iconName: "view-history"
        title: i18n("How long backups are kept")
        subtitle: {
            const n = Backups.wouldRemove(Settings.keepHourly, Settings.keepDaily, Settings.keepWeekly, Settings.keepMonthly);
            const rules = i18n("%1 hourly, %2 daily, %3 weekly, %4 monthly", Settings.keepHourly, Settings.keepDaily, Settings.keepWeekly, Settings.keepMonthly);
            return n > 0 ? i18np("%2 – 1 backup goes at the next clean-up", "%2 – %1 backups go at the next clean-up", n, rules) : rules;
        }
        expanded: false
        SpinCard { objectName: "keepHourly"; nested: true; title: i18n("Hourly backups"); from: 0; to: 168; value: Settings.keepHourly; onChanged: v => Settings.keepHourly = v }
        SpinCard { objectName: "keepDaily"; nested: true; title: i18n("Daily backups"); from: 0; to: 365; value: Settings.keepDaily; onChanged: v => Settings.keepDaily = v }
        SpinCard { objectName: "keepWeekly"; nested: true; title: i18n("Weekly backups"); from: 0; to: 104; value: Settings.keepWeekly; onChanged: v => Settings.keepWeekly = v }
        SpinCard { objectName: "keepMonthly"; nested: true; title: i18n("Monthly backups"); from: 0; to: 240; value: Settings.keepMonthly; onChanged: v => Settings.keepMonthly = v }
    }

    // ---- warnings ---------------------------------------------------------------------
    SpinCard {
        objectName: "warnDays"
        iconName: "notifications"
        title: i18n("Warn when the last backup is older than")
        subtitle: i18n("0: never warn")
        from: 0
        to: 90
        suffix: " " + i18nc("days, after a number", "days")
        value: Settings.warnDays
        onChanged: v => Settings.warnDays = v
    }

    // ---- the window -------------------------------------------------------------------
    SectionLabel { text: i18n("Appearance") }
    ComboCard {
        objectName: "theme"
        iconName: "color-management"
        title: i18n("Theme")
        model: [{ text: i18n("As the system"), value: "system" }, { text: i18n("Light"), value: "light" }, { text: i18n("Dark"), value: "dark" }]
        value: Settings.theme
        onActivated: v => Settings.theme = v
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    Dialogs.FolderDialog {
        id: sourceDialog
        title: i18n("Back up this folder")
        currentFolder: "file://" + Format.home()
        onAccepted: Settings.addSource(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")))
    }
    PasswordDialog {
        id: passwordDialog
        objectName: "passwordDialog"
        onDone: ok => { if (ok) Settings.encrypted = true; }
    }
}
