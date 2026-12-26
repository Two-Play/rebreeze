/*
    Own page "On-screen keyboard", replaces the KDE modules
    kcm_virtualkeyboard and kcm_plasmakeyboard: when the keyboard appears
    (KWin's virtual keyboard mode), which keyboard it is (kwinrc [Wayland]
    InputMethod) and, for Plasma's own keyboard, its settings
    (plasmakeyboardrc: feedback, languages, capitals, held keys).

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

    // "" or "languages"
    property string level: ""
    trail: level === "languages" ? [i18n("Languages")] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    readonly property var keyboards: Sys.virtualKeyboards()
    readonly property string current: { Sys.revision; return String(Sys.read("kwinrc", "Wayland", "InputMethod", "")); }
    readonly property bool plasmaKeyboard: current.indexOf("org.kde.plasma.keyboard") >= 0
    function choose(path) {
        Sys.write("kwinrc", "Wayland", "InputMethod", path);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    // KWin's mode: 0 never, 1 with touch and pen, 2 also with the mouse
    readonly property string vk: "org.kde.kwin.VirtualKeyboard"
    property int mode: 1
    property bool modeAsked: false
    function readMode() {
        Sys.callThen(page, "session", "org.kde.KWin", "/VirtualKeyboard", "org.freedesktop.DBus.Properties", "Get", [vk, "mode"],
                     v => { if (v !== undefined) page.mode = Number(v); });
    }
    Component.onCompleted: readMode()
    // what KWin says once it answered, not what was asked for: a refused change shows
    Connections {
        target: Sys
        function onCallFinished(method, ok, message) {
            if (method !== "setProp" || !page.modeAsked) return;
            page.modeAsked = false;
            page.readMode();
        }
    }

    function pk(key, fallback) {
        Sys.revision;
        return Sys.read("plasmakeyboardrc", "General", key, fallback);
    }
    function setPk(key, value) {
        Sys.write("plasmakeyboardrc", "General", key, value);
    }
    // languages of Plasma's keyboard: the layout folders it ships
    readonly property var locales: InputDevices.folders("/usr/share/plasma/keyboard/layouts", "*").map(l => {
        const name = Qt.locale(l).nativeLanguageName;
        const region = Qt.locale(l).nativeTerritoryName;
        return { value: l, text: name ? name + (region ? " (" + region + ")" : "") : l };
    }).sort((a, b) => a.text.localeCompare(b.text))
    readonly property var enabledLocales: {
        const v = pk("enabledLocales", "");
        return Array.isArray(v) ? v.map(String) : (String(v) === "" ? [] : String(v).split(","));
    }

    // ---- Main level ----------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("A keyboard on the screen for touch screens and tablets. It opens when you tap a text field.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        ComboCard {
            objectName: "mode"
            iconName: "input-keyboard-virtual"
            title: i18n("Show the keyboard")
            model: [
                { value: 0, text: i18n("Never") },
                { value: 1, text: i18n("With touch and pen") },
                { value: 2, text: i18n("With touch, pen and mouse") }
            ]
            value: page.mode
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => {
                page.mode = v;
                page.modeAsked = true;
                Sys.setPropAsync("session", "org.kde.KWin", "/VirtualKeyboard", page.vk, "mode", v, "i");
            }
        }

        SectionLabel { text: i18n("Keyboard") }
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

        // ---- Plasma's keyboard -----------------------------------------
        SectionLabel { visible: page.plasmaKeyboard; text: i18n("Plasma keyboard") }
        SettingCard {
            visible: page.plasmaKeyboard
            iconName: "globe"
            title: i18n("Languages")
            subtitle: page.enabledLocales.length > 0
                ? page.enabledLocales.map(l => (page.locales.find(x => x.value === l) || { text: l }).text).join(", ")
                : i18n("By the language of the system")
            onClicked: page.level = "languages"
        }
        SwitchCard {
            objectName: "sound"
            visible: page.plasmaKeyboard
            iconName: "audio-volume-high"
            title: i18n("Sound on key press")
            isOn: page.pk("soundEnabled", false) === true
            onSwitched: on => page.setPk("soundEnabled", on)
        }
        ExpanderCard {
            visible: page.plasmaKeyboard
            iconName: "smartphone"
            title: i18n("Vibrate on key press")
            switchable: true
            isOn: page.pk("vibrationEnabled", true) === true
            onSwitched: on => page.setPk("vibrationEnabled", on)
            SpinCard {
                enabled: page.pk("vibrationEnabled", true) === true
                title: i18n("Vibration length")
                from: 1; to: 200; suffix: " ms"
                value: page.pk("vibrationMs", 10)
                onChanged: v => page.setPk("vibrationMs", v)
            }
        }
        SwitchCard {
            visible: page.plasmaKeyboard
            iconName: "format-text-capitalize"
            title: i18n("Capital letter at the start of a sentence")
            isOn: page.pk("autoCapitalizationEnabled", true) === true
            onSwitched: on => page.setPk("autoCapitalizationEnabled", on)
        }
        SwitchCard {
            visible: page.plasmaKeyboard
            iconName: "input-keyboard"
            title: i18n("Move between keys with the arrow keys")
            isOn: page.pk("keyboardNavigationEnabled", false) === true
            onSwitched: on => page.setPk("keyboardNavigationEnabled", on)
        }
        SwitchCard {
            visible: page.plasmaKeyboard
            iconName: "view-fullscreen"
            title: i18n("Use the full width of the screen")
            isOn: page.pk("panelFillScreenWidth", true) === true
            onSwitched: on => page.setPk("panelFillScreenWidth", on)
        }
        ExpanderCard {
            visible: page.plasmaKeyboard
            iconName: "character-set"
            title: i18n("Accented letters when holding a key")
            subtitle: i18n("Also for keys of a real keyboard")
            switchable: true
            isOn: page.pk("diacriticsPopupEnabled", true) === true
            onSwitched: on => page.setPk("diacriticsPopupEnabled", on)
            SpinCard {
                enabled: page.pk("diacriticsPopupEnabled", true) === true
                title: i18n("Hold for")
                from: 100; to: 3000; stepSize: 50; suffix: " ms"
                value: page.pk("diacriticsHoldThresholdMs", 600)
                onChanged: v => page.setPk("diacriticsHoldThresholdMs", v)
            }
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "input-keyboard"
            title: i18n("Keyboard")
            subtitle: i18n("Layouts, key repeat, Num Lock")
            onClicked: page.moduleClicked("@keyboard")
        }
    }

    // ---- Level: languages ----------------------------------------------
    ColumnLayout {
        visible: page.level === "languages"
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("The languages you can switch between on the keyboard. With none chosen, the language of the system is used.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.level === "languages" ? page.locales : []
            delegate: SwitchCard {
                required property var modelData
                iconName: "globe"
                title: modelData.text
                subtitle: modelData.value
                isOn: page.enabledLocales.indexOf(modelData.value) >= 0
                onSwitched: on => {
                    const list = page.enabledLocales.filter(l => l !== modelData.value);
                    if (on) list.push(modelData.value);
                    page.setPk("enabledLocales", list.join(","));
                }
            }
        }
    }
}
