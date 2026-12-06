/*
    "Hearing" part of the Accessibility page: the system bell (the sound
    apps make for an error), a sound of your own for it and a visible
    bell that flashes or inverts the screen. kaccessrc [Bell] like in the
    KDE module; kaccess and KWin's bell effect read it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: part
    required property var page
    spacing: 4
    Layout.fillWidth: true

    function bell(key, fallback) { return page.access("Bell", key, fallback); }
    readonly property bool audible: bell("SystemBell", true) === true
    readonly property bool custom: bell("ArtsBell", false) === true
    readonly property bool visual: bell("VisibleBell", false) === true

    SectionLabel { text: i18n("Hearing") }
    ExpanderCard {
        iconName: "audio-volume-high"
        title: i18n("Bell sound")
        subtitle: i18n("Apps ring the bell when something goes wrong")
        switchable: true
        isOn: part.audible
        onSwitched: on => part.page.setAccess("Bell", "SystemBell", on)
        SwitchCard {
            title: i18n("Use a sound of your own")
            enabled: part.audible
            isOn: part.custom
            onSwitched: on => part.page.setAccess("Bell", "ArtsBell", on)
        }
        PathCard {
            title: i18n("Sound file")
            enabled: part.audible && part.custom
            folder: false
            nameFilters: [i18n("Sound files (*.ogg *.oga *.wav *.flac *.mp3)"), i18n("All files (*)")]
            buttonText: i18n("Choose…")
            path: String(part.bell("ArtsBellFile", ""))
            subtitle: path !== "" ? path : i18n("None chosen")
            onPicked: p => part.page.setAccess("Bell", "ArtsBellFile", p)
        }
    }
    ExpanderCard {
        iconName: "notifications"
        title: i18n("Flash the screen for alerts")
        subtitle: i18n("A visible signal instead of only the system bell")
        switchable: true
        isOn: part.visual
        onSwitched: on => part.page.setAccess("Bell", "VisibleBell", on)
        ComboCard {
            title: i18n("How")
            enabled: part.visual
            comboWidth: Kirigami.Units.gridUnit * 13
            model: [
                { value: false, text: i18n("Flash in a colour") },
                { value: true, text: i18n("Invert the screen colours") }
            ]
            value: part.bell("VisibleBellInvert", false) === true
            onActivated: v => part.page.setAccess("Bell", "VisibleBellInvert", v)
        }
        ColorCard {
            title: i18n("Flash colour")
            enabled: part.visual && part.bell("VisibleBellInvert", false) !== true
            color: part.page.toColor(part.bell("VisibleBellColor", ""), "red")
            onPicked: c => part.page.setAccess("Bell", "VisibleBellColor", part.page.fromColor(c))
        }
        SpinCard {
            title: i18n("Duration")
            enabled: part.visual
            from: 100; to: 2000; stepSize: 50
            suffix: " ms"
            value: Number(part.bell("VisibleBellPause", 500))
            onChanged: v => part.page.setAccess("Bell", "VisibleBellPause", v)
        }
    }
}
