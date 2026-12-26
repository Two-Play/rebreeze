/*
    Own page "Date & time" (replaces KDE's "Date & Time" module): the
    current time, automatic time (NTP), setting date and time by hand and
    the time zone (a level with a search over all zones), all through
    systemd-timedated like the KDE module (a password may be asked for).
    How dates and times are written is on the "Language & region" page.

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
    area: "time"
    title: i18n("Date & time")

    // "" = the page; "zones" = choosing the time zone
    property string level: ""
    trail: level === "zones" ? [i18n("Time zone")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property string td: "org.freedesktop.timedate1"
    readonly property string tdPath: "/org/freedesktop/timedate1"
    function prop(name) {
        Sys.revision;
        return Sys.prop("system", td, tdPath, td, name);
    }
    readonly property string zone: prop("Timezone") || ""
    readonly property bool ntp: !!prop("NTP")
    readonly property bool canNtp: !!prop("CanNTP")
    readonly property bool synced: !!prop("NTPSynchronized")
    readonly property var zones: Sys.run("timedatectl", ["list-timezones"]).split("\n").filter(z => z !== "")
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: page.now = new Date() }
    // re-read after a change that may have asked for a password
    Timer { id: later; interval: 2500; onTriggered: Sys.touch() }
    // the answer of timedated: read again at once, say it when it failed
    property string error: ""
    Connections {
        target: Sys
        function onCallFinished(method, ok, message) {
            if (["SetTimezone", "SetNTP", "SetTime"].indexOf(method) < 0) return;
            page.error = ok ? "" : message;
            Sys.touch();
        }
    }
    readonly property bool twelveHour: Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().indexOf("ap") >= 0

    function setZone(z) {
        Sys.callAsync("system", td, tdPath, td, "SetTimezone", [z, true]);
        later.restart();
    }
    // "America/New_York" → "America / New York"
    function zoneText(z) {
        return z.replace(/_/g, " ").replace(/\//g, " / ");
    }

    // ---- The page ----------------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        Card {
            ColumnLayout {
                spacing: 0
                QQC2.Label {
                    text: Qt.formatTime(page.now, page.twelveHour ? "h:mm:ss AP" : "HH:mm:ss")
                    font.pixelSize: Kirigami.Units.gridUnit * 2
                    font.weight: Font.Light
                }
                QQC2.Label {
                    text: Qt.formatDate(page.now, Qt.locale().dateFormat(Locale.LongFormat)) + "  ·  " + page.zoneText(page.zone)
                    color: Style.subText
                }
            }
        }

        Notice {
            visible: page.error !== ""
            Layout.fillWidth: true
            type: "error"
            text: i18n("The change was not made: %1", page.error)
        }

        SectionLabel { text: i18n("Time") }
        SwitchCard {
            visible: page.canNtp
            iconName: "clock"
            title: i18n("Set the time automatically")
            subtitle: page.ntp ? (page.synced ? i18n("Synchronised with a time server") : i18n("Waiting for the time server")) : i18n("Off")
            isOn: page.ntp
            onSwitched: on => {
                Sys.callAsync("system", page.td, page.tdPath, page.td, "SetNTP", [on, true]);
                later.restart();
            }
        }
        SettingCard {
            enabled: !page.ntp
            iconName: "view-calendar"
            title: i18n("Set the date and time by hand")
            subtitle: page.ntp ? i18n("Switch off the automatic time first") : ""
            chevron: false
            QQC2.Button {
                text: i18n("Change…")
                onClicked: setDialog.open()
            }
        }

        SectionLabel { text: i18n("Time zone") }
        SettingCard {
            iconName: "globe"
            title: i18n("Time zone")
            subtitle: page.zoneText(page.zone)
            onClicked: page.level = "zones"
        }

        SectionLabel { text: i18n("Formats") }
        SettingCard {
            iconName: "globe"
            title: i18n("How dates and times are written")
            subtitle: i18n("Language, date and number formats, 24-hour clock")
            onClicked: page.moduleClicked("@region")
        }
    }

    // ---- Time zones --------------------------------------------------------
    ColumnLayout {
        visible: page.level === "zones"
        spacing: 4
        Layout.fillWidth: true
        QQC2.TextField {
            id: zoneSearch
            Layout.fillWidth: true
            placeholderText: i18n("Search for a city or region")
            Accessible.name: placeholderText
        }
        Repeater {
            model: {
                if (page.level !== "zones") return [];
                const q = zoneSearch.text.trim().toLowerCase().replace(/ /g, "_");
                return page.zones.filter(z => q === "" || z.toLowerCase().indexOf(q) >= 0).slice(0, 120);
            }
            delegate: SettingCard {
                required property string modelData
                iconName: modelData === page.zone ? "checkmark" : ""
                title: page.zoneText(modelData)
                chevron: false
                onClicked: { page.setZone(modelData); page.level = ""; }
            }
        }
        QQC2.Label {
            visible: zoneSearch.text.trim() === ""
            text: i18n("Search to see all %1 time zones.", page.zones.length)
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
    }

    FormDialog {
        id: setDialog
        title: i18n("Set the date and time")
        acceptText: i18n("Set")
        onAboutToShow: {
            const d = new Date();
            year.value = d.getFullYear(); month.value = d.getMonth() + 1; day.value = d.getDate();
            hour.value = d.getHours(); minute.value = d.getMinutes();
        }
        onAccepted: {
            const d = new Date(year.value, month.value - 1, day.value, hour.value, minute.value, 0);
            // timedated takes microseconds since 1970 (UTC)
            Sys.callAsync("system", page.td, page.tdPath, page.td, "SetTime", [d.getTime() * 1000, false, true]);
            later.restart();
        }
        QQC2.Label { text: i18n("Date (day, month, year)") }
        RowLayout {
            QQC2.SpinBox { id: day; from: 1; to: new Date(year.value, month.value, 0).getDate(); editable: true; Accessible.name: i18n("Day") }
            QQC2.SpinBox { id: month; from: 1; to: 12; editable: true; Accessible.name: i18n("Month") }
            QQC2.SpinBox { id: year; from: 1970; to: 2200; editable: true; textFromValue: v => String(v); Accessible.name: i18n("Year") }
        }
        QQC2.Label { text: i18n("Time (hours, minutes)") }
        RowLayout {
            QQC2.SpinBox { id: hour; from: 0; to: 23; editable: true; Accessible.name: i18n("Hours") }
            QQC2.SpinBox { id: minute; from: 0; to: 59; editable: true; textFromValue: v => (v < 10 ? "0" : "") + v; Accessible.name: i18n("Minutes") }
        }
    }
}
