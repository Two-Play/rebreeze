/*
    Own page "Keyboard": the layouts (switch, add, remove), key repeat
    and Num Lock at login. Layouts live in kxkbrc, the rest in
    kcminputrc, like in the KDE module; KWin re-reads them.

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
    area: "devices"
    title: i18n("Keyboard")

    readonly property string kl: "org.kde.KeyboardLayouts"
    // [[layout, variant, name]] as KWin uses them right now
    readonly property var layouts: { Sys.revision; return Sys.call("session", "org.kde.keyboard", "/Layouts", kl, "getLayoutsList") || []; }
    readonly property int currentLayout: { Sys.revision; return Number(Sys.call("session", "org.kde.keyboard", "/Layouts", kl, "getLayout") || 0); }
    // all layouts the system knows: [{value, text}]
    readonly property var allLayouts: {
        const out = [];
        let on = false;
        for (const line of Sys.readFile("/usr/share/X11/xkb/rules/evdev.lst").split("\n")) {
            if (line.startsWith("!")) { on = line.startsWith("! layout"); continue; }
            if (!on) continue;
            const m = line.match(/^\s+(\S+)\s+(.*)$/);
            if (m) out.push({ value: m[1], text: i18nd("xkeyboard-config", m[2]) });
        }
        return out.sort((a, b) => a.text.localeCompare(b.text));
    }

    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kcminputrc", "Keyboard", key, fallback);
    }
    function set(key, value) {
        Sys.write("kcminputrc", "Keyboard", key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }
    // write a new layout list and let KWin load it
    function saveLayouts(list) {
        Sys.write("kxkbrc", "Layout", "Use", true);
        Sys.write("kxkbrc", "Layout", "LayoutList", list.map(l => l[0]).join(","));
        Sys.write("kxkbrc", "Layout", "VariantList", list.map(l => l[1]).join(","));
        Sys.write("kxkbrc", "Layout", "DisplayNames", list.map(() => "").join(","));
        Sys.emitSignal("/Layouts", "org.kde.keyboard", "reloadConfig");
        refresh.restart();
    }
    Timer { id: refresh; interval: 800; onTriggered: Sys.touch() }

    // ---- Layouts -------------------------------------------------------
    SectionLabel { first: true; text: i18n("Layouts") }
    Repeater {
        model: page.layouts
        delegate: SettingCard {
            id: card
            required property var modelData
            required property int index
            readonly property bool active: index === page.currentLayout
            iconName: "input-keyboard"
            title: modelData[2] || modelData[0]
            subtitle: (modelData[0] + (modelData[1] ? " · " + modelData[1] : "")) + (active ? "  ·  " + i18n("In use") : "")
            chevron: false
            onClicked: if (!active) { Sys.call("session", "org.kde.keyboard", "/Layouts", page.kl, "setLayout", [index]); Sys.touch(); }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: !card.active
                    text: i18n("Use")
                    onClicked: card.clicked()
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    enabled: page.layouts.length > 1
                    onClicked: page.saveLayouts(page.layouts.filter((l, i) => i !== card.index))
                    QQC2.ToolTip.text: i18n("Remove layout")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        iconName: "list-add"
        title: i18n("Add a layout")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.ComboBox {
                wheelEnabled: false
                id: newLayout
                Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                model: page.allLayouts
                textRole: "text"
                valueRole: "value"
                Accessible.name: i18n("Add a layout")
            }
            QQC2.Button {
                text: i18n("Add")
                icon.name: "list-add"
                enabled: newLayout.currentIndex >= 0 && !page.layouts.some(l => l[0] === newLayout.currentValue && l[1] === "")
                onClicked: page.saveLayouts(page.layouts.concat([[newLayout.currentValue, "", ""]]))
            }
        }
    }
    QQC2.Label {
        visible: page.layouts.length > 1
        text: i18n("Switch between layouts with Meta+Alt+K or from the taskbar.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    // ---- Typing --------------------------------------------------------
    SectionLabel { text: i18n("Typing") }
    SwitchCard {
        iconName: "media-playlist-repeat"
        title: i18n("Repeat a held key")
        isOn: page.get("KeyRepeat", "repeat") === "repeat"
        onSwitched: on => page.set("KeyRepeat", on ? "repeat" : "nothing")
    }
    SettingCard {
        visible: page.get("KeyRepeat", "repeat") === "repeat"
        iconName: "chronometer"
        title: i18n("Delay before repeating")
        subtitle: i18n("%1 ms", Math.round(delay.value))
        chevron: false
        QQC2.Slider {
            WheelGuard {}
            id: delay
            width: Kirigami.Units.gridUnit * 11
            from: 100; to: 1000
            value: page.get("RepeatDelay", 600)
            onPressedChanged: if (!pressed) page.set("RepeatDelay", Math.round(value / 10) * 10)
            Accessible.name: i18n("Delay before repeating")
        }
    }
    SettingCard {
        visible: page.get("KeyRepeat", "repeat") === "repeat"
        iconName: "speedometer"
        title: i18n("Repeat rate")
        subtitle: i18n("%1 per second", Math.round(rate.value))
        chevron: false
        QQC2.Slider {
            WheelGuard {}
            id: rate
            width: Kirigami.Units.gridUnit * 11
            from: 5; to: 60
            value: page.get("RepeatRate", 25)
            onPressedChanged: if (!pressed) page.set("RepeatRate", Math.round(value))
            Accessible.name: i18n("Repeat rate")
        }
    }
    QQC2.TextField {
        Layout.fillWidth: true
        placeholderText: i18n("Try it here")
    }
    ComboCard {
        iconName: "input-keyboard"
        title: i18n("Num Lock at login")
        model: [
            { value: 0, text: i18n("On") },
            { value: 1, text: i18n("Off") },
            { value: 2, text: i18n("Leave unchanged") }
        ]
        value: page.get("NumLock", 2)
        onActivated: v => page.set("NumLock", v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "input-keyboard"
        title: i18n("Keyboard shortcuts")
        subtitle: i18n("Shortcuts of the system and the apps")
        onClicked: page.moduleClicked("@shortcuts")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Keyboard model, variants, special keys and the complete KDE module")
        onClicked: page.moduleClicked("kcm_keyboard")
    }
}
