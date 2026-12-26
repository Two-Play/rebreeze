/*
    Own page "Desktop effects": replaces KDE's modules "Animations" and
    "Desktop Effects". On top the animation speed and one choice per kind
    of animation (only one effect of a kind can run); below every effect
    KWin knows, by group, with a switch. Each effect has a level of its
    own with its description, its options and where it came from.

    Effects are switched like the KDE module does it: kwinrc [Plugins]
    <id>Enabled, then KWin loads or unloads the effect at once. Options
    go to kwinrc [Effect-<id>] and the effect re-reads them
    (reconfigureEffect).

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

    // "" = the page; an effect id = that effect's own level
    property string level: ""
    readonly property var current: level !== "" ? effect(level) : null
    trail: current ? [current.name] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    // whether an effect is switched on (by id or effect)
    function loaded(e) { return isOn(e); }
    onLevelChanged: contentItem.contentY = 0

    property bool showInternal: false
    property string filter: ""

    LookFxOptions { id: options }

    // every effect, limited to those this KWin can run (if it answers)
    readonly property var running: { Sys.revision; return Sys.prop("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "listOfEffects") || []; }
    property var all: LookFx.effects()
    readonly property var effects: all.filter(e => running.length === 0 || running.indexOf(e.id) >= 0)
    // the ids of all effects and of those that run on their own (not one of a kind)
    readonly property var known: effects.map(e => e.id)
    readonly property var single: effects.filter(e => e.exclusive === "").map(e => e.id)
    // the kind of the minimise animation, for chosen() and choose()
    readonly property string minimise: "minimize"
    function effect(id) { return effects.find(e => e.id === id) || all.find(e => e.id === id) || null; }

    function isOn(e) {
        Sys.revision;
        if (typeof e === "string") e = effect(e);
        if (!e) return false;
        const v = Sys.read("kwinrc", "Plugins", e.id + "Enabled", "");
        if (v === "") return e.enabledByDefault;
        return v === true || String(v).toLowerCase() === "true";
    }
    function store(e, on) {
        // like KDE: no key while the effect is as it is by default (unless
        // KWin decides the default itself, then the choice is written)
        if (on === e.enabledByDefault && !e.byMethod) Sys.reset("kwinrc", "Plugins", e.id + "Enabled");
        else Sys.write("kwinrc", "Plugins", e.id + "Enabled", on);
        Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", on ? "loadEffect" : "unloadEffect", [e.id]);
    }
    // switch one effect; of a kind where only one can run, the others go off
    function setOn(e, on) {
        if (typeof e === "string") e = effect(e);
        if (!e) return;
        if (on && e.exclusive !== "") {
            for (const o of effects)
                if (o.id !== e.id && o.exclusive === e.exclusive && isOn(o)) store(o, false);
        }
        store(e, on);
        Sys.touch();
    }

    // the options of an effect: known ones, else from its own main.xml
    function optionsOf(e) {
        if (!e) return null;
        const s = options.schema(e.id);
        if (s) return { group: s.group || "Effect-" + e.id, options: s.options, links: s.links || [] };
        if (!e.configurable || e.kind !== "script") return null;
        const list = LookFx.scriptOptions(e.id).map(o => {
            const t = o.type;
            const title = o.label !== "" ? o.label : o.key.replace(/([a-z])([A-Z])/g, "$1 $2");
            if (t === "Bool") return { key: o.key, type: "bool", title: title, def: o.def === "true" };
            if (t === "Int" || t === "UInt") return { key: o.key, type: "int", title: title, def: Number(o.def) || 0,
                from: o.min !== "" ? Number(o.min) : (t === "UInt" ? 0 : -99999), to: o.max !== "" ? Number(o.max) : 99999 };
            if (t === "Double") {
                const d = Number(o.def) || 0;
                return { key: o.key, type: "real", title: title, def: d, slider: true, step: 0.05,
                         from: o.min !== "" ? Number(o.min) : 0, to: o.max !== "" ? Number(o.max) : Math.max(1, d * 3) };
            }
            if (t === "Color") return { key: o.key, type: "color", title: title, def: o.def || "#000000" };
            if (t === "Enum" && o.choices.length > 0) return { key: o.key, type: "choice", title: title, def: o.def, choices: o.choices };
            if (t === "String" || t === "Url" || t === "Path") return { key: o.key, type: "text", title: title, def: o.def };
            return null;   // lists and the like: nothing a user sets by hand
        }).filter(o => o !== null);
        return list.length > 0 ? { group: "Effect-" + e.id, options: list, links: [] } : null;
    }

    // ---- Animation speed (kdeglobals, like KDE's "Animations") ----------
    // the steps of KDE's slider, slow to instant (0 = no animations)
    readonly property var speeds: [4, 2, 1.5, 1, 0.75, 0.5, 0]
    readonly property real factor: { Sys.revision; return Number(Sys.read("kdeglobals", "KDE", "AnimationDurationFactor", "1")); }
    readonly property int speedIndex: { const i = speeds.findIndex(s => s <= factor); return i >= 0 ? i : speeds.length - 1; }
    function setSpeed(index) {
        const f = speeds[index];
        if (f === 1) Sys.reset("kdeglobals", "KDE", "AnimationDurationFactor");
        else Sys.write("kdeglobals", "KDE", "AnimationDurationFactor", f);
        // apps (SettingsChanged, style) and KWin pick it up at once
        Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [3, 7]);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }

    // the kinds of animation of which one can be chosen
    readonly property var kinds: [
        ["toplevel-open-close-animation", i18n("Opening and closing windows"), "window-new"],
        ["maximize", i18n("Maximising windows"), "window-maximize"],
        ["minimize", i18n("Minimising windows"), "window-minimize"],
        ["fullscreen", i18n("Full screen windows"), "view-fullscreen"],
        ["show-desktop", i18n("Peeking at the desktop"), "user-desktop"],
        ["desktop-animations", i18n("Switching desktops"), "virtual-desktops"]
    ]
    // further animations KDE's "Animations" module lists as switches
    readonly property var moreAnimations: ["fadingpopups", "slidingpopups", "slidingnotifications", "login", "logout"]
    function members(kind) { return effects.filter(e => e.exclusive === kind); }
    function chosen(kind) {
        const on = members(kind).find(e => isOn(e));
        return on ? on.id : "";
    }
    function choose(kind, id) {
        if (id === "") { for (const e of members(kind)) if (isOn(e)) store(e, false); Sys.touch(); }
        else setOn(effect(id), true);
    }

    readonly property var categoryNames: ({
        "Accessibility": i18n("Accessibility"),
        "Appearance": i18n("Look"),
        "Focus": i18n("Focus"),
        "Show Desktop Animation": i18n("Peeking at the desktop"),
        "Tools": i18n("Tools for developers"),
        "Virtual Desktop Switching Animation": i18n("Switching desktops"),
        "Window Management": i18n("Window management"),
        "Window Open/Close Animation": i18n("Opening and closing windows")
    })
    // [{name, effects}] of the list, filtered by the search
    readonly property var groups: {
        const f = filter.toLowerCase();
        const list = effects.filter(e => (showInternal || !e.internal)
            && (f === "" || e.name.toLowerCase().indexOf(f) >= 0 || e.description.toLowerCase().indexOf(f) >= 0));
        const map = {};
        for (const e of list) {
            const c = categoryNames[e.category] || e.category || i18n("Other");
            (map[c] = map[c] || []).push(e);
        }
        return Object.keys(map).sort((a, b) => a.localeCompare(b)).map(k => ({ name: k, effects: map[k] }));
    }

    // an effect in a list: switch on the right, a click opens its level
    component EffectRow: SettingCard {
        id: row
        required property var fx
        objectName: "fx-" + fx.id
        iconName: fx.icon || "preferences-desktop-effects"
        title: fx.name
        subtitle: fx.description
        onClicked: page.level = fx.id
        QQC2.Switch {
            checked: page.isOn(row.fx)
            onToggled: page.setOn(row.fx, checked)
            Accessible.name: row.fx.name
        }
    }
    // a kind of animation: a list of the effects and a button for the
    // options of the chosen one
    component KindCard: SettingCard {
        id: kind
        required property var modelData
        readonly property var choices: page.members(modelData[0]).map(e => ({ value: e.id, text: e.name })).concat([{ value: "", text: i18n("None") }])
        readonly property string value: page.chosen(modelData[0])
        visible: choices.length > 1
        iconName: modelData[2]
        title: modelData[1]
        chevron: false
        enabled: page.factor !== 0
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.ComboBox {
                WheelGuard {}
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                model: kind.choices
                textRole: "text"
                valueRole: "value"
                currentIndex: kind.choices.findIndex(c => c.value === kind.value)
                onActivated: index => page.choose(kind.modelData[0], kind.choices[index].value)
                Accessible.name: kind.title
            }
            QQC2.ToolButton {
                icon.name: "configure"
                // like KDE: shown if any effect of the kind has options
                visible: page.members(kind.modelData[0]).some(e => page.optionsOf(e) !== null)
                enabled: kind.value !== "" && page.optionsOf(page.effect(kind.value)) !== null
                onClicked: page.level = kind.value
                Accessible.name: i18n("Options")
                QQC2.ToolTip.text: i18n("Options")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
        // the test drives the choice like the list does
        signal activated(var value)
        onActivated: v => page.choose(modelData[0], v)
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Animations and visual effects of the windows and the desktop.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }

        SectionLabel { first: true; text: i18n("Animations") }
        SliderCard {
            iconName: "speedometer"
            title: i18n("Animation speed")
            subtitle: i18n("For the desktop and the apps. GTK apps only know on or off.")
            from: 0; to: page.speeds.length - 1; stepSize: 1
            value: page.speedIndex
            fromText: i18n("Slow")
            toText: i18n("Instant")
            onChanged: v => page.setSpeed(Math.round(v))
        }
        Repeater {
            model: page.kinds
            delegate: KindCard {}
        }
        Repeater {
            model: page.moreAnimations.map(id => page.effects.find(e => e.id === id)).filter(e => !!e)
            delegate: EffectRow {
                required property var modelData
                fx: modelData
                enabled: page.factor !== 0
            }
        }

        SectionLabel { text: i18n("All effects") }
        QQC2.TextField {
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            placeholderText: i18n("Search effects")
            onTextChanged: page.filter = text
            Accessible.name: placeholderText
        }
        Repeater {
            model: page.groups
            delegate: ColumnLayout {
                required property var modelData
                spacing: 4
                Layout.fillWidth: true
                QQC2.Label {
                    text: modelData.name
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    color: Style.subText
                    Layout.topMargin: Kirigami.Units.smallSpacing * 2
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                Repeater {
                    model: modelData.effects
                    delegate: EffectRow {
                        required property var modelData
                        fx: modelData
                    }
                }
            }
        }
        QQC2.Label {
            visible: page.groups.length === 0
            text: i18n("No effect matches the search.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        SwitchCard {
            Layout.topMargin: Kirigami.Units.largeSpacing
            iconName: "view-hidden"
            title: i18n("Show internal effects")
            subtitle: i18n("Effects the desktop itself uses, such as for screenshots or the zoom")
            isOn: page.showInternal
            onSwitched: on => page.showInternal = on
        }
        LookGetNew {
            knsrc: "kwineffect.knsrc"
            title: i18n("Get new effects")
            subtitle: i18n("Download more effects from the KDE Store")
            onFinished: page.all = LookFx.effects()
        }
    }

    // ---- Level: one effect ------------------------------------------------
    ColumnLayout {
        id: detail
        visible: page.current !== null
        spacing: 4
        Layout.fillWidth: true
        readonly property var fx: page.current
        // read once per effect (not again on every change of a setting,
        // which would build all option cards anew)
        readonly property string fxId: fx ? fx.id : ""
        readonly property var opts: page.optionsOf(page.all.find(e => e.id === fxId) || null)
        readonly property var rivals: fx && fx.exclusive !== "" ? page.effects.filter(e => e.exclusive === fx.exclusive && e.id !== fx.id) : []

        QQC2.Label {
            textFormat: Text.PlainText
            text: detail.fx ? detail.fx.description : ""
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SwitchCard {
            objectName: "fxOn"
            iconName: detail.fx && detail.fx.icon ? detail.fx.icon : "draw-brush"
            title: i18n("Use this effect")
            subtitle: detail.rivals.length > 0
                ? i18n("Only one of these can be on: turning it on turns off %1", detail.rivals.map(e => e.name).join(", "))
                : ""
            isOn: detail.fx ? page.isOn(detail.fx) : false
            onSwitched: on => page.setOn(detail.fx, on)
        }

        SectionLabel { visible: detail.opts !== null && !detail.opts.options[0].section; text: i18n("Options") }
        Repeater {
            model: page.level !== "" && detail.opts ? detail.opts.options : []
            delegate: LookFxOption {
                required property var modelData
                opt: modelData
                options: detail.opts.options
                effectId: detail.fx.id
                group: detail.opts.group
            }
        }
        Repeater {
            model: detail.opts ? detail.opts.links : []
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon
                title: modelData.title
                subtitle: modelData.subtitle
                onClicked: page.moduleClicked(modelData.page)
            }
        }
        SettingCard {
            objectName: "fxReset"
            visible: detail.opts !== null
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            iconName: "edit-reset"
            title: i18n("Reset the options")
            subtitle: i18n("Back to the settings the effect comes with")
            chevron: false
            onClicked: {
                const keys = [];
                for (const o of detail.opts.options) {
                    if (!o.key) continue;
                    keys.push(o.key);
                    if (o.also) for (const k in o.also(o.def)) keys.push(k);
                }
                for (const k of keys) Sys.reset("kwinrc", detail.opts.group, k);
                Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", [detail.fx.id]);
            }
        }

        SectionLabel { text: i18n("About") }
        Card {
            InfoRow { label: i18n("Name"); value: detail.fx ? detail.fx.name : "" }
            InfoRow { visible: value !== ""; label: i18n("Made by"); value: detail.fx ? detail.fx.authors : "" }
            InfoRow { visible: value !== ""; label: i18n("Licence"); value: detail.fx ? detail.fx.license : "" }
            InfoRow { visible: value !== ""; label: i18n("Website"); value: detail.fx ? detail.fx.website : "" }
            InfoRow {
                label: i18n("Kind")
                value: !detail.fx ? "" : detail.fx.kind === "builtin" ? i18n("Part of KWin")
                    : detail.fx.kind === "script" ? (detail.fx.userInstalled ? i18n("Script, installed by you") : i18n("Script")) : i18n("Add-on")
            }
        }
        SettingCard {
            visible: detail.fx !== null && detail.fx.userInstalled
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            iconName: "edit-delete"
            title: i18n("Remove this effect")
            subtitle: i18n("Moves it to the trash")
            chevron: false
            onClicked: removeDialog.open()
        }
        FormDialog {
            id: removeDialog
            title: detail.fx ? i18n("Remove “%1”?", detail.fx.name) : ""
            acceptText: i18n("Remove")
            acceptIcon: "edit-delete"
            destructive: true
            QQC2.Label {
                text: i18n("The effect is turned off and moved to the trash.")
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            onAccepted: {
                const fx = detail.fx;
                Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "unloadEffect", [fx.id]);
                Sys.reset("kwinrc", "Plugins", fx.id + "Enabled");
                if (LookFx.removeUserEffect(fx.id)) {
                    page.level = "";
                    page.all = LookFx.effects();
                }
            }
        }
    }
}
