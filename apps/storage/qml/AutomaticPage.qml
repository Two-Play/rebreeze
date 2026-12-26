/*
    The automatic clean-up: whether and how often it runs, its rules, the
    clean-up when space runs low, and the low-space warning. It runs from
    a systemd user timer that only the install script sets up; it never
    does anything that needs the administrator password.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "automaticPage"
    readonly property int rev: Config.revision
    function get(key) { return rev, Config.get(key); }
    readonly property alias runConfirm: runConfirm

    component DaysCard: SettingCard {
        id: dc
        property string ruleKey
        property string daysKey
        property string unit: i18n(" days")
        objectName: "rule-" + ruleKey
        chevron: false
        flat: true
        onClicked: Config.set(ruleKey, !page.get(ruleKey))
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.SpinBox {
                objectName: "days"
                visible: dc.daysKey !== ""
                enabled: page.get(dc.ruleKey)
                from: 1
                to: 3650
                editable: true
                value: dc.daysKey !== "" ? page.get(dc.daysKey) : 0
                textFromValue: (v, locale) => Number(v).toLocaleString(locale, "f", 0) + dc.unit
                valueFromText: (t, locale) => parseInt(t.replace(/[^0-9]/g, "")) || 1
                onValueModified: Config.set(dc.daysKey, value)
            }
            QQC2.Switch {
                objectName: "switch"
                checked: page.get(dc.ruleKey)
                onToggled: Config.set(dc.ruleKey, checked)
                Accessible.name: dc.title
            }
        }
    }

    PageTitle {
        title: i18n("Automatic clean-up")
        subtitle: i18n("Keeps the disk tidy and warns before it is full")
    }

    Notice {
        objectName: "timerNotice"
        visible: !Storage.timerInstalled
        text: i18n("The timer that runs these is not installed. The install script sets it up (./storage.sh install); until then they only run with the button below.")
    }

    SwitchCard {
        objectName: "autoEnabled"
        iconName: "view-calendar-day"
        title: i18n("Clean up automatically")
        subtitle: i18n("Runs the rules below on a schedule")
        isOn: page.get("Auto/Enabled")
        onSwitched: on => Config.set("Auto/Enabled", on)
    }
    ComboCard {
        objectName: "schedule"
        iconName: "view-time-schedule"
        title: i18n("How often")
        enabled: page.get("Auto/Enabled")
        model: [{ text: i18n("Every day"), value: "daily" }, { text: i18n("Every week"), value: "weekly" }, { text: i18n("Every month"), value: "monthly" }]
        value: page.get("Auto/Schedule")
        onActivated: v => Config.set("Auto/Schedule", v)
    }

    SectionLabel { text: i18n("Rules") }
    Card {
        padding: 0
        spacing: 0
        DaysCard {
            ruleKey: "Auto/TrashRule"; daysKey: "Auto/TrashDays"
            iconName: "user-trash-full"
            title: i18n("Empty the Trash")
            subtitle: i18n("What has been in it for longer than")
        }
        DaysCard {
            ruleKey: "Auto/CacheRule"; daysKey: "Auto/CacheDays"
            iconName: "folder-temp"
            title: i18n("App caches")
            subtitle: i18n("Caches not used for; never those of running apps")
        }
        DaysCard {
            ruleKey: "Auto/ThumbnailRule"; daysKey: ""
            iconName: "image-x-generic"
            title: i18n("Thumbnails")
            subtitle: i18n("Previews older than the caches' days")
        }
        DaysCard {
            ruleKey: "Auto/DownloadsRule"; daysKey: "Auto/DownloadsDays"
            iconName: "folder-download"
            title: i18n("Old downloads to the Trash")
            subtitle: i18n("Files in Downloads not changed for")
        }
    }

    SwitchCard {
        objectName: "lowSpaceClean"
        iconName: "drive-harddisk"
        title: i18n("Also when space runs low")
        subtitle: i18n("Runs the rules as soon as the disk gets nearly full, not only on schedule")
        enabled: page.get("Auto/Enabled")
        isOn: page.get("Auto/LowSpaceClean")
        onSwitched: on => Config.set("Auto/LowSpaceClean", on)
    }

    SectionLabel { text: i18n("Low-space warning") }
    SwitchCard {
        objectName: "warnEnabled"
        iconName: "dialog-warning"
        title: i18n("Warn when space runs low")
        subtitle: i18n("A notification when the system disk or the home folder's disk is nearly full")
        isOn: page.get("Warn/Enabled")
        onSwitched: on => Config.set("Warn/Enabled", on)
    }
    SpinCard {
        objectName: "warnPercent"
        title: i18n("Warn below")
        subtitle: i18n("Free space, in percent of the disk")
        enabled: page.get("Warn/Enabled")
        from: 2
        to: 50
        suffix: " %"
        value: page.get("Warn/Percent")
        onChanged: v => Config.set("Warn/Percent", v)
    }
    SpinCard {
        objectName: "criticalPercent"
        title: i18n("Warn urgently below")
        subtitle: i18n("Shown even when notifications are silenced")
        enabled: page.get("Warn/Enabled")
        from: 1
        to: page.get("Warn/Percent")
        suffix: " %"
        value: page.get("Warn/CriticalPercent")
        onChanged: v => Config.set("Warn/CriticalPercent", v)
    }

    SectionLabel { text: i18n("Last run") }
    Card {
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                objectName: "lastRun"
                readonly property real last: page.get("State/LastRun")
                text: last > 0 ? i18n("%1: %2 freed", new Date(last * 1000).toLocaleString(Qt.locale(), Locale.ShortFormat), Storage.formatSize(page.get("State/LastFreed")))
                               : i18n("Not run yet")
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
            QQC2.Button {
                objectName: "runNow"
                text: i18n("Run the rules now")
                icon.name: "media-playback-start"
                onClicked: runConfirm.open()
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    ConfirmDialog {
        id: runConfirm
        objectName: "runConfirm"
        title: i18n("Run the rules now?")
        text: {
            let rules = [];
            if (page.get("Auto/TrashRule")) rules.push(i18n("the Trash older than %1 days is emptied", page.get("Auto/TrashDays")));
            if (page.get("Auto/CacheRule")) rules.push(i18n("caches not used for %1 days are removed", page.get("Auto/CacheDays")));
            if (page.get("Auto/ThumbnailRule")) rules.push(i18n("old thumbnails are removed"));
            if (page.get("Auto/DownloadsRule")) rules.push(i18n("downloads older than %1 days go to the Trash", page.get("Auto/DownloadsDays")));
            return rules.length > 0 ? i18n("Now %1.", rules.join(", ")) : i18n("No rule is on: nothing happens.");
        }
        acceptText: i18n("Run")
        acceptIcon: "media-playback-start"
        onAccepted: Storage.runRulesNow()
    }
}
