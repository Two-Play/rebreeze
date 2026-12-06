/*
    Own page "Window scripts": the installed KWin scripts with a switch
    each. The choice is kept in kwinrc [Plugins] like in the KDE module;
    KWin loads or unloads the script at once.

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
    area: "workspace"
    title: i18n("Window scripts")

    readonly property var scripts: Sys.kwinScripts().sort((a, b) => a.name.localeCompare(b.name))
    function isOn(s) {
        Sys.revision;
        return Sys.read("kwinrc", "Plugins", s.id + "Enabled", s.byDefault) === true;
    }
    function loaded(s) {
        Sys.revision;
        return Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", [s.id]) === true;
    }
    function setOn(s, on) {
        Sys.write("kwinrc", "Plugins", s.id + "Enabled", on);
        if (on) Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "start");
        else Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "unloadScript", [s.id]);
        Sys.touch();
    }

    QQC2.Label {
        text: i18n("Small add-ons that change how windows behave.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    QQC2.Label {
        visible: page.scripts.length === 0
        text: i18n("No window script is installed.")
        color: Style.subText
    }
    Repeater {
        model: page.scripts
        delegate: SwitchCard {
            required property var modelData
            iconName: "code-context"
            title: modelData.name
            subtitle: modelData.description
            isOn: page.isOn(modelData)
            onSwitched: on => page.setOn(modelData, on)
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Install, download and configure scripts in the complete KDE module")
        onClicked: page.moduleClicked("kcm_kwin_scripts")
    }
}
