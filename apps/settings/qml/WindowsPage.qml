/*
    Own page "Window behaviour": everything of KDE's module "Window
    behaviour" (kcm_kwinoptions). Focus (policy, delays, raising, focus
    stealing prevention, other desktops, several screens), title bar
    actions, snapping while moving and where new windows open on the page;
    every mouse action on title bars, frames, the maximise button and
    inside windows (also with a modifier key) on an inner level. kwinrc
    like in the KDE module; KWin applies it at once.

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

    // "" = the page, "mouse" = all mouse actions
    property string level: ""
    trail: level === "mouse" ? [i18n("Mouse actions")] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    readonly property string activation: String(get("Windows", "FocusPolicy", "ClickToFocus"))
    // the old "strictly under the pointer" is shown as "under the pointer"
    readonly property string policy: activation === "FocusStrictlyUnderMouse" ? "FocusUnderMouse" : activation
    readonly property bool autoRaise: get("Windows", "AutoRaise", false) === true
    // KDE's module shows the picture-in-picture options only when KWin
    // supports the protocol (an opt-in environment variable for now)
    readonly property bool pipSupported: Sys.run("printenv", ["KWIN_WAYLAND_SUPPORT_XX_PIP_V1"]).trim() !== ""

    // ---- models of the mouse actions (the names KWin reads) -------------
    readonly property var activeTitlebar: [
        { value: "Raise", text: i18n("Bring to front") },
        { value: "Lower", text: i18n("Send to back") },
        { value: "Toggle raise and lower", text: i18n("Front or back") },
        { value: "Minimize", text: i18n("Minimise") },
        { value: "Close", text: i18n("Close") },
        { value: "Operations menu", text: i18n("Window menu") },
        { value: "Nothing", text: i18n("Nothing") }
    ]
    readonly property var inactiveTitlebar: [
        { value: "Activate and raise", text: i18n("Focus and bring to front") },
        { value: "Activate and lower", text: i18n("Focus and send to back") },
        { value: "Activate", text: i18n("Focus") },
        { value: "Raise", text: i18n("Bring to front") },
        { value: "Lower", text: i18n("Send to back") },
        { value: "Toggle raise and lower", text: i18n("Front or back") },
        { value: "Minimize", text: i18n("Minimise") },
        { value: "Close", text: i18n("Close") },
        { value: "Operations menu", text: i18n("Window menu") },
        { value: "Nothing", text: i18n("Nothing") }
    ]
    readonly property var maximizeButton: [
        { value: "Maximize", text: i18n("Maximise") },
        { value: "Maximize (vertical only)", text: i18n("Maximise vertically") },
        { value: "Maximize (horizontal only)", text: i18n("Maximise horizontally") }
    ]
    readonly property var innerOther: [
        { value: "Activate, raise and pass click", text: i18n("Focus, bring to front, click through") },
        { value: "Activate and pass click", text: i18n("Focus and click through") },
        { value: "Activate", text: i18n("Focus") },
        { value: "Activate and raise", text: i18n("Focus and bring to front") }
    ]
    readonly property var withModifier: [
        { value: "Move", text: i18n("Move") },
        { value: "Activate, raise and move", text: i18n("Focus, bring to front, move") },
        { value: "Activate, raise and resize", text: i18n("Focus, bring to front, resize") },
        { value: "Resize", text: i18n("Resize") },
        { value: "Raise", text: i18n("Bring to front") },
        { value: "Lower", text: i18n("Send to back") },
        { value: "Toggle raise and lower", text: i18n("Front or back") },
        { value: "Minimize", text: i18n("Minimise") },
        { value: "Decrease Opacity", text: i18n("Less opaque") },
        { value: "Increase Opacity", text: i18n("More opaque") },
        { value: "Operations menu", text: i18n("Window menu") },
        { value: "Nothing", text: i18n("Nothing") }
    ]
    readonly property var wheel: [
        { value: "Raise/Lower", text: i18n("To the front or back") },
        { value: "Maximize/Restore", text: i18n("Maximise or restore") },
        { value: "Above/Below", text: i18n("Keep above or below others") },
        { value: "Previous/Next Desktop", text: i18n("Move to the previous or next desktop") },
        { value: "Change Opacity", text: i18n("Change opacity") },
        { value: "Nothing", text: i18n("Nothing") }
    ]

    // =====================================================================
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Focus") }
        ComboCard {
            iconName: "window"
            title: i18n("Activate a window")
            subtitle: ({
                ClickToFocus: i18n("A window gets the focus when you click it"),
                FocusFollowsMouse: i18n("Windows under the pointer get the focus after a moment"),
                FocusUnderMouse: i18n("The window under the pointer has the focus, even if the pointer does not move")
            })[page.policy] || ""
            model: [
                { value: "ClickToFocus", text: i18n("By clicking it") },
                { value: "FocusFollowsMouse", text: i18n("When the pointer is over it") },
                { value: "FocusUnderMouse", text: i18n("Always the one under the pointer") }
            ]
            value: page.policy
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: v => page.set("Windows", "FocusPolicy", v)
        }
        Notice {
            visible: page.policy === "FocusUnderMouse"
            type: "warning"
            text: i18n("Some new windows may not get the focus with this choice, and windows you did not mean may get it.")
        }
        SpinCard {
            visible: page.policy !== "ClickToFocus"
            iconName: "chronometer"
            title: i18n("Delay before the focus changes")
            from: 0
            to: 3000
            stepSize: 50
            suffix: " ms"
            value: Number(page.get("Windows", "DelayFocusInterval", 300))
            onChanged: v => page.set("Windows", "DelayFocusInterval", v)
        }
        ExpanderCard {
            visible: page.policy !== "ClickToFocus"
            iconName: "go-top"
            title: i18n("Bring the window to the front on hover")
            switchable: true
            isOn: page.autoRaise
            onSwitched: on => page.set("Windows", "AutoRaise", on)
            SpinCard {
                title: i18n("After")
                enabled: page.autoRaise
                from: 0
                to: 3000
                stepSize: 50
                suffix: " ms"
                value: Number(page.get("Windows", "AutoRaiseInterval", 750))
                onChanged: v => page.set("Windows", "AutoRaiseInterval", v)
            }
        }
        SwitchCard {
            enabled: !page.autoRaise || page.policy === "ClickToFocus"
            iconName: "input-mouse"
            title: i18n("Clicking a window brings it to the front")
            isOn: page.get("Windows", "ClickRaise", true) === true
            onSwitched: on => page.set("Windows", "ClickRaise", on)
        }
        ComboCard {
            enabled: page.policy !== "FocusUnderMouse"
            iconName: "window-close"
            title: i18n("After closing a window, focus")
            model: [
                { value: false, text: i18n("The last used window") },
                { value: true, text: i18n("The window under the pointer") }
            ]
            value: page.get("Windows", "NextFocusPrefersMouse", false) === true
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: v => page.set("Windows", "NextFocusPrefersMouse", v)
        }
        ComboCard {
            enabled: page.policy !== "FocusUnderMouse"
            iconName: "object-locked"
            title: i18n("Focus stealing prevention")
            subtitle: i18n("How strongly windows opened without your action are kept from taking the focus")
            model: [
                { value: 0, text: i18n("None") },
                { value: 1, text: i18n("Low") },
                { value: 2, text: i18n("Medium") },
                { value: 3, text: i18n("High") },
                { value: 4, text: i18n("Extreme") }
            ]
            value: Number(page.get("Windows", "FocusStealingPreventionLevel", 1))
            onActivated: v => page.set("Windows", "FocusStealingPreventionLevel", v)
        }
        KwinChoiceCard {
            iconName: "virtual-desktops"
            title: i18n("When a window on another desktop gets the focus")
            group: "Windows"
            key: "ActivationDesktopPolicy"
            fallback: "SwitchToOtherDesktop"
            model: [
                { value: "SwitchToOtherDesktop", text: i18n("Switch to its desktop") },
                { value: "BringToCurrentDesktop", text: i18n("Bring it to this desktop") },
                { value: "DoNothing", text: i18n("Do nothing") }
            ]
        }
        SwitchCard {
            iconName: "monitor"
            title: i18n("Each screen has its own active window")
            isOn: page.get("Windows", "SeparateScreenFocus", true) === true
            onSwitched: on => page.set("Windows", "SeparateScreenFocus", on)
        }

        SectionLabel { text: i18n("Title bar") }
        KwinChoiceCard {
            iconName: "window-maximize"
            title: i18n("Double click")
            group: "Windows"
            key: "TitlebarDoubleClickCommand"
            fallback: "Maximize"
            model: [
                { value: "Maximize", text: i18n("Maximise") },
                { value: "Maximize (vertical only)", text: i18n("Maximise vertically") },
                { value: "Maximize (horizontal only)", text: i18n("Maximise horizontally") },
                { value: "Minimize", text: i18n("Minimise") },
                { value: "Lower", text: i18n("Send to back") },
                { value: "Close", text: i18n("Close") },
                { value: "OnAllDesktops", text: i18n("Show on all desktops") },
                { value: "Nothing", text: i18n("Nothing") }
            ]
        }
        KwinChoiceCard {
            iconName: "input-mouse"
            title: i18n("Mouse wheel")
            group: "MouseBindings"
            key: "CommandTitlebarWheel"
            fallback: "Nothing"
            model: page.wheel
        }
        SwitchCard {
            iconName: "transform-scale"
            title: i18n("Maximise by double-clicking the frame")
            isOn: page.get("MouseBindings", "DoubleClickBorderToMaximize", true) === true
            onSwitched: on => page.set("MouseBindings", "DoubleClickBorderToMaximize", on)
        }
        SettingCard {
            iconName: "input-mouse"
            title: i18n("Mouse actions")
            subtitle: i18n("Clicks on title bars, frames, the maximise button and inside windows")
            onClicked: page.level = "mouse"
        }

        SectionLabel { text: i18n("Moving") }
        SpinCard {
            iconName: "transform-move"
            title: i18n("Snap to screen edges")
            subtitle: i18n("Distance at which a moved window snaps; 0 turns it off")
            from: 0
            to: 100
            suffix: " px"
            value: Number(page.get("Windows", "BorderSnapZone", 10))
            onChanged: v => page.set("Windows", "BorderSnapZone", v)
        }
        SpinCard {
            iconName: "window-duplicate"
            title: i18n("Snap to other windows")
            from: 0
            to: 100
            suffix: " px"
            value: Number(page.get("Windows", "WindowSnapZone", 10))
            onChanged: v => page.set("Windows", "WindowSnapZone", v)
        }
        SpinCard {
            iconName: "align-horizontal-center"
            title: i18n("Snap to the middle of the screen")
            from: 0
            to: 100
            suffix: " px"
            value: Number(page.get("Windows", "CenterSnapZone", 0))
            onChanged: v => page.set("Windows", "CenterSnapZone", v)
        }
        SwitchCard {
            iconName: "window-duplicate"
            title: i18n("Snap only when windows overlap")
            isOn: page.get("Windows", "SnapOnlyWhenOverlapping", false) === true
            onSwitched: on => page.set("Windows", "SnapOnlyWhenOverlapping", on)
        }

        SectionLabel { text: i18n("New windows") }
        KwinChoiceCard {
            iconName: "window-new"
            title: i18n("Where new windows open")
            group: "Windows"
            key: "Placement"
            fallback: "Centered"
            model: [
                { value: "Smart", text: i18n("Where they overlap least") },
                { value: "Centered", text: i18n("In the middle") },
                { value: "UnderMouse", text: i18n("Under the pointer") },
                { value: "Maximizing", text: i18n("Maximised") },
                { value: "ZeroCornered", text: i18n("Top left") },
                { value: "Random", text: i18n("Anywhere") }
            ]
        }
        SwitchCard {
            iconName: "document-save"
            title: i18n("Apps may restore where their windows were")
            subtitle: i18n("For apps that support it")
            isOn: { Sys.revision; return Sys.read("kdeglobals", "General", "AllowKDEAppsToRememberWindowPositions", true) === true; }
            onSwitched: on => Sys.write("kdeglobals", "General", "AllowKDEAppsToRememberWindowPositions", on)
        }
        ExpanderCard {
            visible: page.pipSupported
            iconName: "window-new"
            title: i18n("Picture-in-picture windows")
            KwinChoiceCard {
                title: i18n("Screen corner")
                group: "Windows"
                key: "PictureInPictureHomeCorner"
                fallback: "BottomRightCorner"
                model: [
                    { value: "TopLeftCorner", text: i18n("Top left") },
                    { value: "TopRightCorner", text: i18n("Top right") },
                    { value: "BottomLeftCorner", text: i18n("Bottom left") },
                    { value: "BottomRightCorner", text: i18n("Bottom right") }
                ]
            }
            SpinCard {
                title: i18n("Distance to the edges")
                from: 0
                to: 100
                suffix: " px"
                value: Number(page.get("Windows", "PictureInPictureMargin", 20))
                onChanged: v => page.set("Windows", "PictureInPictureMargin", v)
            }
        }
    }

    // ===================================================================== mouse actions
    ColumnLayout {
        visible: page.level === "mouse"
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Title bar and frame of the active window") }
        KwinChoiceCard { iconName: "input-mouse-click-left"; title: i18n("Left click"); group: "MouseBindings"; key: "CommandActiveTitlebar1"; fallback: "Raise"; model: page.activeTitlebar }
        KwinChoiceCard { iconName: "input-mouse-click-middle"; title: i18n("Middle click"); group: "MouseBindings"; key: "CommandActiveTitlebar2"; fallback: "Nothing"; model: page.activeTitlebar }
        KwinChoiceCard { iconName: "input-mouse-click-right"; title: i18n("Right click"); group: "MouseBindings"; key: "CommandActiveTitlebar3"; fallback: "Operations menu"; model: page.activeTitlebar }

        SectionLabel { text: i18n("Title bar and frame of other windows") }
        KwinChoiceCard { iconName: "input-mouse-click-left"; title: i18n("Left click"); group: "MouseBindings"; key: "CommandInactiveTitlebar1"; fallback: "Activate and raise"; model: page.inactiveTitlebar }
        KwinChoiceCard { iconName: "input-mouse-click-middle"; title: i18n("Middle click"); group: "MouseBindings"; key: "CommandInactiveTitlebar2"; fallback: "Nothing"; model: page.inactiveTitlebar }
        KwinChoiceCard { iconName: "input-mouse-click-right"; title: i18n("Right click"); group: "MouseBindings"; key: "CommandInactiveTitlebar3"; fallback: "Operations menu"; model: page.inactiveTitlebar }

        SectionLabel { text: i18n("Maximise button") }
        KwinChoiceCard { iconName: "input-mouse-click-left"; title: i18n("Left click"); group: "Windows"; key: "MaximizeButtonLeftClickCommand"; fallback: "Maximize"; model: page.maximizeButton }
        KwinChoiceCard { iconName: "input-mouse-click-middle"; title: i18n("Middle click"); group: "Windows"; key: "MaximizeButtonMiddleClickCommand"; fallback: "Maximize (vertical only)"; model: page.maximizeButton }
        KwinChoiceCard { iconName: "input-mouse-click-right"; title: i18n("Right click"); group: "Windows"; key: "MaximizeButtonRightClickCommand"; fallback: "Maximize (horizontal only)"; model: page.maximizeButton }

        SectionLabel { text: i18n("Inside a window that is not active") }
        KwinChoiceCard {
            iconName: "input-mouse-click-left"
            title: i18n("Left click")
            group: "MouseBindings"
            key: "CommandWindow1"
            fallback: "Activate, pass click and raise on release"
            model: [{ value: "Activate, pass click and raise on release", text: i18n("Focus, click through, to front on release") }].concat(page.innerOther)
        }
        KwinChoiceCard { iconName: "input-mouse-click-middle"; title: i18n("Middle click"); group: "MouseBindings"; key: "CommandWindow2"; fallback: "Activate and pass click"; model: page.innerOther }
        KwinChoiceCard { iconName: "input-mouse-click-right"; title: i18n("Right click"); group: "MouseBindings"; key: "CommandWindow3"; fallback: "Activate and pass click"; model: page.innerOther }
        KwinChoiceCard {
            iconName: "input-mouse"
            title: i18n("Mouse wheel")
            group: "MouseBindings"
            key: "CommandWindowWheel"
            fallback: "Scroll"
            model: [
                { value: "Scroll", text: i18n("Scroll") },
                { value: "Activate and scroll", text: i18n("Focus and scroll") },
                { value: "Activate, raise and scroll", text: i18n("Focus, bring to front, scroll") }
            ]
        }

        SectionLabel { text: i18n("Anywhere on a window, with a key held") }
        KwinChoiceCard {
            iconName: "input-keyboard"
            title: i18n("Key")
            group: "MouseBindings"
            key: "CommandAllKey"
            fallback: "Meta"
            model: [
                { value: "Meta", text: i18n("Meta") },
                { value: "Alt", text: i18n("Alt") }
            ]
        }
        KwinChoiceCard { iconName: "input-mouse-click-left"; title: i18n("Key + left click"); group: "MouseBindings"; key: "CommandAll1"; fallback: "Activate, raise and move"; model: page.withModifier }
        KwinChoiceCard { iconName: "input-mouse-click-middle"; title: i18n("Key + middle click"); group: "MouseBindings"; key: "CommandAll2"; fallback: "Toggle raise and lower"; model: page.withModifier }
        KwinChoiceCard { iconName: "input-mouse-click-right"; title: i18n("Key + right click"); group: "MouseBindings"; key: "CommandAll3"; fallback: "Activate, raise and resize"; model: page.withModifier }
        KwinChoiceCard { iconName: "input-mouse"; title: i18n("Key + mouse wheel"); group: "MouseBindings"; key: "CommandAllWheel"; fallback: "Nothing"; model: page.wheel }
    }
}
