/*
    A new event or the changes to one: title, all day or from/to, the
    calendar, the place, how it repeats (every day, week on chosen days,
    month or year; for ever, until a day or a number of times), the
    reminder and notes.

    For one event of a series the window asks afterwards whether the
    change is for this one, this and the following or all (ScopeDialog);
    this dialog only hands the data on (saveRequested).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "eventDialog"

    // what Store.event or Store.blank gave; the fields below are the form
    property var source: ({})
    property bool isNew: true
    property bool allDay: false
    property string calendarId: ""
    property string freq: "none"
    property int interval: 1
    property var days: []
    property string ends: "never"
    property int count: 10
    property int reminder: -1
    readonly property bool series: !isNew && source.repeating === true
    // a rule from a file that the form cannot show: kept as it is
    readonly property bool customRule: freq === "custom"
    readonly property string problem: {
        if (!startDate.valid || !endDate.valid || (!allDay && (!startTime.valid || !endTime.valid))) return i18n("The date or the time is not valid.");
        if (endDate.day < startDate.day || (!allDay && endDate.day === startDate.day && endTime.minute < startTime.minute))
            return i18n("The event ends before it starts.");
        if (freq !== "none" && ends === "until" && (!untilDate.valid || untilDate.day < startDate.day)) return i18n("The repetition ends before the event starts.");
        if (calendarId === "") return i18n("There is no calendar that can be changed. Add one first.");
        return "";
    }
    signal saveRequested(var data)
    signal deleteRequested(var data)

    readonly property alias titleField: titleField
    readonly property alias startDate: startDate
    readonly property alias endDate: endDate
    readonly property alias startTime: startTime
    readonly property alias endTime: endTime
    readonly property alias untilDate: untilDate
    readonly property alias placeField: placeField
    readonly property alias notesField: notesField

    title: isNew ? i18n("New event") : i18n("Edit event")
    acceptText: i18n("Save")
    acceptIcon: "document-save"
    acceptEnabled: problem === ""
    otherText: isNew ? "" : i18n("Delete")
    otherIcon: "edit-delete"
    // the width of the window it is in
    property real room: 800
    contentWidth: Math.min(Kirigami.Units.gridUnit * 28, room - Kirigami.Units.gridUnit * 3)

    readonly property var writableCalendars: Store.calendars.filter(c => !c.readOnly)
    readonly property var reminderChoices: [
        { value: -1, text: i18n("No reminder") }, { value: 0, text: i18n("At the start") },
        { value: 5, text: i18n("5 minutes before") }, { value: 10, text: i18n("10 minutes before") },
        { value: 15, text: i18n("15 minutes before") }, { value: 30, text: i18n("30 minutes before") },
        { value: 60, text: i18n("1 hour before") }, { value: 120, text: i18n("2 hours before") },
        { value: 1440, text: i18n("1 day before") }, { value: 2880, text: i18n("2 days before") },
        { value: 10080, text: i18n("1 week before") }]
    function withOwn(choices, value, text) {
        return choices.some(c => c.value === value) ? choices : choices.concat([{ value: value, text: text }]);
    }

    function load(data) {
        source = data;
        isNew = data.isNew === true;
        titleField.text = data.title;
        placeField.text = data.location;
        notesField.text = data.notes;
        allDay = data.allDay;
        startDate.day = data.startDay;
        endDate.day = data.endDay;
        startTime.minute = data.allDay ? 9 * 60 : data.startMinute;
        endTime.minute = data.allDay ? 10 * 60 : data.endMinute;
        calendarId = data.calendarId;
        reminder = data.reminder;
        const r = data.repeat;
        freq = r.freq;
        interval = r.interval;
        days = r.days.slice();
        ends = r.ends;
        count = r.count;
        untilDate.day = r.until !== "" ? r.until : Dates.addMonths(data.startDay, 3);
        startDate.show(); endDate.show(); startTime.show(); endTime.show(); untilDate.show();
    }
    function openWith(data) {
        load(data);
        open();
    }
    function collect() {
        const d = Object.assign({}, source);
        d.title = titleField.text;
        d.location = placeField.text;
        d.notes = notesField.text;
        d.allDay = allDay;
        d.startDay = startDate.day;
        d.endDay = endDate.day;
        d.startMinute = startTime.minute;
        d.endMinute = endTime.minute;
        d.originalCalendarId = source.calendarId;
        d.calendarId = calendarId;
        d.reminder = reminder;
        d.repeat = { freq: freq, interval: interval, days: days, ends: ends, until: untilDate.day, count: count };
        if (isNew) d.uid = "";
        return d;
    }
    // the end follows the start: the event keeps its length
    function startMoved(oldDay, oldMinute) {
        endDate.day = Dates.addDays(endDate.day, Dates.daysBetween(oldDay, startDate.day));
        if (!allDay) {
            let end = endTime.minute + (startTime.minute - oldMinute);
            if (end >= 24 * 60) { end = 24 * 60 - 5; }
            if (end < 0) end = 0;
            endTime.minute = end;
            endTime.show();
        }
        endDate.show();
    }

    onOpened: {
        titleField.forceActiveFocus();
        titleField.selectAll();
    }
    onAccepted: saveRequested(collect())
    onOther: deleteRequested(source)

    QQC2.TextField {
        id: titleField
        objectName: "titleField"
        Layout.fillWidth: true
        placeholderText: i18n("Title")
        Accessible.name: i18n("Title")
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
        maximumLength: 500
    }

    GridLayout {
        Layout.fillWidth: true
        columns: dialog.contentWidth < Kirigami.Units.gridUnit * 22 ? 1 : 2
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.smallSpacing

        QQC2.Label { text: i18n("All day"); color: Style.subText; visible: parent.columns === 2 }
        QQC2.Switch {
            id: allDaySwitch
            objectName: "allDay"
            text: parent.columns === 1 ? i18n("All day") : ""
            Accessible.name: i18n("All day")
            checked: dialog.allDay
            onToggled: dialog.allDay = checked
        }

        QQC2.Label { text: i18n("Starts"); color: Style.subText }
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            DateField {
                id: startDate
                objectName: "startDate"
                name: i18n("Start date")
                Layout.fillWidth: true
                property string before: day
                onEdited: d => { dialog.startMoved(before, startTime.minute); before = d; }
                onDayChanged: if (!input.activeFocus) before = day
            }
            TimeField {
                id: startTime
                objectName: "startTime"
                visible: !dialog.allDay
                Accessible.name: i18n("Start time")
                property int before: minute
                onEdited: m => { dialog.startMoved(startDate.day, before); before = m; }
                onMinuteChanged: if (!activeFocus) before = minute
            }
        }

        QQC2.Label { text: i18n("Ends"); color: Style.subText }
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            DateField {
                id: endDate
                objectName: "endDate"
                name: i18n("End date")
                Layout.fillWidth: true
            }
            TimeField {
                id: endTime
                objectName: "endTime"
                visible: !dialog.allDay
                Accessible.name: i18n("End time")
            }
        }

        QQC2.Label { text: i18n("Calendar"); color: Style.subText }
        QQC2.ComboBox {
            id: calendarBox
            objectName: "calendarBox"
            Layout.fillWidth: true
            Accessible.name: i18n("Calendar")
            model: dialog.writableCalendars
            textRole: "name"
            valueRole: "id"
            currentIndex: Math.max(0, dialog.writableCalendars.findIndex(c => c.id === dialog.calendarId))
            onActivated: dialog.calendarId = currentValue
        }

        QQC2.Label { text: i18n("Place"); color: Style.subText }
        QQC2.TextField {
            id: placeField
            objectName: "placeField"
            Layout.fillWidth: true
            Accessible.name: i18n("Place")
            maximumLength: 500
        }

        QQC2.Label { text: i18n("Repeats"); color: Style.subText }
        QQC2.ComboBox {
            id: freqBox
            objectName: "freqBox"
            Layout.fillWidth: true
            Accessible.name: i18n("Repeats")
            // one event of a series: the rule belongs to the series
            enabled: !dialog.source.exception
            model: dialog.withOwn([{ value: "none", text: i18n("Does not repeat") }, { value: "daily", text: i18n("Every day") },
                                   { value: "weekly", text: i18n("Every week") }, { value: "monthly", text: i18n("Every month") },
                                   { value: "yearly", text: i18n("Every year") }], dialog.freq, i18n("By a rule of its own (kept as it is)"))
            textRole: "text"
            valueRole: "value"
            currentIndex: Math.max(0, model.findIndex(c => c.value === dialog.freq))
            onActivated: {
                dialog.freq = currentValue;
                if (dialog.freq === "weekly" && dialog.days.length === 0) dialog.days = [Dates.dayOfWeek(startDate.day)];
            }
        }

        // how often and until when
        Item { visible: repeatDetails.visible && parent.columns === 2; implicitWidth: 1; implicitHeight: 1 }
        ColumnLayout {
            id: repeatDetails
            objectName: "repeatDetails"
            visible: dialog.freq !== "none" && !dialog.customRule && freqBox.enabled
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Label { text: i18nc("Every [2] weeks: before the number", "Every") }
                QQC2.SpinBox {
                    objectName: "interval"
                    from: 1
                    to: 99
                    value: dialog.interval
                    onValueModified: dialog.interval = value
                    Accessible.name: i18n("Repeat every so many days, weeks, months or years")
                }
                QQC2.Label {
                    text: dialog.freq === "daily" ? i18ncp("Every [2] days: after the number", "day", "days", dialog.interval)
                        : dialog.freq === "weekly" ? i18ncp("Every [2] weeks: after the number", "week", "weeks", dialog.interval)
                        : dialog.freq === "monthly" ? i18ncp("Every [2] months: after the number", "month", "months", dialog.interval)
                        : i18ncp("Every [2] years: after the number", "year", "years", dialog.interval)
                }
            }
            // the days of the week
            Flow {
                visible: dialog.freq === "weekly"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: 7
                    QQC2.Button {
                        required property int index
                        readonly property int weekday: (Dates.firstDayOfWeek - 1 + index) % 7 + 1
                        objectName: "weekday-" + weekday
                        text: Dates.dayName(weekday, true)
                        Accessible.name: Dates.dayName(weekday, false)
                        checkable: true
                        checked: dialog.days.indexOf(weekday) >= 0
                        onToggled: {
                            const d = dialog.days.filter(x => x !== weekday);
                            if (checked) d.push(weekday);
                            d.sort();
                            dialog.days = d;
                        }
                    }
                }
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Layout.fillWidth: true
                QQC2.ComboBox {
                    id: endsBox
                    objectName: "endsBox"
                    Accessible.name: i18n("The repetition ends")
                    model: [{ value: "never", text: i18n("For ever") }, { value: "until", text: i18n("Until") }, { value: "count", text: i18n("A number of times") }]
                    textRole: "text"
                    valueRole: "value"
                    currentIndex: Math.max(0, model.findIndex(c => c.value === dialog.ends))
                    onActivated: dialog.ends = currentValue
                }
                DateField {
                    id: untilDate
                    objectName: "untilDate"
                    name: i18n("Last day of the repetition")
                    visible: dialog.ends === "until"
                    Layout.fillWidth: true
                }
                QQC2.SpinBox {
                    objectName: "count"
                    visible: dialog.ends === "count"
                    from: 1
                    to: 999
                    value: dialog.count
                    onValueModified: dialog.count = value
                    Accessible.name: i18n("Number of times")
                }
                Item { Layout.fillWidth: true; visible: dialog.ends !== "until" }
            }
        }

        QQC2.Label { text: i18n("Reminder"); color: Style.subText }
        QQC2.ComboBox {
            objectName: "reminderBox"
            Layout.fillWidth: true
            Accessible.name: i18n("Reminder")
            model: dialog.withOwn(dialog.reminderChoices, dialog.reminder, i18np("1 minute before", "%1 minutes before", dialog.reminder))
            textRole: "text"
            valueRole: "value"
            currentIndex: Math.max(0, model.findIndex(c => c.value === dialog.reminder))
            onActivated: dialog.reminder = currentValue
        }
    }

    QQC2.Label {
        objectName: "zoneNote"
        visible: !!dialog.source.zone
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Style.subText
        font: Kirigami.Theme.smallFont
        text: i18nc("%1: a time zone such as America/New_York", "Planned in the time zone %1; the times here are yours.", dialog.source.zone || "")
    }

    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 5
        QQC2.TextArea {
            id: notesField
            objectName: "notesField"
            placeholderText: i18n("Notes")
            Accessible.name: i18n("Notes")
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            // Tab goes on to the buttons, as in every form
            KeyNavigation.priority: KeyNavigation.BeforeItem
            KeyNavigation.tab: nextItemInFocusChain(true)
        }
    }

    QQC2.Label {
        objectName: "problem"
        visible: dialog.problem !== ""
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Style.negative
        text: dialog.problem
        Accessible.role: Accessible.AlertMessage
    }
}
