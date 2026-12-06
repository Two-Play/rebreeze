/*
    Own page "Fonts": the font of the system and the fixed-width font,
    one size for all texts, and how letters are smoothed. The fonts live
    in kdeglobals like in the KDE module; apps pick them up at once.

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
    title: i18n("Fonts")

    // the font keys and KDE's defaults
    readonly property var keys: [
        ["General", "font", "Noto Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"],
        ["General", "menuFont", "Noto Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"],
        ["General", "toolBarFont", "Noto Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"],
        ["General", "smallestReadableFont", "Noto Sans,8,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"],
        ["WM", "activeFont", "Noto Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"]
    ]
    readonly property string fixedDefault: "Hack,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
    function fontOf(group, key, fallback) {
        Sys.revision;
        return String(Sys.read("kdeglobals", group, key, fallback)).split(",");
    }
    readonly property var main: fontOf("General", "font", keys[0][2])
    readonly property var fixed: fontOf("General", "fixed", fixedDefault)
    readonly property var families: Sys.fontFamilies(false)
    readonly property var fixedFamilies: Sys.fontFamilies(true)

    function notify() {
        Sys.emitSignal("/KDEPlatformTheme", "org.kde.KDEPlatformTheme", "refreshFonts");
        Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [1, 0]);   // FontChanged
    }
    // set the family of all normal fonts
    function setFamily(family) {
        for (const k of keys) {
            const f = fontOf(k[0], k[1], k[2]);
            f[0] = family;
            Sys.write("kdeglobals", k[0], k[1], f.join(","));
        }
        notify();
    }
    function setFixed(family) {
        const f = fixed.slice();
        f[0] = family;
        Sys.write("kdeglobals", "General", "fixed", f.join(","));
        notify();
    }
    // a new base size: every font moves by the same amount
    function setSize(size) {
        const delta = size - Number(main[1]);
        if (delta === 0) return;
        for (const k of keys.concat([["General", "fixed", fixedDefault]])) {
            const f = fontOf(k[0], k[1], k[2]);
            f[1] = String(Math.max(6, Number(f[1]) + delta));
            Sys.write("kdeglobals", k[0], k[1], f.join(","));
        }
        notify();
    }
    function xft(key, fallback) {
        Sys.revision;
        return Sys.read("kdeglobals", "General", key, fallback);
    }
    function setXft(key, value) {
        Sys.write("kdeglobals", "General", key, value);
        notify();
    }

    // ---- Preview -------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: previewColumn.implicitHeight + Kirigami.Units.gridUnit * 1.6
        radius: Style.radius
        color: Style.card
        border.width: 1
        border.color: Style.cardBorder
        ColumnLayout {
            id: previewColumn
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 0.8
            anchors.leftMargin: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                text: i18n("The quick brown fox jumps over the lazy dog")
                font.family: page.main[0]
                font.pointSize: Number(page.main[1]) * 1.8
                font.weight: Font.Light
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: i18n("Sphinx of black quartz, judge my vow. 0123456789")
                font.family: page.main[0]
                font.pointSize: Number(page.main[1])
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: "fn main() { println!(\"0O 1lI\"); }"
                font.family: page.fixed[0]
                font.pointSize: Number(page.fixed[1])
                color: Style.subText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }

    // ---- Fonts ---------------------------------------------------------
    SectionLabel { text: i18n("Fonts") }
    SettingCard {
        iconName: "font"
        title: i18n("Font")
        subtitle: i18n("Used for windows, menus and the panel")
        chevron: false
        QQC2.ComboBox {
            wheelEnabled: false
            width: Kirigami.Units.gridUnit * 13
            model: page.families
            currentIndex: page.families.indexOf(page.main[0])
            displayText: page.main[0]
            onActivated: index => page.setFamily(page.families[index])
            Accessible.name: i18n("Font")
        }
    }
    SettingCard {
        iconName: "format-text-code"
        title: i18n("Fixed-width font")
        subtitle: i18n("Used for terminals and code")
        chevron: false
        QQC2.ComboBox {
            wheelEnabled: false
            width: Kirigami.Units.gridUnit * 13
            model: page.fixedFamilies
            currentIndex: page.fixedFamilies.indexOf(page.fixed[0])
            displayText: page.fixed[0]
            onActivated: index => page.setFixed(page.fixedFamilies[index])
            Accessible.name: i18n("Fixed-width font")
        }
    }
    SettingCard {
        iconName: "format-font-size-more"
        title: i18n("Text size")
        subtitle: i18n("%1 pt · all fonts grow or shrink together", size.value)
        chevron: false
        QQC2.SpinBox {
            wheelEnabled: false
            id: size
            from: 6; to: 24
            value: Number(page.main[1])
            onValueModified: page.setSize(value)
            Accessible.name: i18n("Text size")
        }
    }

    // ---- Rendering -----------------------------------------------------
    SectionLabel { text: i18n("Rendering") }
    SwitchCard {
        iconName: "format-text-bold"
        title: i18n("Smooth edges of letters")
        subtitle: i18n("Anti-aliasing")
        isOn: page.xft("XftAntialias", true) === true
        onSwitched: on => page.setXft("XftAntialias", on)
    }
    ComboCard {
        visible: page.xft("XftAntialias", true) === true
        iconName: "format-text-color"
        title: i18n("Sub-pixel rendering")
        subtitle: i18n("Sharper letters on most flat screens")
        model: [
            { value: "none", text: i18n("Off") },
            { value: "rgb", text: "RGB" },
            { value: "bgr", text: "BGR" },
            { value: "vrgb", text: i18n("Vertical RGB") },
            { value: "vbgr", text: i18n("Vertical BGR") }
        ]
        value: page.xft("XftSubPixel", "none")
        onActivated: v => page.setXft("XftSubPixel", v)
    }
    ComboCard {
        visible: page.xft("XftAntialias", true) === true
        iconName: "format-align-vertical-center"
        title: i18n("Hinting")
        subtitle: i18n("Aligns letters to the pixel grid")
        model: [
            { value: "hintnone", text: i18n("None") },
            { value: "hintslight", text: i18n("Slight") },
            { value: "hintmedium", text: i18n("Medium") },
            { value: "hintfull", text: i18n("Full") }
        ]
        value: page.xft("XftHintStyle", "hintslight")
        onActivated: v => page.setXft("XftHintStyle", v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "font"
        title: i18n("Install fonts")
        subtitle: i18n("Add, remove and preview fonts")
        onClicked: page.moduleClicked("kcm_fontinst")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Single fonts for menus, toolbars and titles, font DPI and the complete KDE module")
        onClicked: page.moduleClicked("kcm_fonts")
    }
}
