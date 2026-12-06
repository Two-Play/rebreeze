/*
    One option of a KWin script (from its config/main.xml, see
    KWinTools.scriptOptions) as the fitting card: switch, number, list,
    colour or text. The value lives in kwinrc [Script-<id>] like with
    KDE's module; edited() after every change so the page can reload the
    script.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Loader {
    id: opt
    required property var modelData
    property string group
    // set by an ExpanderCard: the card draws flat and indented
    property bool nested: false
    signal edited()
    onLoaded: item.nested = Qt.binding(() => opt.nested)

    readonly property var o: modelData
    readonly property string def: o.def === undefined ? "" : String(o.def)
    Layout.fillWidth: true

    function current(fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, o.key, fallback);
    }
    function store(v) {
        Sys.write("kwinrc", group, o.key, v);
        edited();
    }

    sourceComponent: o.choices ? combo
                   : o.type === "Bool" ? toggle
                   : (o.type === "Int" || o.type === "UInt") ? number
                   : o.type === "Color" ? colour : text

    Component {
        id: combo
        ComboCard {
            title: opt.o.label
            subtitle: opt.o.hint || ""
            model: opt.o.choices
            value: String(opt.current(opt.def))
            onActivated: v => opt.store(v)
        }
    }
    Component {
        id: toggle
        SwitchCard {
            title: opt.o.label
            subtitle: opt.o.hint || ""
            isOn: opt.current(opt.def === "true") === true
            onSwitched: on => opt.store(on)
        }
    }
    Component {
        id: number
        SpinCard {
            title: opt.o.label
            subtitle: opt.o.hint || ""
            from: opt.o.min !== undefined ? Number(opt.o.min) : (opt.o.type === "UInt" ? 0 : -99999)
            to: opt.o.max !== undefined ? Number(opt.o.max) : 99999
            value: Number(opt.current(Number(opt.def) || 0))
            onChanged: v => opt.store(v)
        }
    }
    Component {
        id: colour
        ColorCard {
            title: opt.o.label
            subtitle: opt.o.hint || ""
            color: {
                // KConfig keeps colours as "r,g,b"
                const parts = String(opt.current(opt.def)).split(",").map(Number);
                return parts.length >= 3 ? Qt.rgba(parts[0] / 255, parts[1] / 255, parts[2] / 255, parts.length > 3 ? parts[3] / 255 : 1) : String(opt.current(opt.def));
            }
            onPicked: c => opt.store([Math.round(c.r * 255), Math.round(c.g * 255), Math.round(c.b * 255)].join(","))
        }
    }
    Component {
        id: text
        TextCard {
            title: opt.o.label
            subtitle: opt.o.hint || ""
            text: String(opt.current(opt.def))
            fieldWidth: Kirigami.Units.gridUnit * 16
            onAccepted: t => opt.store(t)
        }
    }
}
