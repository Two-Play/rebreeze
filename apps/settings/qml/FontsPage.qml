/*
    Own page "Fonts": every font of the system (general, fixed width,
    small, toolbar, menu, window title) with family, style and size, all
    of them at once, and how letters are drawn: anti-aliasing (with a size
    range left out), sub-pixel order and hinting. Like KDE's font module
    the fonts live in kdeglobals and the drawing in
    ~/.config/fontconfig/fonts.conf (plus the Xft keys of kdeglobals);
    apps pick the change up at once.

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

    // the fonts: [group, key, title, subtitle, icon, KDE's default]
    readonly property var roles: [
        ["General", "font", i18n("General"), i18n("Windows, dialogs and the panel"), "font", LookFonts.fontString("Noto Sans", 10, "Regular")],
        ["General", "fixed", i18n("Fixed width"), i18n("Terminals and code"), "format-text-code", LookFonts.fontString("Hack", 10, "Regular")],
        ["General", "smallestReadableFont", i18n("Small"), i18n("Hints and captions under icons"), "format-font-size-less", LookFonts.fontString("Noto Sans", 8, "Regular")],
        ["General", "toolBarFont", i18n("Toolbar"), i18n("Text of toolbar buttons"), "configure-toolbars", LookFonts.fontString("Noto Sans", 10, "Regular")],
        ["General", "menuFont", i18n("Menu"), i18n("Menus of the apps"), "application-menu", LookFonts.fontString("Noto Sans", 10, "Regular")],
        ["WM", "activeFont", i18n("Window title"), i18n("Title bar of every window"), "window", LookFonts.fontString("Noto Sans", 10, "Regular")]
    ]
    // the font of role i, or of a kdeglobals group and key (then with [0] and [1])
    function fontOf(i, key, fallback) {
        Sys.revision;
        if (typeof i === "string") {
            const r = roles.find(r => r[0] === i && r[1] === key);
            return withIndex(LookFonts.fontInfo(String(Sys.read("kdeglobals", i, key, r ? r[5] : (fallback || roles[0][5])))));
        }
        return LookFonts.fontInfo(String(Sys.read("kdeglobals", roles[i][0], roles[i][1], roles[i][5])));
    }
    // {family, size, style, …}; [0] and [1] are family and size as well
    function withIndex(f) { f[0] = f.family; f[1] = f.size; return f; }
    readonly property var main: withIndex(fontOf(0))
    readonly property var fixed: withIndex(fontOf(1))
    // every font to this size or family (the fixed-width one keeps its family)
    function setSize(size) { adjustDialog.apply({ size: Number(size) }); }
    function setFamily(family) { adjustDialog.apply({ family: family }); }
    readonly property var families: Sys.fontFamilies(false)
    readonly property var fixedFamilies: Sys.fontFamilies(true)

    // tells the running apps and KWin (title font)
    function notify() {
        Sys.emitSignal("/KDEPlatformTheme", "org.kde.KDEPlatformTheme", "refreshFonts");
        Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [1, 0]);   // FontChanged
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }

    // ---- drawing (fonts.conf) ----------------------------------------------
    property int renderRevision: 0
    readonly property var render: { renderRevision; Sys.revision; return LookFonts.rendering(); }
    // the Xft keys of kdeglobals go with fonts.conf, like the KDE module
    // writes them ("" = the system's default: the key is removed)
    function setRender(changes) {
        LookFonts.setRendering(changes);
        const keys = { antialias: "XftAntialias", subPixel: "XftSubPixel", hintStyle: "XftHintStyle" };
        for (const k in changes) {
            if (!keys[k]) continue;
            const v = changes[k];
            if (v === "") Sys.reset("kdeglobals", "General", keys[k]);
            else Sys.write("kdeglobals", "General", keys[k], k === "antialias" ? v === "true" : v);
        }
        renderRevision++;
        notify();
    }
    // the dialogs (popups are not children of the page; tests reach them here)
    readonly property var dialogs: ({ adjust: adjustDialog })
    readonly property bool antialiasOn: render.antialias !== "false"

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
                font.family: page.main.family
                font.pointSize: page.main.size * 1.8
                font.weight: Font.Light
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: i18n("Sphinx of black quartz, judge my vow. 0123456789")
                font.family: page.main.family
                font.styleName: page.main.style
                font.pointSize: page.main.size
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: "fn main() { println!(\"0O 1lI\"); }"
                font.family: page.fixed.family
                font.styleName: page.fixed.style
                font.pointSize: page.fixed.size
                color: Style.subText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
    Notice {
        Layout.fillWidth: true
        visible: page.roles.some((r, i) => i !== 2 && page.fontOf(i).size > 14)
        type: "warning"
        text: i18n("Very large fonts can make windows look odd. To make everything bigger, change the scale of the screen instead.")
        actionText: i18n("Display")
        onAction: page.moduleClicked("@display")
    }
    Notice {
        Layout.fillWidth: true
        visible: page.roles.some((r, i) => i !== 2 && page.fontOf(i).size < 7)
        type: "warning"
        text: i18n("Fonts smaller than 7 pt are hard to read.")
    }

    // ---- Fonts ---------------------------------------------------------
    SectionLabel { text: i18n("Fonts") }
    SettingCard {
        objectName: "adjustAll"
        iconName: "font-select-symbolic"
        title: i18n("Adjust all fonts")
        subtitle: i18n("Give every font the same family, style or size")
        onClicked: adjustDialog.openWith(page.main)
    }
    Repeater {
        model: page.roles
        delegate: LookFontRole {
            required property var modelData
            required property int index
            objectName: "role_" + modelData[1]
            group: modelData[0]
            key: modelData[1]
            title: modelData[2]
            iconName: modelData[4]
            fallback: modelData[5]
            families: index === 1 ? page.fixedFamilies : page.families
            onChanged: page.notify()
        }
    }

    FormDialog {
        id: adjustDialog
        objectName: "adjustDialog"
        title: i18n("Adjust all fonts")
        acceptText: i18n("Apply")
        acceptEnabled: famCheck.checked || styleCheck.checked || sizeCheck.checked
        property string family
        property string style
        function openWith(f) {
            family = f.family; style = f.style; sizeSpin.value = Math.round(f.size);
            famCheck.checked = false; styleCheck.checked = false; sizeCheck.checked = false;
            open();
        }
        // what is given ({family, style, size}) goes to every font; the
        // small font keeps its distance in size to the general one
        function apply(opts) {
            const base = page.main.size;
            for (let i = 0; i < page.roles.length; ++i) {
                const r = page.roles[i];
                const f = page.fontOf(i);
                let size = f.size;
                if (opts.size !== undefined) size = i === 2 ? Math.max(4, opts.size - (base - f.size)) : opts.size;
                const family = opts.family !== undefined && i !== 1 ? opts.family : f.family;
                const style = opts.style !== undefined ? opts.style : f.style;
                Sys.write("kdeglobals", r[0], r[1], LookFonts.fontString(family, size, style));
            }
            page.notify();
        }
        onAccepted: {
            const opts = {};
            if (famCheck.checked) opts.family = family;
            if (styleCheck.checked) opts.style = style;
            if (sizeCheck.checked) opts.size = sizeSpin.value;
            apply(opts);
        }

        QQC2.Label {
            text: i18n("Only what you tick changes. The fixed-width font keeps its family.")
            wrapMode: Text.Wrap
            color: Style.subText
            Layout.fillWidth: true
        }
        GridLayout {
            columns: 2
            columnSpacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            QQC2.CheckBox { id: famCheck; text: i18n("Font") }
            QQC2.ComboBox {
                Layout.fillWidth: true
                enabled: famCheck.checked
                model: adjustDialog.visible ? page.families : []
                currentIndex: page.families.indexOf(adjustDialog.family)
                displayText: adjustDialog.family
                onActivated: index => adjustDialog.family = page.families[index]
                Accessible.name: i18n("Font")
            }
            QQC2.CheckBox { id: styleCheck; text: i18n("Style") }
            QQC2.ComboBox {
                Layout.fillWidth: true
                enabled: styleCheck.checked
                model: LookFonts.styles(adjustDialog.family)
                currentIndex: model.indexOf(adjustDialog.style)
                displayText: adjustDialog.style
                onActivated: index => adjustDialog.style = model[index]
                Accessible.name: i18n("Style")
            }
            QQC2.CheckBox { id: sizeCheck; text: i18n("Size") }
            QQC2.SpinBox {
                id: sizeSpin
                enabled: sizeCheck.checked
                from: 4; to: 72
                Accessible.name: i18n("Size")
            }
        }
    }

    // ---- Drawing -------------------------------------------------------
    SectionLabel { text: i18n("Drawing of letters") }
    ComboCard {
        iconName: "format-text-bold"
        title: i18n("Smooth edges")
        subtitle: i18n("Anti-aliasing: keep it on unless letters look blurry to you")
        model: [
            { value: "", text: i18n("System default") },
            { value: "true", text: i18n("On") },
            { value: "false", text: i18n("Off") }
        ]
        value: page.render.antialias
        onActivated: v => page.setRender({ antialias: v })
    }
    ExpanderCard {
        objectName: "exclude"
        visible: page.antialiasOn
        iconName: "format-font-size-less"
        title: i18n("Sharp edges for some sizes")
        subtitle: page.render.exclude ? i18n("No smoothing from %1 to %2 pt", page.render.excludeFrom, page.render.excludeTo)
                                      : i18n("Leave a range of sizes out of the smoothing")
        switchable: true
        isOn: page.render.exclude
        onSwitched: on => page.setRender({ exclude: on })
        SpinCard {
            title: i18n("From")
            suffix: " pt"
            from: 0; to: 100
            value: page.render.excludeFrom
            onChanged: v => page.setRender({ excludeFrom: v, excludeTo: Math.max(v, page.render.excludeTo) })
        }
        SpinCard {
            title: i18n("To")
            suffix: " pt"
            from: 0; to: 100
            value: page.render.excludeTo
            onChanged: v => page.setRender({ excludeTo: v, excludeFrom: Math.min(v, page.render.excludeFrom) })
        }
    }
    ComboCard {
        visible: page.antialiasOn
        iconName: "format-text-color"
        title: i18n("Sub-pixel rendering")
        subtitle: i18n("Sharper letters on flat screens; pick the order of the screen's colour dots (most use RGB)")
        model: [
            { value: "", text: i18n("System default") },
            { value: "none", text: i18n("Off") },
            { value: "rgb", text: "RGB" },
            { value: "bgr", text: "BGR" },
            { value: "vrgb", text: i18n("Vertical RGB") },
            { value: "vbgr", text: i18n("Vertical BGR") }
        ]
        value: page.render.subPixel
        onActivated: v => page.setRender({ subPixel: v })
    }
    ComboCard {
        visible: page.antialiasOn
        iconName: "format-align-vertical-center"
        title: i18n("Hinting")
        subtitle: i18n("Aligns letters to the pixels: sharper, but less true to their shape")
        model: [
            { value: "", text: i18n("System default") },
            { value: "hintnone", text: i18n("None") },
            { value: "hintslight", text: i18n("Slight") },
            { value: "hintmedium", text: i18n("Medium") },
            { value: "hintfull", text: i18n("Full") }
        ]
        value: page.render.hintStyle
        onActivated: v => page.setRender({ hintStyle: v })
    }

    // ---- Forced DPI (kcmfonts forceFontDPI, Xft.dpi of X11 apps) --------
    // Plasma 6.8 has no such option any more (X11 sessions are gone): X11
    // apps get Xft.dpi from the scale of Xwayland (kwinrc [Xwayland]
    // Scale, set by plasma-setup-xwayland). The forced value goes on top
    // with xrdb, and a hidden autostart entry merges it again after every
    // sign-in (Plasma sets its own value then); switched off, it goes.
    readonly property int forcedDpi: { Sys.revision; return Number(Sys.read("kcmfonts", "General", "forceFontDPI", 0)) || 0; }
    function setForcedDpi(dpi) {
        if (dpi > 0) Sys.write("kcmfonts", "General", "forceFontDPI", dpi);
        else Sys.reset("kcmfonts", "General", "forceFontDPI");
        LookFonts.applyXftDpi(dpi);
        notify();
    }
    SwitchCard {
        objectName: "forceDpi"
        iconName: "zoom-in"
        title: i18n("Fixed font DPI for X11 apps")
        subtitle: i18n("Makes the letters of older X11 apps bigger or smaller; kept after signing in again")
        isOn: page.forcedDpi > 0
        onSwitched: on => page.setForcedDpi(on ? 96 : 0)
    }
    SpinCard {
        objectName: "forceDpiValue"
        visible: page.forcedDpi > 0
        Layout.leftMargin: Kirigami.Units.gridUnit
        title: i18n("Dots per inch")
        subtitle: i18n("96 is the normal size")
        from: 48; to: 480
        value: page.forcedDpi > 0 ? page.forcedDpi : 96
        onChanged: v => page.setForcedDpi(v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "font"
        title: i18n("Font management")
        subtitle: i18n("Install, remove, enable and preview fonts")
        onClicked: page.moduleClicked("@fontmanagement")
    }
    SettingCard {
        iconName: "preferences-desktop-display"
        title: i18n("Display")
        subtitle: i18n("To make everything bigger, change the scale")
        onClicked: page.moduleClicked("@display")
    }
}
