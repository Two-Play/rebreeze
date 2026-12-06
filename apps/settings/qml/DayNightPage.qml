/*
    Own page "Day and night", replaces the KDE module kcm_nighttime: when
    day and night begin, by the location (found by itself, or picked from
    a city list or a world map, or typed in) or
    at set hours with a transition, used by the night light, dynamic
    wallpapers and the light/dark switch. Values in knighttimerc like in
    the KDE module. Also the switch between a light and a dark global theme
    by itself (kdeglobals), which uses the same times.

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
    readonly property bool autoLocation: get(rc, "Location", "Automatic", true) === true
    readonly property var themes: Sys.lookAndFeels().map(t => ({ value: t.id, text: t.name }))
    // every quarter of an hour, and the stored time if it is another one
    function times(current) {
        const list = [];
        for (let h = 0; h < 24; ++h)
            for (const m of ["00", "15", "30", "45"])
                list.push({ value: String(h).padStart(2, "0") + ":" + m + ":00", text: String(h).padStart(2, "0") + ":" + m });
        if (current && !list.some(t => t.value === current)) {
            list.push({ value: current, text: current.slice(0, 5) });
            list.sort((a, b) => a.value.localeCompare(b.value));
        }
        return list;
    }
    // "HH:MM:SS" → minutes of the day
    function minutes(t) {
        const p = String(t).split(":");
        return Number(p[0]) * 60 + Number(p[1] || 0);
    }
    readonly property string sunset: String(get(rc, "Times", "SunsetStart", "18:00:00"))
    readonly property string sunrise: String(get(rc, "Times", "SunriseStart", "06:00:00"))
    readonly property int transition: Number(get(rc, "Times", "TransitionDuration", 1800))
    // like the KDE module: sunrise and sunset (each with its transition)
    // must not overlap
    readonly property bool overlapping: {
        const day = minutes(sunset) - minutes(sunrise);
        const span = transition / 60;
        return day < span || (24 * 60 - day) < span;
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
        SpinCard {
            enabled: page.automatic && page.get("kdeglobals", "KDE", "AutomaticLookAndFeelOnIdle", true) === true
            title: i18n("Idle for at least")
            from: 1
            to: 3600
            suffix: " " + i18nc("seconds", "s")
            value: Number(page.get("kdeglobals", "KDE", "AutomaticLookAndFeelIdleInterval", 5))
            onChanged: v => Sys.write("kdeglobals", "KDE", "AutomaticLookAndFeelIdleInterval", v)
        }
    }

    SectionLabel { text: i18n("Sunrise and sunset") }
    QQC2.Label {
        text: i18n("The night light, dynamic wallpapers and the light/dark switch follow these times.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    RadioCard {
        objectName: "source"
        iconName: "clock"
        title: i18n("When night begins")
        model: [
            { value: "Location", text: i18n("By the location"), subtitle: i18n("The real sunrise and sunset where you are") },
            { value: "Times", text: i18n("At set hours"), subtitle: i18n("The same times every day") }
        ]
        value: page.source
        onActivated: v => Sys.write(page.rc, "General", "Source", v)
    }

    // ---- Set hours -----------------------------------------------------
    ExpanderCard {
        visible: page.source === "Times"
        iconName: "chronometer"
        title: i18n("Hours")
        subtitle: i18n("Day from %1, night from %2", page.sunrise.slice(0, 5), page.sunset.slice(0, 5))
        expanded: true
        ComboCard {
            objectName: "sunrise"
            title: i18n("Day begins")
            model: page.times(page.sunrise)
            value: page.sunrise
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => Sys.write(page.rc, "Times", "SunriseStart", v)
        }
        ComboCard {
            objectName: "sunset"
            title: i18n("Night begins")
            model: page.times(page.sunset)
            value: page.sunset
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => Sys.write(page.rc, "Times", "SunsetStart", v)
        }
        SpinCard {
            objectName: "transition"
            title: i18n("Transition")
            subtitle: i18n("How long the change takes")
            from: 1; to: 600
            suffix: " " + i18n("min")
            value: Math.round(page.transition / 60)
            onChanged: v => Sys.write(page.rc, "Times", "TransitionDuration", v * 60)
        }
    }
    Notice {
        visible: page.source === "Times" && page.overlapping
        type: "warning"
        text: i18n("Sunrise and sunset are too close together for this transition.")
    }

    // ---- Location ------------------------------------------------------
    RadioCard {
        visible: page.source === "Location"
        iconName: "mark-location"
        title: i18n("Location")
        model: [
            { value: true, text: i18n("Find it by itself"), subtitle: i18n("With the location service (GeoClue), updated from time to time") },
            { value: false, text: i18n("Use this location"), subtitle: i18n("Chosen on the map, by a city or typed in") }
        ]
        value: page.autoLocation
        onActivated: v => Sys.write(page.rc, "Location", "Automatic", v)
    }
    ExpanderCard {
        visible: page.source === "Location" && !page.autoLocation
        iconName: "globe"
        title: i18n("Coordinates")
        subtitle: i18n("%1°, %2°", Number(page.get(page.rc, "Location", "Latitude", "0")).toFixed(2), Number(page.get(page.rc, "Location", "Longitude", "0")).toFixed(2))
        expanded: true
        InputLocationPicker {
            objectName: "locationPicker"
            latitude: Number(page.get(page.rc, "Location", "Latitude", "0")) || 0
            longitude: Number(page.get(page.rc, "Location", "Longitude", "0")) || 0
            onPicked: (lat, lon) => {
                Sys.write(page.rc, "Location", "Latitude", lat);
                Sys.write(page.rc, "Location", "Longitude", lon);
            }
        }
        TextCard {
            objectName: "latitude"
            title: i18n("Latitude")
            subtitle: i18n("−90 (south) to 90 (north)")
            placeholder: "52.52"
            fieldWidth: Kirigami.Units.gridUnit * 7
            text: String(page.get(page.rc, "Location", "Latitude", "0"))
            onAccepted: t => {
                const v = Number(t.replace(",", "."));
                if (!isNaN(v) && v >= -90 && v <= 90) Sys.write(page.rc, "Location", "Latitude", v);
            }
        }
        TextCard {
            objectName: "longitude"
            title: i18n("Longitude")
            subtitle: i18n("−180 (west) to 180 (east)")
            placeholder: "13.40"
            fieldWidth: Kirigami.Units.gridUnit * 7
            text: String(page.get(page.rc, "Location", "Longitude", "0"))
            onAccepted: t => {
                const v = Number(t.replace(",", "."));
                if (!isNaN(v) && v >= -180 && v <= 180) Sys.write(page.rc, "Location", "Longitude", v);
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "redshift-status-on"
        title: i18n("Night light")
        subtitle: i18n("Warmer colours in the evening")
        onClicked: page.moduleClicked("@nightlight")
    }
}
