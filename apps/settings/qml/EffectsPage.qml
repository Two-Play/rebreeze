/*
    Own page "Desktop effects": how windows open, close and get
    minimised, how desktops change, and single effects like blur or
    wobbly windows. Each choice is kept in kwinrc [Plugins] and loaded or
    unloaded in KWin right away, like the KDE module, which stays for the
    rest and for the options of single effects.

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
    title: i18n("Desktop effects")

    // the effects this KWin knows
    readonly property var known: { Sys.revision; return Sys.prop("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "listOfEffects") || []; }
    function has(id) { return known.indexOf(id) >= 0; }
    function loaded(id) {
        Sys.revision;
        return Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "isEffectLoaded", [id]) === true;
    }
    function setOn(id, on) {
        Sys.write("kwinrc", "Plugins", id + "Enabled", on);
        if (on) Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "loadEffect", [id]);
        else Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "unloadEffect", [id]);
    }
    // effects of which only one can run: the choice, "" for none
    function chosen(group) {
        for (const o of group) if (o.value !== "" && loaded(o.value)) return o.value;
        return "";
    }
    function choose(group, id) {
        for (const o of group) if (o.value !== "" && o.value !== id) setOn(o.value, false);
        if (id !== "") setOn(id, true);
        Sys.touch();
    }
    readonly property var openClose: [
        { value: "fade", text: i18n("Fade") },
        { value: "glide", text: i18n("Glide") },
        { value: "scale", text: i18n("Grow") },
        { value: "fallapart", text: i18n("Fall apart") },
        { value: "", text: i18n("None") }
    ].filter(o => o.value === "" || has(o.value))
    readonly property var minimise: [
        { value: "squash", text: i18n("Squash") },
        { value: "magiclamp", text: i18n("Magic lamp") },
        { value: "", text: i18n("None") }
    ].filter(o => o.value === "" || has(o.value))
    readonly property var desktops: [
        { value: "slide", text: i18n("Slide") },
        { value: "fadedesktop", text: i18n("Fade") },
        { value: "", text: i18n("None") }
    ].filter(o => o.value === "" || has(o.value))
    // single effects: [id, title, subtitle, icon]
    readonly property var single: [
        ["blur", i18n("Blur behind transparent areas"), i18n("Panels, menus and transparent windows"), "blurfx"],
        ["translucency", i18n("Transparent while moving"), i18n("Windows become see-through while they are moved"), "transform-move"],
        ["diminactive", i18n("Dim inactive windows"), i18n("Only the active window stays bright"), "contrast"],
        ["dimscreen", i18n("Dim the screen for administrator prompts"), "", "object-locked"],
        ["maximize", i18n("Animate maximising"), "", "window-maximize"],
        ["sheet", i18n("Dialogs slide out of their window"), "", "window-new"],
        ["slidingpopups", i18n("Sliding pop-ups"), i18n("Pop-ups of the panel slide in"), "view-split-top-bottom"],
        ["wobblywindows", i18n("Wobbly windows"), i18n("Windows wobble while they are moved"), "wobblewindows"],
        ["shakecursor", i18n("Shake to find the pointer"), i18n("The pointer grows when you shake the mouse"), "input-mouse"],
        ["mouseclick", i18n("Show mouse clicks"), i18n("Rings around the pointer when you click"), "input-mouse-click-left"],
        ["kwin4_effect_shapecorners", i18n("Rounded window corners"), i18n("Round corners and an outline for every window"), "window"]
    ].filter(e => has(e[0]))

    QQC2.Label {
        text: i18n("Animations and visual effects of the windows and the desktop.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }

    SectionLabel { first: true; text: i18n("Animations") }
    ComboCard {
        iconName: "window-new"
        title: i18n("Opening and closing windows")
        model: page.openClose
        value: page.chosen(page.openClose)
        onActivated: v => page.choose(page.openClose, v)
    }
    ComboCard {
        iconName: "window-minimize"
        title: i18n("Minimising windows")
        model: page.minimise
        value: page.chosen(page.minimise)
        onActivated: v => page.choose(page.minimise, v)
    }
    ComboCard {
        iconName: "virtual-desktops"
        title: i18n("Switching desktops")
        model: page.desktops
        value: page.chosen(page.desktops)
        onActivated: v => page.choose(page.desktops, v)
    }

    SectionLabel { text: i18n("Effects") }
    Repeater {
        model: page.single
        delegate: SwitchCard {
            required property var modelData
            iconName: modelData[3]
            title: modelData[1]
            subtitle: modelData[2]
            isOn: page.loaded(modelData[0])
            onSwitched: on => { page.setOn(modelData[0], on); Sys.touch(); }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All effects")
        subtitle: i18n("Every effect with its own options and the complete KDE module")
        onClicked: page.moduleClicked("kcm_kwin_effects")
    }
}
