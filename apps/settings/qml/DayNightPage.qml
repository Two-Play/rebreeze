/*
    Own page "Day and night": switch between a light and a dark global
    theme by itself, and when day and night begin (by the location or at
    set hours). The times are kept in knighttimerc and also used by the
    night light; the themes in kdeglobals, like in the KDE modules.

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
    title: i18n("Day and night")

    readonly property string rc: "knighttimerc"
    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    readonly property bool automatic: get("kdeglobals", "KDE", "AutomaticLookAndFeel", false) === true
    readonly property string source: String(get(rc, "General", "Source", "Location"))
    readonly property var themes: Sys.lookAndFeels().map(t => ({ value: t.id, text: t.name }))
    function times() {
        const list = [];
        for (let h = 0; h < 24; ++h)
            for (const m of ["00", "30"])
                list.push({ value: String(h).padStart(2, "0") + ":" + m + ":00", text: String(h).padStart(2, "0") + ":" + m });
        return list;
    }

    SectionLabel { first: true; text: i18n("Light and dark") }
    ExpanderCard {
        iconName: "lighttable"
        title: i18n("Switch between light and dark by itself")
        subtitle: i18n("Light during the day, dark at night")
        switchable: true
        isOn: page.automatic
        expanded: page.automatic
        onSwitched: on => { Sys.write("kdeglobals", "KDE", "AutomaticLookAndFeel", on); expanded = on; }
        ComboCard {
            enabled: page.automatic
            title: i18n("Theme for the day")
            model: page.themes
            value: String(page.get("kdeglobals", "KDE", "DefaultLightLookAndFeel", "org.kde.breeze.desktop"))
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => Sys.write("kdeglobals", "KDE", "DefaultLightLookAndFeel", v)
        }
        ComboCard {
            enabled: page.automatic
            title: i18n("Theme for the night")
            model: page.themes
            value: String(page.get("kdeglobals", "KDE", "DefaultDarkLookAndFeel", "org.kde.breezedark.desktop"))
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => Sys.write("kdeglobals", "KDE", "DefaultDarkLookAndFeel", v)
        }
        SwitchCard {
            enabled: page.automatic
            title: i18n("Only switch when the computer is idle")
            subtitle: i18n("Does not change the look while you work")
            isOn: page.get("kdeglobals", "KDE", "AutomaticLookAndFeelOnIdle", true) === true
            onSwitched: on => Sys.write("kdeglobals", "KDE", "AutomaticLookAndFeelOnIdle", on)
        }
    }

    SectionLabel { text: i18n("Day and night times") }
    ComboCard {
        iconName: "clock"
        title: i18n("When night begins")
        subtitle: i18n("Also used by the night light")
        model: [
            { value: "Location", text: i18n("Sunset to sunrise") },
            { value: "Times", text: i18n("Set hours") }
        ]
        value: page.source
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => Sys.write(page.rc, "General", "Source", v)
    }
    ExpanderCard {
        visible: page.source === "Times"
        iconName: "chronometer"
        title: i18n("Hours")
        subtitle: String(page.get(page.rc, "Times", "SunsetStart", "18:00:00")).slice(0, 5) + " – " + String(page.get(page.rc, "Times", "SunriseStart", "06:00:00")).slice(0, 5)
        expanded: true
        ComboCard {
            title: i18n("Night begins")
            model: page.times()
            value: String(page.get(page.rc, "Times", "SunsetStart", "18:00:00"))
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => Sys.write(page.rc, "Times", "SunsetStart", v)
        }
        ComboCard {
            title: i18n("Day begins")
            model: page.times()
            value: String(page.get(page.rc, "Times", "SunriseStart", "06:00:00"))
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => Sys.write(page.rc, "Times", "SunriseStart", v)
        }
        ComboCard {
            title: i18n("Transition")
            model: [
                { value: 300, text: i18n("5 minutes") },
                { value: 900, text: i18n("15 minutes") },
                { value: 1800, text: i18n("30 minutes") },
                { value: 3600, text: i18n("1 hour") }
            ]
            value: Number(page.get(page.rc, "Times", "TransitionDuration", 1800))
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => Sys.write(page.rc, "Times", "TransitionDuration", v)
        }
    }
    SwitchCard {
        visible: page.source === "Location"
        iconName: "mark-location"
        title: i18n("Find the location by itself")
        subtitle: i18n("Needs location services; otherwise the KDE module takes coordinates")
        isOn: page.get(page.rc, "Location", "Automatic", true) === true
        onSwitched: on => Sys.write(page.rc, "Location", "Automatic", on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "redshift-status-on"
        title: i18n("Night light")
        subtitle: i18n("Warmer colours in the evening")
        onClicked: page.moduleClicked("@nightlight")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Coordinates on a map and the complete KDE module")
        onClicked: page.moduleClicked("kcm_nighttime")
    }
}
