/*
    One font of the system (general, fixed width, small, toolbar, menu,
    window title) as an expander: family, style and size inside, and a
    way back to KDE's default. Writes the font string to kdeglobals.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ExpanderCard {
    id: role

    // kdeglobals group and key, KDE's default font string
    property string group: "General"
    property string key
    property string fallback
    property var families: []
    // the page sends the change to the running apps
    signal changed()

    readonly property string raw: { Sys.revision; return String(Sys.read("kdeglobals", group, key, fallback)); }
    readonly property var info: LookFonts.fontInfo(raw)
    readonly property bool isDefault: { Sys.revision; return Sys.read("kdeglobals", group, key, "") === ""; }
    readonly property var styleList: LookFonts.styles(info.family)

    subtitle: i18n("%1 · %2 pt · %3", info.family, Math.round(info.size * 10) / 10, info.style)

    function store(family, size, style) {
        // a style the new family lacks: the nearest it has
        const styles = LookFonts.styles(family);
        if (styles.length > 0 && styles.indexOf(style) < 0)
            style = styles.indexOf("Regular") >= 0 ? "Regular" : styles[0];
        Sys.write("kdeglobals", group, key, LookFonts.fontString(family, size, style));
        role.changed();
    }

    // a sample in the font itself
    SettingCard {
        chevron: false
        title: i18n("Sample")
        QQC2.Label {
            text: i18n("The quick brown fox")
            font.family: role.info.family
            font.styleName: role.info.style
            font.pointSize: role.info.size
            elide: Text.ElideRight
            width: Math.min(implicitWidth, Kirigami.Units.gridUnit * 16)
        }
    }
    ComboCard {
        title: i18n("Font")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: role.expanded ? role.families.map(f => ({ value: f, text: f })) : [{ value: role.info.family, text: role.info.family }]
        value: role.info.family
        onActivated: v => role.store(v, role.info.size, role.info.style)
    }
    ComboCard {
        title: i18n("Style")
        model: role.styleList.map(s => ({ value: s, text: s }))
        value: role.info.style
        onActivated: v => role.store(role.info.family, role.info.size, v)
    }
    SpinCard {
        title: i18n("Size")
        suffix: " pt"
        from: 4; to: 72
        value: Math.round(role.info.size)
        onChanged: v => role.store(role.info.family, v, role.info.style)
    }
    SettingCard {
        title: i18n("Default")
        subtitle: LookFonts.fontInfo(role.fallback).family + " " + Math.round(LookFonts.fontInfo(role.fallback).size) + " pt"
        chevron: false
        QQC2.Button {
            text: i18n("Reset")
            icon.name: "edit-undo"
            enabled: !role.isDefault
            onClicked: { Sys.reset("kdeglobals", role.group, role.key); role.changed(); }
        }
    }
}
