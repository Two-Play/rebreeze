/*
    The settings as cards, like every ReBreeze app: week numbers and the
    first hour of the day, what a new event starts with, the holidays'
    region, the theme and the own title bar, what happens in the
    background, where the calendars are kept, and the keys.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "settingsPage"

    required property var host

    PageTitle {
        title: i18n("Settings")
        QQC2.Button {
            objectName: "backToCalendar"
            text: i18n("Back to the calendar")
            icon.name: "go-previous"
            onClicked: page.host.openPage("calendar")
        }
    }

    SectionLabel { text: i18n("Views"); first: true }
    SwitchCard {
        objectName: "weekNumbers"
        iconName: "view-calendar-week"
        title: i18n("Week numbers")
        subtitle: i18n("In the month and the week view")
        isOn: Config.weekNumbers
        onSwitched: on => Config.weekNumbers = on
    }
    ComboCard {
        objectName: "dayStartsAt"
        iconName: "clock-symbolic"
        title: i18n("The day starts at")
        subtitle: i18n("The week and the day view show this hour first")
        model: {
            const list = [];
            for (let h = 0; h < 24; ++h) list.push({ text: Dates.hourText(h), value: h });
            return list;
        }
        value: Config.dayStartsAt
        onActivated: v => Config.dayStartsAt = v
    }
    SettingCard {
        iconName: "preferences-desktop-locale"
        title: i18n("First day of the week and time format")
        subtitle: i18nc("%1: a weekday, %2: a time", "From the region settings: %1, %2", Dates.dayName(Dates.firstDayOfWeek, false), Dates.timeText(13 * 60 + 30))
        chevron: false
    }

    SectionLabel { text: i18n("New events") }
    ComboCard {
        objectName: "defaultCalendar"
        iconName: "view-calendar"
        title: i18n("Calendar")
        model: Store.calendars.filter(c => !c.readOnly).map(c => ({ text: c.name, value: c.id }))
        value: Store.writableCalendar(Config.defaultCalendar)
        onActivated: v => Config.defaultCalendar = v
    }
    ComboCard {
        objectName: "defaultDuration"
        iconName: "chronometer"
        title: i18n("Length")
        model: [{ text: i18n("30 minutes"), value: 30 }, { text: i18n("45 minutes"), value: 45 }, { text: i18n("1 hour"), value: 60 },
                { text: i18n("90 minutes"), value: 90 }, { text: i18n("2 hours"), value: 120 }]
        value: Config.defaultDuration
        onActivated: v => Config.defaultDuration = v
    }
    ComboCard {
        objectName: "defaultReminder"
        iconName: "appointment-reminder"
        title: i18n("Reminder")
        model: [{ text: i18n("No reminder"), value: -1 }, { text: i18n("At the start"), value: 0 }, { text: i18n("5 minutes before"), value: 5 },
                { text: i18n("10 minutes before"), value: 10 }, { text: i18n("15 minutes before"), value: 15 },
                { text: i18n("30 minutes before"), value: 30 }, { text: i18n("1 hour before"), value: 60 }, { text: i18n("1 day before"), value: 1440 }]
        value: Config.defaultReminder
        onActivated: v => Config.defaultReminder = v
    }

    SectionLabel { text: i18n("Holidays"); visible: Store.holidaysAvailable }
    ComboCard {
        objectName: "holidayRegion"
        visible: Store.holidaysAvailable
        iconName: "view-calendar-special-occasion"
        title: i18n("Holidays of")
        subtitle: i18n("Shown as a calendar of their own, which can be hidden in the sidebar")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: [{ text: i18n("None"), value: "" }].concat(Store.holidayRegions.map(r => ({ text: r.name, value: r.code })))
        value: Store.holidayRegion
        onActivated: v => Store.holidayRegion = v
    }

    SectionLabel { text: i18n("Reminders") }
    Notice {
        objectName: "backgroundNotice"
        Layout.fillWidth: true
        type: System.backgroundInstalled ? "info" : "warning"
        text: System.backgroundInstalled
              ? i18n("Reminders are also shown while this window is closed: the calendar's background part starts with every session.")
              : i18n("Reminders are only shown while this window is open. “./calendar.sh install” sets up the background part that shows them at any time.")
    }

    SectionLabel { text: i18n("Appearance") }
    ComboCard {
        objectName: "theme"
        visible: System.canTheme()
        iconName: "preferences-desktop-theme-global"
        title: i18n("Theme")
        model: [{ text: i18n("As the system"), value: "system" }, { text: i18n("Light"), value: "light" }, { text: i18n("Dark"), value: "dark" }]
        value: Config.theme
        onActivated: v => Config.theme = v
    }
    SwitchCard {
        objectName: "ownTitleBar"
        iconName: "window"
        title: i18n("Own title bar")
        subtitle: i18n("The window draws its title bar itself, in the look of the app")
        isOn: Config.ownTitleBar
        onSwitched: on => Config.ownTitleBar = on
    }

    SectionLabel { text: i18n("Storage") }
    SettingCard {
        objectName: "folder"
        iconName: "folder"
        title: i18n("Calendars are files")
        subtitle: i18nc("%1: a folder", "One iCalendar file (.ics) per calendar in %1. A file put there shows up as a calendar; no account is needed.", Store.folder)
        chevron: false
    }

    SectionLabel { text: i18n("Keyboard") }
    Card {
        objectName: "shortcuts"
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: [
                { label: i18n("Month, week, day, agenda"), value: "1, 2, 3, 4" },
                { label: i18n("Today"), value: "T" },
                { label: i18n("Back and forward"), value: i18n("Page Up, Page Down") },
                { label: i18n("Choose a day or a time"), value: i18n("Arrow keys") },
                { label: i18n("New event"), value: i18n("Ctrl+N, or Enter on a day") },
                { label: i18n("Go through the events"), value: i18n("Tab") },
                { label: i18n("Edit, details, delete an event"), value: i18n("Enter, Space, Delete") },
                { label: i18n("Move an event, change its length"), value: i18n("Ctrl+arrows, Ctrl+Shift+Up/Down") },
                { label: i18n("Search, undo"), value: "Ctrl+F, Ctrl+Z" }]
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
        iconName: "view-calendar"
        maskIcon: false
        title: i18n("Calendar")
        subtitle: i18n("ReBreeze calendar, version %1. Events in a month, week, day and agenda view, with reminders.", Qt.application.version)
        chevron: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
