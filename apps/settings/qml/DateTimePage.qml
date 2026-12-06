/*
    Own page "Date & time": the current time, automatic time (NTP) and the
    time zone through systemd-timedated (a password may be asked for), and
    the way dates and times are written (region module).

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

    readonly property string td: "org.freedesktop.timedate1"
    function prop(name) {
        Sys.revision;
        return Sys.prop("system", td, "/org/freedesktop/timedate1", td, name);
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

    // ---- Now -----------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: nowColumn.implicitHeight + Kirigami.Units.gridUnit * 1.6
        radius: Style.radius
        color: Style.card
        border.width: 1
        border.color: Style.cardBorder
        ColumnLayout {
            id: nowColumn
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 0.8
            anchors.leftMargin: Kirigami.Units.gridUnit
            spacing: 0
            QQC2.Label {
                text: Qt.formatTime(page.now, Qt.locale().timeFormat(Locale.ShortFormat).indexOf("AP") >= 0 || Qt.locale().timeFormat(Locale.ShortFormat).indexOf("ap") >= 0 ? "h:mm:ss AP" : "HH:mm:ss")
                font.pixelSize: Kirigami.Units.gridUnit * 2
                font.weight: Font.Light
            }
            QQC2.Label {
                text: Qt.formatDate(page.now, Qt.locale().dateFormat(Locale.LongFormat)) + "  ·  " + page.zone.replace(/_/g, " ")
                color: Style.subText
            }
        }
    }

    // ---- Time ----------------------------------------------------------
    SectionLabel { text: i18n("Time") }
    SwitchCard {
        visible: page.canNtp
        iconName: "clock"
        title: i18n("Set the time automatically")
        subtitle: page.ntp ? (page.synced ? i18n("Synchronised with a time server") : i18n("Waiting for the time server")) : i18n("Off")
        isOn: page.ntp
        onSwitched: on => {
            Sys.callAsync("system", page.td, "/org/freedesktop/timedate1", page.td, "SetNTP", [on, true]);
            later.restart();
        }
    }
    SettingCard {
        iconName: "globe"
        title: i18n("Time zone")
        chevron: false
        QQC2.ComboBox {
            wheelEnabled: false
            width: Kirigami.Units.gridUnit * 15
            model: page.zones
            currentIndex: page.zones.indexOf(page.zone)
            displayText: currentText.replace(/_/g, " ")
            onActivated: index => {
                Sys.callAsync("system", page.td, "/org/freedesktop/timedate1", page.td, "SetTimezone", [page.zones[index], true]);
                later.restart();
            }
            Accessible.name: i18n("Time zone")
        }
    }

    // ---- Formats -------------------------------------------------------
    SectionLabel { text: i18n("Formats") }
    SettingCard {
        iconName: "globe"
        title: i18n("Language and formats")
        subtitle: i18n("Language, date and number formats, 24-hour clock")
        onClicked: page.moduleClicked("@region")
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Set date and time by hand and the complete KDE module")
        onClicked: page.moduleClicked("kcm_clock")
    }
}
