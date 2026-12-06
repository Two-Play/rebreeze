/*
    Own page "System sounds": sounds on or off and the sound theme, each
    with a preview button. kdeglobals [Sounds] like in the KDE module.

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
    area: "appearance"
    title: i18n("System sounds")

    readonly property var themes: Sys.soundThemes().sort((a, b) => (b.id.startsWith("ReBreeze") - a.id.startsWith("ReBreeze")) || a.name.localeCompare(b.name))
    readonly property string current: { Sys.revision; return String(Sys.read("kdeglobals", "Sounds", "Theme", "ocean")); }
    readonly property bool on: { Sys.revision; return Sys.read("kdeglobals", "Sounds", "Enable", true) === true; }
    function play(file) {
        if (file !== "") Sys.start("pw-play", [file]);
    }

    SwitchCard {
        iconName: "audio-volume-high"
        title: i18n("Play system sounds")
        subtitle: i18n("For notifications, volume changes, errors and signing in")
        isOn: page.on
        onSwitched: on => Sys.write("kdeglobals", "Sounds", "Enable", on)
    }

    SectionLabel { visible: page.on; text: i18n("Sound theme") }
    Repeater {
        model: page.on ? page.themes : []
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property bool active: modelData.id === page.current
            iconName: active ? "checkmark" : "audio-x-generic"
            title: modelData.name
            subtitle: active ? i18n("In use") : ""
            chevron: false
            onClicked: { Sys.write("kdeglobals", "Sounds", "Theme", modelData.id); page.play(modelData.sample); }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: !row.active
                    text: i18n("Use")
                    onClicked: row.clicked()
                }
                QQC2.ToolButton {
                    visible: row.modelData.sample !== ""
                    icon.name: "media-playback-start"
                    onClicked: page.play(row.modelData.sample)
                    QQC2.ToolTip.text: i18n("Play a sample")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Install and download sound themes in the complete KDE module")
        onClicked: page.moduleClicked("kcm_soundtheme")
    }
}
