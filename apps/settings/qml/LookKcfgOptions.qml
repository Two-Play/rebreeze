/*
    Every option of a theme as cards, read from the theme's kcfg file
    (its description of its own settings): switches for yes/no, lists
    for choices, sliders for ranges, colours, texts. Used for the long
    option lists of third-party themes (Klassy), where only the most
    important options have a card of their own. Names come from the
    kcfg keys ("ButtonIconColorsActive" → "Button icon colors (active)").

    LookKcfgOptions { kcfg: "klassy-decoration"; file: "klassy/klassyrc"; onEdited: reload() }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    property string kcfg
    property string file
    // only these groups ([] = all) and never these keys
    property var groups: []
    property var skip: []
    // never these groups
    property var skipGroups: []
    // readable names: an object with label(key), choice(key, value) and
    // group(name), each "" when it has none (LookKlassyLabels)
    property var labels: null
    // the groups lie below this one (a theme's own options in auroraerc)
    property string baseGroup: ""
    function groupOf(e) { return baseGroup === "" ? e.group : (e.group === "" ? baseGroup : baseGroup + "/" + e.group); }
    // a text to look for in the names
    property string filter: ""
    signal edited(string group, string key)

    spacing: 4
    Layout.fillWidth: true

    readonly property var entries: LookThemes.kcfgEntries(kcfg).filter(e =>
        (groups.length === 0 || groups.indexOf(e.group) >= 0) && skipGroups.indexOf(e.group) < 0 && skip.indexOf(e.key) < 0
        && (filter === "" || label(e).toLowerCase().indexOf(filter.toLowerCase()) >= 0 || e.key.toLowerCase().indexOf(filter.toLowerCase()) >= 0))

    // "ButtonIconColorsActive" → "Button icon colors (active)"
    function human(key) {
        let s = key.replace(/([a-z0-9])([A-Z])/g, "$1 $2").replace(/([A-Z])([A-Z][a-z])/g, "$1 $2");
        let tail = "";
        const m = s.match(/ (Active|Inactive)$/);
        if (m) { s = s.slice(0, -m[0].length); tail = " (" + m[1].toLowerCase() + ")"; }
        s = s.toLowerCase();
        return s.charAt(0).toUpperCase() + s.slice(1) + tail;
    }
    function label(e) {
        if (e.label) return e.label;
        const l = labels ? labels.label(e.key) : "";
        return l !== "" ? l : human(e.key);
    }
    function groupLabel(name) {
        const l = labels ? labels.group(name) : "";
        return l !== "" ? l : human(name);
    }
    function choiceLabel(e, c) {
        const l = labels ? labels.choice(e.key, c) : "";
        return l !== "" ? l : (human(c.replace(/^[A-Z][a-z]+(?=[A-Z])/, "").replace(/^[A-Z]+_/, "")) || c);
    }
    function raw(e) {
        Sys.revision;
        return String(Sys.read(root.file, root.groupOf(e), e.key, e["default"] === undefined ? "" : e["default"]));
    }
    function write(e, value) {
        Sys.write(root.file, root.groupOf(e), e.key, value);
        root.edited(e.group, e.key);
    }
    function colorOf(v) {
        const m = String(v).match(/^\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/);
        return m ? Qt.rgba(m[1] / 255, m[2] / 255, m[3] / 255, 1) : String(v);
    }

    Repeater {
        model: root.entries
        delegate: Loader {
            id: row
            required property var modelData
            required property int index
            readonly property var e: modelData
            readonly property bool newGroup: e.group !== "" && (index === 0 || root.entries[index - 1].group !== e.group)
            Layout.fillWidth: true
            sourceComponent: {
                const t = e.type.toLowerCase();
                if (t === "bool") return boolCard;
                if (t === "enum" && e.choices.length > 0) return enumCard;
                if ((t === "int" || t === "uint" || t === "double") && e.min !== undefined && e.max !== undefined) return rangeCard;
                if (t === "int" || t === "uint") return spinCard;
                if (t === "color") return colorCard;
                return textCard;
            }
            Component {
                id: boolCard
                ColumnLayout {
                    spacing: 4
                    SectionLabel { visible: row.newGroup; text: root.groupLabel(row.e.group) }
                    SwitchCard {
                        title: root.label(row.e)
                        subtitle: row.e.key
                        isOn: root.raw(row.e) === "true"
                        onSwitched: on => root.write(row.e, on)
                    }
                }
            }
            Component {
                id: enumCard
                ColumnLayout {
                    spacing: 4
                    SectionLabel { visible: row.newGroup; text: root.groupLabel(row.e.group) }
                    ComboCard {
                        title: root.label(row.e)
                        subtitle: row.e.key
                        comboWidth: Kirigami.Units.gridUnit * 13
                        // names like "ShapeSmallCircle" shown as "Small circle"
                        model: row.e.choices.map(c => ({ value: c, text: root.choiceLabel(row.e, c) }))
                        // KDE's modules may keep the number of the choice
                        value: { const v = root.raw(row.e); return /^\d+$/.test(v) ? (row.e.choices[Number(v)] || v) : v; }
                        onActivated: v => root.write(row.e, v)
                    }
                }
            }
            Component {
                id: rangeCard
                ColumnLayout {
                    spacing: 4
                    SectionLabel { visible: row.newGroup; text: root.groupLabel(row.e.group) }
                    SliderCard {
                        readonly property bool real: row.e.type.toLowerCase() === "double"
                        title: root.label(row.e)
                        subtitle: row.e.key
                        from: Number(row.e.min)
                        to: Number(row.e.max)
                        stepSize: real ? 0.5 : 1
                        value: Number(root.raw(row.e))
                        valueText: real ? Number(value).toFixed(1) : String(Math.round(value))
                        onChanged: v => root.write(row.e, real ? Math.round(v * 10) / 10 : Math.round(v))
                    }
                }
            }
            Component {
                id: spinCard
                ColumnLayout {
                    spacing: 4
                    SectionLabel { visible: row.newGroup; text: root.groupLabel(row.e.group) }
                    SpinCard {
                        title: root.label(row.e)
                        subtitle: row.e.key
                        from: -100; to: 10000
                        value: Number(root.raw(row.e))
                        onChanged: v => root.write(row.e, v)
                    }
                }
            }
            Component {
                id: colorCard
                ColumnLayout {
                    spacing: 4
                    SectionLabel { visible: row.newGroup; text: root.groupLabel(row.e.group) }
                    ColorCard {
                        title: root.label(row.e)
                        subtitle: row.e.key
                        color: root.colorOf(root.raw(row.e))
                        onPicked: c => root.write(row.e, Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255))
                    }
                }
            }
            Component {
                id: textCard
                ColumnLayout {
                    spacing: 4
                    SectionLabel { visible: row.newGroup; text: root.groupLabel(row.e.group) }
                    TextCard {
                        title: root.label(row.e)
                        subtitle: row.e.key
                        text: root.raw(row.e)
                        onAccepted: t => root.write(row.e, t)
                    }
                }
            }
        }
    }
}
