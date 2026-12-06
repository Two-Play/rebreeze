/*
    One option of a KWin effect as a card (see LookFxOptions for the
    fields of an option). It reads and writes kwinrc [group] and lets the
    running effect re-read its settings, like KDE's effect dialogs do.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Loader {
    id: root
    required property var opt
    required property string effectId
    required property string group
    // all options of the effect (for the defaults of those this one depends on)
    property var options: []

    objectName: opt.key ? "fxopt_" + opt.key : ""
    Layout.fillWidth: true

    // the value as stored, or the default; typed like the option
    function valueOf(key, type, def) {
        Sys.revision;
        const raw = Sys.read("kwinrc", group, key, "\u0001");
        if (raw === "\u0001") return def;
        switch (type) {
        case "bool": return raw === true || String(raw).toLowerCase() === "true";
        case "int": case "real": return Number(raw);
        case "choice": return typeof def === "number" ? Number(raw) : String(raw);
        case "color": return colorOf(String(raw));
        default: return String(raw);
        }
    }
    // KConfig keeps colours as "r,g,b[,a]"
    function colorOf(text) {
        const p = text.split(",").map(Number);
        if (p.length >= 3 && !p.some(isNaN)) return Qt.rgba(p[0] / 255, p[1] / 255, p[2] / 255, p.length > 3 ? p[3] / 255 : 1);
        return text;
    }
    readonly property var value: opt.key ? valueOf(opt.key, opt.type, opt.def) : undefined
    // shown only while the options it depends on have the given values
    readonly property bool shown: {
        Sys.revision;
        const deps = (cond, want) => {
            for (const k in cond) {
                const o = options.find(o => o.key === k) || { type: typeof cond[k] === "boolean" ? "bool" : "choice", def: "" };
                if ((valueOf(k, o.type, o.def) === cond[k]) !== want) return false;
            }
            return true;
        };
        return deps(opt.showIf || {}, true) && deps(opt.hideIf || {}, false);
    }
    visible: shown
    active: shown

    function set(v) {
        Sys.write("kwinrc", group, opt.key, v);
        if (opt.also) {
            const more = opt.also(v);
            for (const k in more) Sys.write("kwinrc", group, k, more[k]);
        }
        Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", [effectId]);
    }

    sourceComponent: opt.section ? sectionCard
        : opt.type === "bool" ? switchCard
        : opt.type === "choice" ? comboCard
        : opt.type === "color" ? colorCard
        : opt.type === "font" ? fontCard
        : opt.type === "file" ? fileCard
        : opt.type === "list" ? listCard
        : opt.type === "real" || opt.slider ? sliderCard
        : opt.type === "int" ? spinCard
        : textCard

    Component {
        id: sectionCard
        SectionLabel { text: root.opt.section }
    }
    Component {
        id: switchCard
        SwitchCard {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            isOn: root.value
            onSwitched: on => root.set(on)
        }
    }
    Component {
        id: comboCard
        ComboCard {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            model: root.opt.choices
            value: root.value
            onActivated: v => root.set(v)
        }
    }
    Component {
        id: colorCard
        ColorCard {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            color: root.value
            // written as KConfig does: "r,g,b"
            onPicked: c => root.set([c.r, c.g, c.b].map(x => Math.round(x * 255)).join(","))
        }
    }
    Component {
        id: sliderCard
        SliderCard {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            from: root.opt.from
            to: root.opt.to
            stepSize: root.opt.step || 1
            value: root.value
            fromText: root.opt.fromText || ""
            toText: root.opt.toText || ""
            valueText: root.opt.display ? root.opt.display(value) : root.opt.fromText ? "" : (root.opt.type === "real" && (root.opt.step || 1) < 1
                ? Number(value).toLocaleString(Qt.locale(), "f", root.opt.step < 0.1 ? 2 : 1) : String(Math.round(value))) + (root.opt.suffix || "")
            onChanged: v => root.set(root.opt.type === "int" ? Math.round(v) : v)
        }
    }
    Component {
        id: spinCard
        SpinCard {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            from: root.opt.from
            to: root.opt.to
            stepSize: root.opt.step || 1
            value: root.value
            suffix: root.opt.suffix || ""
            onChanged: v => root.set(v)
        }
    }
    // a line of text (own row: ReBreeze.Ui's TextCard does not load,
    // its "text" property clashes with the button's)
    Component {
        id: textCard
        SettingCard {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            chevron: false
            QQC2.TextField {
                width: Kirigami.Units.gridUnit * 14
                text: root.value
                onEditingFinished: if (text !== String(root.value)) root.set(text)
                Accessible.name: root.opt.title
            }
        }
    }
    // a string list (KConfig: "a,b" with "\\," inside an entry)
    Component {
        id: listCard
        LookFxList {
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            entries: { Sys.revision; return parse(Sys.read("kwinrc", root.group, root.opt.key, "")); }
            windows: root.opt.windows || null
            onChange: list => root.set(list)
        }
    }
    Component {
        id: fileCard
        PathCard {
            title: root.opt.title
            subtitle: path === "" ? i18n("None chosen") : path
            folder: false
            nameFilters: [i18n("Pictures (*.jpg *.jpeg *.png *.webp *.svg)")]
            path: String(root.value).replace(/^file:\/\//, "")
            onPicked: p => root.set("file://" + p)
        }
    }
    // a font as KConfig keeps it: "family,size,…"; family and size here
    Component {
        id: fontCard
        SettingCard {
            id: fontRow
            readonly property var parts: String(root.value).split(",")
            readonly property var families: Sys.fontFamilies(false)
            title: root.opt.title
            subtitle: root.opt.subtitle || ""
            chevron: false
            function store(family, size) {
                const p = parts.slice();
                p[0] = family;
                p[1] = String(size);
                root.set(p.join(","));
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.ComboBox {
                    WheelGuard {}
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                    model: fontRow.families
                    currentIndex: fontRow.families.indexOf(fontRow.parts[0])
                    displayText: fontRow.parts[0]
                    onActivated: index => fontRow.store(fontRow.families[index], fontRow.parts[1])
                    Accessible.name: root.opt.title
                }
                QQC2.SpinBox {
                    WheelGuard {}
                    from: 6; to: 72
                    value: Number(fontRow.parts[1]) || 9
                    onValueModified: fontRow.store(fontRow.parts[0], value)
                    Accessible.name: i18n("Size")
                }
            }
        }
    }
}
