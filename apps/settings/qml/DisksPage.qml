/*
    Own page "Drive health" (replaces kcm_disks of plasma-disks): every
    drive the SMART watcher of the desktop checks, with its health in
    plain words, whether it warns about this drive (monitor or ignore,
    kept by the watcher itself), and the full SMART report in an inner
    level. The watcher runs in kded; see DevicesDisks.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "devices"
    title: i18n("Drive health")

    readonly property var drives: DevicesDisks.drives
    // "" = the page; "report": the SMART report of page.drive
    property string level: ""
    property var drive: null
    trail: level === "report" && drive ? [drive.product || drive.path] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    // the warning lives in kded, which reads its settings once: load it again
    function setLowSpace(key, value) {
        Sys.write("freespacenotifierrc", "General", key, value);
        // only a running kded: a call would otherwise start it
        if (Sys.call("session", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", ["org.kde.kded6"]) !== true)
            return;
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", "unloadModule", ["freespacenotifier"]);
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", "loadModule", ["freespacenotifier"]);
    }
    onLevelChanged: contentItem.contentY = 0
    onVisibleChanged: if (visible) DevicesDisks.refresh()

    function health(d) {
        if (d.failed) return i18n("Failing: back up your data and replace this drive soon");
        if (d.instabilities.length > 0) return i18n("Early signs of problems");
        return i18n("Working as expected");
    }

    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("The drives check themselves (SMART). You get a notification when one reports a problem.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Notice {
            visible: !DevicesDisks.valid
            type: "warning"
            text: i18n("The drive health watcher is not running, so nothing can be shown. It is part of the background services of the desktop (“SMART”).")
            actionText: i18n("Background services")
            onAction: page.moduleClicked("@services")
        }
        QQC2.Label {
            visible: DevicesDisks.valid && page.drives.length === 0
            text: i18n("No drive that checks itself was found.")
            color: Style.subText
        }
        Repeater {
            model: page.drives
            delegate: ExpanderCard {
                id: card
                required property var modelData
                iconName: modelData.failed ? "data-error" : modelData.instabilities.length > 0 ? "data-warning" : "data-success"
                title: modelData.product ? i18nc("drive name (device file)", "%1 (%2)", modelData.product, modelData.path) : modelData.path
                subtitle: page.health(modelData) + (modelData.ignore ? " · " + i18n("No warnings") : "")
                expanded: modelData.failed || modelData.instabilities.length > 0
                SettingCard {
                    visible: card.modelData.failed
                    iconName: "data-error"
                    title: i18n("The drive reports that it is failing")
                    subtitle: i18n("Its data may soon be lost or damaged. Back up your data and replace the drive as soon as possible.")
                    chevron: false
                }
                SettingCard {
                    visible: !card.modelData.failed && card.modelData.instabilities.length > 0
                    iconName: "data-warning"
                    title: i18n("Early signs of problems")
                    subtitle: card.modelData.instabilities.join("\n") + "\n" + i18n("This need not mean it fails soon. Back up your data and keep an eye on it, or replace it to be safe.")
                    chevron: false
                }
                SwitchCard {
                    title: i18n("Warn about this drive")
                    subtitle: i18n("A notification when the drive reports problems")
                    isOn: !card.modelData.ignore
                    onSwitched: on => DevicesDisks.setMonitored(card.modelData.object, on)
                }
                SettingCard {
                    visible: card.modelData.report !== ""
                    iconName: "documentinfo"
                    title: i18n("Full report")
                    subtitle: i18n("Everything the drive tells about itself")
                    onClicked: { page.drive = card.modelData; page.level = "report"; }
                }
            }
        }

        SectionLabel { text: i18n("Free space") }
        SwitchCard {
            id: lowSpace
            iconName: "drive-harddisk"
            title: i18n("Warn when the home folder is almost full")
            subtitle: i18n("A notification when either limit is reached")
            isOn: { Sys.revision; return Sys.read("freespacenotifierrc", "General", "enableNotification", true) === true; }
            onSwitched: on => page.setLowSpace("enableNotification", on)
        }
        SpinCard {
            enabled: lowSpace.isOn
            title: i18n("Less free than")
            from: 1
            to: 100000
            stepSize: 100
            suffix: " MiB"
            value: { Sys.revision; return Number(Sys.read("freespacenotifierrc", "General", "minimumSpace", 200)); }
            onChanged: v => page.setLowSpace("minimumSpace", v)
        }
        SpinCard {
            enabled: lowSpace.isOn
            title: i18n("Or less free than")
            from: 1
            to: 30
            suffix: " %"
            value: { Sys.revision; return Number(Sys.read("freespacenotifierrc", "General", "minimumSpacePercentage", 5)); }
            onChanged: v => page.setLowSpace("minimumSpacePercentage", v)
        }

        SectionLabel {
            visible: Sys.hasProgram("partitionmanager")
            text: i18n("More")
        }
        SettingCard {
            visible: Sys.hasProgram("partitionmanager")
            iconName: "partitionmanager"
            title: i18n("Partition manager")
            subtitle: i18n("Partitions, file systems and drive details")
            onClicked: Sys.start("partitionmanager")
        }
    }

    // ---- Level: the SMART report ------------------------------------------
    ColumnLayout {
        visible: page.level === "report"
        spacing: 4
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            QQC2.Button {
                text: i18n("Copy")
                icon.name: "edit-copy"
                onClicked: { report.selectAll(); report.copy(); report.deselect(); }
            }
        }
        Card {
            Layout.fillWidth: true
            QQC2.TextArea {
                id: report
                Layout.fillWidth: true
                readOnly: true
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: "monospace"
                background: null
                text: page.drive ? page.drive.report : ""
            }
        }
    }
}
