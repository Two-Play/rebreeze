/*
    Own page "Window behaviour": which window gets the focus, what a
    double click or the mouse wheel on the title bar does, where new
    windows open and how windows snap to each other. kwinrc like in the
    KDE module; KWin applies it at once.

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
    title: i18n("Window behaviour")

    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    readonly property string activation: String(get("Windows", "FocusPolicy", "ClickToFocus"))

    SectionLabel { first: true; text: i18n("Focus") }
    ComboCard {
        iconName: "window"
        title: i18n("Activate a window")
        model: [
            { value: "ClickToFocus", text: i18n("By clicking it") },
            { value: "FocusFollowsMouse", text: i18n("When the pointer is over it") },
            { value: "FocusUnderMouse", text: i18n("Always the one under the pointer") }
        ]
        value: page.activation === "FocusStrictlyUnderMouse" ? "FocusUnderMouse" : page.activation
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.set("Windows", "FocusPolicy", v)
    }
    SwitchCard {
        visible: page.activation !== "ClickToFocus"
        iconName: "go-top"
        title: i18n("Bring the window to the front too")
        isOn: page.get("Windows", "AutoRaise", false) === true
        onSwitched: on => page.set("Windows", "AutoRaise", on)
    }
    SwitchCard {
        iconName: "input-mouse"
        title: i18n("Clicking a window brings it to the front")
        isOn: page.get("Windows", "ClickRaise", true) === true
        onSwitched: on => page.set("Windows", "ClickRaise", on)
    }
    SwitchCard {
        iconName: "monitor"
        title: i18n("Each screen has its own active window")
        isOn: page.get("Windows", "SeparateScreenFocus", false) === true
        onSwitched: on => page.set("Windows", "SeparateScreenFocus", on)
    }

    SectionLabel { text: i18n("Title bar") }
    ComboCard {
        iconName: "window-maximize"
        title: i18n("Double click")
        model: [
            { value: "Maximize", text: i18n("Maximise") },
            { value: "Minimize", text: i18n("Minimise") },
            { value: "Shade", text: i18n("Roll up") },
            { value: "Close", text: i18n("Close") },
            { value: "Nothing", text: i18n("Nothing") }
        ]
        value: String(page.get("Windows", "TitlebarDoubleClickCommand", "Maximize"))
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.set("Windows", "TitlebarDoubleClickCommand", v)
    }
    ComboCard {
        iconName: "input-mouse"
        title: i18n("Mouse wheel")
        model: [
            { value: "Nothing", text: i18n("Nothing") },
            { value: "Raise/Lower", text: i18n("To the front or back") },
            { value: "Maximize/Restore", text: i18n("Maximise or restore") },
            { value: "Shade/Unshade", text: i18n("Roll up or down") },
            { value: "Change Opacity", text: i18n("Change opacity") }
        ]
        value: String(page.get("MouseBindings", "CommandTitlebarWheel", "Nothing"))
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.set("MouseBindings", "CommandTitlebarWheel", v)
    }

    SectionLabel { text: i18n("New windows") }
    ComboCard {
        iconName: "window-new"
        title: i18n("Where new windows open")
        model: [
            { value: "Smart", text: i18n("Where there is room") },
            { value: "Centered", text: i18n("In the middle") },
            { value: "UnderMouse", text: i18n("Under the pointer") },
            { value: "Maximizing", text: i18n("Maximised") },
            { value: "ZeroCornered", text: i18n("Top left") },
            { value: "Random", text: i18n("Anywhere") }
        ]
        value: String(page.get("Windows", "Placement", "Centered"))
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.set("Windows", "Placement", v)
    }
    SwitchCard {
        iconName: "window-minimize"
        title: i18n("Hide tool windows of inactive apps")
        isOn: page.get("Windows", "HideUtilityWindowsForInactive", true) === true
        onSwitched: on => page.set("Windows", "HideUtilityWindowsForInactive", on)
    }

    SectionLabel { text: i18n("Moving") }
    ComboCard {
        iconName: "transform-move"
        title: i18n("Snap to screen edges and windows")
        subtitle: i18n("Distance at which a moved window snaps into place")
        model: [
            { value: 0, text: i18n("Off") },
            { value: 5, text: i18n("Small") },
            { value: 10, text: i18n("Normal") },
            { value: 20, text: i18n("Large") }
        ]
        value: Number(page.get("Windows", "BorderSnapZone", 10))
        onActivated: v => {
            page.set("Windows", "BorderSnapZone", v);
            page.set("Windows", "WindowSnapZone", v);
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Every mouse action on windows, focus protection and the complete KDE module")
        onClicked: page.moduleClicked("kcm_kwinoptions")
    }
}
