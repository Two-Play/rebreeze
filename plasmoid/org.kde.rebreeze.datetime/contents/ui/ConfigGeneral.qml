/*
    Configuration page "General". The cfg_ properties are bound to the keys of
    contents/config/main.xml by Plasma; "Apply" writes them back.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page

    property alias cfg_showDate: showDate.checked
    property bool cfg_showDateDefault: true
    property string cfg_dateFormat: "short"
    property string cfg_dateFormatDefault: "short"
    property alias cfg_customDateFormat: customFormat.text
    property string cfg_customDateFormatDefault: "ddd d MMM"
    property alias cfg_showSeconds: showSeconds.checked
    property bool cfg_showSecondsDefault: false
    property string cfg_hourFormat: "locale"
    property string cfg_hourFormatDefault: "locale"
    property alias cfg_showWeekNumbers: showWeekNumbers.checked
    property bool cfg_showWeekNumbersDefault: false
    property var cfg_enabledCalendarPlugins: []
    property var cfg_enabledCalendarPluginsDefault: ["holidaysevents"]

    // a sample of each format, written like the panel writes it
    Clock { id: clock; running: false; hourFormat: page.cfg_hourFormat }
    readonly property var dateFormats: [
        { value: "short", text: i18n("Short") },
        { value: "long", text: i18n("Long") },
        { value: "weekday", text: i18n("With the weekday") },
        { value: "iso", text: i18n("ISO 8601") },
        { value: "custom", text: i18n("Custom") }
    ]
    readonly property var hourFormats: [
        { value: "locale", text: i18n("As in the region settings") },
        { value: "24", text: i18n("24 hours") },
        { value: "12", text: i18n("12 hours (AM/PM)") }
    ]
    function indexOf(list, value) {
        for (let i = 0; i < list.length; ++i)
            if (list[i].value === value)
                return i;
        return 0;
    }

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: showDate
            Kirigami.FormData.label: i18n("Panel:")
            text: i18n("Show the date below the time")
        }
        QQC2.ComboBox {
            id: dateFormat
            Kirigami.FormData.label: i18n("Date format:")
            enabled: showDate.checked
            model: page.dateFormats.map(f => f.value === "custom" ? f.text
                                             : i18nc("name of a date format (example)", "%1 (%2)", f.text, clock.dateText(clock.now, f.value, "")))
            currentIndex: page.indexOf(page.dateFormats, page.cfg_dateFormat)
            onActivated: index => page.cfg_dateFormat = page.dateFormats[index].value
            Accessible.name: i18n("Date format")
        }
        QQC2.TextField {
            id: customFormat
            Kirigami.FormData.label: i18n("Custom format:")
            visible: page.cfg_dateFormat === "custom"
            enabled: showDate.checked
            placeholderText: "ddd d MMM"
            Accessible.name: i18n("Custom date format")
        }
        QQC2.Label {
            visible: customFormat.visible
            text: i18n("Now: %1 (d day, M month, y year; dddd and MMMM write the names in full)",
                       clock.dateText(clock.now, "custom", customFormat.text))
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.ComboBox {
            id: hourFormat
            Kirigami.FormData.label: i18n("Time:")
            model: page.hourFormats.map(f => f.text)
            currentIndex: page.indexOf(page.hourFormats, page.cfg_hourFormat)
            onActivated: index => page.cfg_hourFormat = page.hourFormats[index].value
            Accessible.name: i18n("Time format")
        }
        QQC2.CheckBox {
            id: showSeconds
            text: i18n("Show seconds in the panel")
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.CheckBox {
            id: showWeekNumbers
            Kirigami.FormData.label: i18n("Calendar:")
            text: i18n("Show week numbers")
        }

        // Plasma's calendar plugins, if the module is there
        Loader {
            id: plugins
            Kirigami.FormData.label: item && item.count > 0 ? i18n("Events from:") : ""
            Kirigami.FormData.labelAlignment: Qt.AlignTop
            visible: status === Loader.Ready && item.count > 0
            source: "ConfigPlugins.qml"
            onLoaded: {
                item.enabledIds = Qt.binding(() => page.cfg_enabledCalendarPlugins);
                item.changed.connect(list => page.cfg_enabledCalendarPlugins = list);
            }
        }
    }
}
