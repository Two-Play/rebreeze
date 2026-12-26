/*
    The settings as cards, like every ReBreeze app: the time format, the
    alarm sound, snooze and ring length; the theme and the own title bar;
    what happens in the background, during sleep and do not disturb; and
    what the app is.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "settingsPage"

    PageTitle {
        title: i18n("Settings")
    }

    SectionLabel { text: i18n("Time and alarms"); first: true }
    ComboCard {
        objectName: "timeFormat"
        iconName: "preferences-system-time"
        title: i18n("Time format")
        subtitle: Config.use24, i18n("Now: %1", Config.timeText(Clock.nowMs))
        model: [{ text: Config.languageUses24() ? i18n("Automatic (24 hours)") : i18n("Automatic (12 hours)"), value: 0 },
                { text: i18n("12 hours"), value: 12 }, { text: i18n("24 hours"), value: 24 }]
        value: Config.timeFormat
        onActivated: v => Config.timeFormat = v
    }
    ComboCard {
        objectName: "defaultSound"
        iconName: "audio-volume-high"
        title: i18n("Alarm sound")
        subtitle: i18n("Also for timers")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: {
            const list = [{ text: i18n("The system's alarm sound"), value: "" }];
            for (const s of System.sounds) list.push({ text: s.name, value: s.path });
            const d = Config.defaultSound;
            if (d !== "" && !System.sounds.some(s => s.path === d)) list.push({ text: System.soundName(d), value: d });
            list.push({ text: i18n("Choose a file…"), value: "\u0001file" });
            return list;
        }
        value: Config.defaultSound
        onActivated: v => {
            if (v === "\u0001file") soundFile.open();
            else Config.defaultSound = v;
        }
    }
    ComboCard {
        objectName: "snoozeLength"
        iconName: "chronometer-pause"
        title: i18n("Snooze")
        subtitle: i18n("For new alarms")
        model: [1, 3, 5, 10, 15, 20, 30].map(m => ({ text: i18np("1 minute", "%1 minutes", m), value: m }))
        value: Config.snoozeMinutes
        onActivated: v => Config.snoozeMinutes = v
    }
    ComboCard {
        objectName: "ringLength"
        iconName: "alarm-symbolic"
        title: i18n("Ring for")
        subtitle: i18n("An alarm nobody answers falls silent after this")
        model: [1, 5, 10, 15, 30].map(m => ({ text: i18np("1 minute", "%1 minutes", m), value: m }))
        value: Config.ringMinutes
        onActivated: v => Config.ringMinutes = v
    }

    SectionLabel { text: i18n("Appearance") }
    ComboCard {
        objectName: "theme"
        iconName: "color-management"
        title: i18n("Theme")
        model: [{ text: i18n("As the system"), value: "system" }, { text: i18n("Light"), value: "light" }, { text: i18n("Dark"), value: "dark" }]
        value: Config.theme
        onActivated: v => Config.theme = v
    }
    SwitchCard {
        objectName: "titleBarCard"
        iconName: "window"
        title: i18n("Own title bar")
        subtitle: i18n("The clock draws its title bar with rounded corners, instead of the system's")
        isOn: Config.ownTitleBar
        // after the click: the window is made anew with the other frame
        onSwitched: on => Qt.callLater(() => Config.ownTitleBar = on)
    }

    SectionLabel { text: i18n("When the window is closed") }
    SettingCard {
        objectName: "backgroundCard"
        iconName: System.background || System.backgroundInstalled ? "dialog-ok" : "dialog-warning"
        title: System.background ? i18n("Running in the background")
             : System.backgroundInstalled ? i18n("The background part is installed")
             : i18n("Alarms ring only while the clock is open")
        subtitle: System.background || System.backgroundInstalled
                  ? i18n("Alarms and timers ring with the window closed. Closing the window keeps the clock running.")
                  : i18n("Install the background part with “./clock.sh install” to hear alarms and timers with the window closed.")
        chevron: false
    }
    SettingCard {
        objectName: "sleepCard"
        iconName: "system-suspend"
        title: System.canWake ? i18n("Alarms wake the computer") : i18n("Alarms do not wake the computer")
        subtitle: System.canWake
                  ? i18n("The computer wakes from sleep for the next alarm or timer.")
                  : i18n("While the computer sleeps, nothing rings. When it wakes up, an alarm up to an hour late rings at once; one more than an hour late is shown as missed.")
        chevron: false
    }
    SettingCard {
        objectName: "dndCard"
        iconName: "notifications-disabled"
        title: System.doNotDisturb ? i18n("Do not disturb is on") : i18n("Do not disturb")
        subtitle: i18n("Alarms always ring. Timers and focus sessions only show a quiet notification while do not disturb is on.")
        chevron: false
    }

    SectionLabel { text: i18n("Keyboard") }
    Card {
        objectName: "shortcuts"
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: [
                { label: i18n("Alarms, Timer, Stopwatch, World clock, Focus"), value: "Ctrl+1 … Ctrl+5" },
                { label: i18n("Stopwatch: start or stop, lap, reset"), value: i18n("Space, L, R") },
                { label: i18n("Ringing alarm: snooze, dismiss"), value: i18n("S or Space, D or Esc") },
                { label: i18n("Close the window"), value: "Ctrl+W" }]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    text: parent.modelData.label
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 3
                }
                QQC2.Label {
                    text: parent.modelData.value.replace(/Ctrl/g, i18nc("the Control key", "Ctrl"))
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 2
                }
            }
        }
    }

    SectionLabel { text: i18n("About") }
    SettingCard {
        iconName: "preferences-system-time"
        maskIcon: false
        title: i18n("Clock")
        subtitle: i18n("ReBreeze clock, version %1. Alarms, timers, a stopwatch, a world clock and focus sessions.", Qt.application.version)
        chevron: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    Dialogs.FileDialog {
        id: soundFile
        title: i18n("Choose a sound")
        nameFilters: [i18n("Sounds (*.oga *.ogg *.opus *.wav *.flac *.mp3)"), i18n("All files (*)")]
        onAccepted: Config.defaultSound = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
    }
}
