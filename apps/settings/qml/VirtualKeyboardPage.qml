/*
    Own page "On-screen keyboard": which keyboard appears on the screen
    for touch input (kwinrc [Wayland] InputMethod), like the KDE module.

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
    area: "accessibility"
    title: i18n("On-screen keyboard")

    readonly property var keyboards: Sys.virtualKeyboards()
    readonly property string current: { Sys.revision; return String(Sys.read("kwinrc", "Wayland", "InputMethod", "")); }
    function choose(path) {
        Sys.write("kwinrc", "Wayland", "InputMethod", path);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }

    QQC2.Label {
        text: i18n("A keyboard on the screen for touch screens and tablets. It opens when you tap a text field.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    QQC2.ButtonGroup { id: group }
    Repeater {
        model: [{ value: "", text: i18n("None") }].concat(page.keyboards)
        delegate: SettingCard {
            id: row
            required property var modelData
            iconName: modelData.value === "" ? "edit-none" : "input-keyboard-virtual"
            title: modelData.text
            chevron: false
            onClicked: page.choose(modelData.value)
            QQC2.RadioButton {
                QQC2.ButtonGroup.group: group
                checked: row.modelData.value === page.current
                onToggled: page.choose(row.modelData.value)
                Accessible.name: row.title
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("The complete KDE module")
        onClicked: page.moduleClicked("kcm_virtualkeyboard")
    }
}
