/*
    Own page "Themes": colour scheme, icons and pointer in one place, each
    as a grid of previews; a click applies it at once (with the same tools
    the KDE modules use). The ReBreeze schemes come first.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Themes")

    readonly property var schemes: {
        Sys.revision;
        const list = Sys.colorSchemes();
        // ReBreeze first
        return list.filter(s => s.id.startsWith("ReBreeze")).concat(list.filter(s => !s.id.startsWith("ReBreeze")));
    }
    readonly property string currentScheme: { Sys.revision; return Sys.read("kdeglobals", "General", "ColorScheme", ""); }
    readonly property var icons: Sys.iconThemes()
    readonly property string currentIcons: { Sys.revision; return Sys.read("kdeglobals", "Icons", "Theme", "breeze"); }
    readonly property var cursors: {
        const out = [];
        for (const line of Sys.run("plasma-apply-cursortheme", ["--list-themes"]).split("\n")) {
            const m = line.match(/\*\s+(.+?)\s+\[([^\]]+)\]/);
            if (m) out.push({ id: m[2], name: m[1] });
        }
        return out;
    }
    readonly property string currentCursor: { Sys.revision; return Sys.read("kcminputrc", "Mouse", "cursorTheme", "breeze_cursors"); }
    readonly property var globals: Sys.lookAndFeels()
    readonly property string currentGlobal: { Sys.revision; return Sys.read("kdeglobals", "KDE", "LookAndFeelPackage", ""); }
    readonly property var plasmaStyles: {
        Sys.revision;
        const out = [];
        for (const line of Sys.run("plasma-apply-desktoptheme", ["--list-themes"]).split("\n")) {
            const m = line.match(/^\s*\*\s+(\S+)/);
            if (m) out.push(m[1]);
        }
        return out;
    }
    readonly property string currentPlasmaStyle: { Sys.revision; return Sys.read("plasmarc", "Theme", "name", "default"); }
    readonly property var widgetStyles: Sys.widgetStyles()
    readonly property string currentWidgetStyle: { Sys.revision; return Sys.read("kdeglobals", "KDE", "widgetStyle", "Breeze"); }
    // window decorations: [{value: theme, text: name}] and the current one
    readonly property var decorations: {
        Sys.revision;
        const out = [];
        for (const line of Sys.run("/usr/libexec/kwin-applywindowdecoration", ["--list-themes"]).split("\n")) {
            const m = line.match(/^\s*\*\s+(.+?)\s+\(.*?:\s*(.+?)(\s+-\s+.*)?\)\s*$/);
            if (m) out.push({ value: m[2], text: m[1], current: !!m[3] });
        }
        return out;
    }
    readonly property string currentDecoration: { const d = decorations.find(d => d.current); return d ? d.value : ""; }
    Timer { id: later; interval: 1500; onTriggered: Sys.touch() }

    component Grid: GridLayout {
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
    }
    // a preview tile: content on top, name below, accent border if current
    component Tile: QQC2.AbstractButton {
        id: tile
        property string name
        property bool current
        default property alias preview: previewHost.data
        hoverEnabled: true
        activeFocusOnTab: true
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: Kirigami.Units.gridUnit * 6.2
        Accessible.name: name
        background: Rectangle {
            radius: Style.radius
            color: tile.hovered && !tile.current ? Style.cardHover : Style.card
            border.width: tile.current || tile.visualFocus ? 2 : 1
            border.color: tile.current || tile.visualFocus ? Style.accent : Style.cardBorder
        }
        contentItem: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Item {
                id: previewHost
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: Kirigami.Units.smallSpacing * 2
                Layout.bottomMargin: 0
            }
            QQC2.Label {
                text: tile.name
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                color: tile.current ? Style.accent : Style.text
                Layout.fillWidth: true
                Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing
            }
        }
    }

    // ---- Colours -------------------------------------------------------
    SectionLabel { first: true; text: i18n("Colours") }
    Grid {
        Repeater {
            model: page.schemes
            delegate: Tile {
                required property var modelData
                name: modelData.name
                current: modelData.id === page.currentScheme
                onClicked: { Desktop.setColorScheme(modelData.id); later.restart(); }
                // a tiny window in the scheme's colours
                Rectangle {
                    anchors.fill: parent
                    radius: Style.radius - 2
                    color: modelData.window || "#333"
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                    Rectangle {
                        x: parent.width * 0.3; y: 6
                        width: parent.width * 0.7 - 6; height: parent.height - 12
                        radius: 3
                        color: modelData.view || "#222"
                        Rectangle { x: 6; y: 6; width: parent.width * 0.55; height: 5; radius: 2.5; color: modelData.accent || "#48f" }
                        Rectangle { x: 6; y: 15; width: parent.width * 0.75; height: 3; radius: 1.5; color: modelData.text || "#ccc"; opacity: 0.6 }
                        Rectangle { x: 6; y: 22; width: parent.width * 0.6; height: 3; radius: 1.5; color: modelData.text || "#ccc"; opacity: 0.4 }
                    }
                    Rectangle { x: 6; y: 8; width: parent.width * 0.3 - 12; height: 3; radius: 1.5; color: modelData.text || "#ccc"; opacity: 0.6 }
                    Rectangle { x: 6; y: 15; width: parent.width * 0.3 - 12; height: 3; radius: 1.5; color: modelData.accent || "#48f" }
                }
            }
        }
    }

    // ---- Icons ---------------------------------------------------------
    SectionLabel { text: i18n("Icons") }
    Grid {
        Repeater {
            model: page.icons
            delegate: Tile {
                id: iconTile
                required property var modelData
                name: modelData.name
                current: modelData.id === page.currentIcons
                onClicked: { Sys.start("/usr/libexec/plasma-changeicons", [modelData.id]); later.restart(); }
                Row {
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: ["folder", "user-home", "utilities-terminal", "internet-web-browser"]
                        delegate: Image {
                            required property string modelData
                            width: Kirigami.Units.iconSizes.medium
                            height: width
                            sourceSize.width: width * 2
                            sourceSize.height: height * 2
                            source: { const f = Sys.themeIcon(iconTile.modelData.id, modelData); return f ? "file://" + f : ""; }
                            asynchronous: true
                        }
                    }
                }
            }
        }
    }

    // ---- Pointer -------------------------------------------------------
    SectionLabel { text: i18n("Pointer") }
    Grid {
        Repeater {
            model: page.cursors
            delegate: Tile {
                required property var modelData
                implicitHeight: Kirigami.Units.gridUnit * 4.5
                name: modelData.name
                current: modelData.id === page.currentCursor
                onClicked: { Sys.run("plasma-apply-cursortheme", [modelData.id]); later.restart(); }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.smallMedium
                    height: width
                    source: "input-mouse"
                    isMask: true
                    color: Style.text
                }
            }
        }
    }

    // ---- Plasma style --------------------------------------------------
    SectionLabel { text: i18n("Panel and pop-ups") }
    ComboCard {
        iconName: "user-desktop"
        title: i18n("Plasma style")
        subtitle: i18n("Look of the panel, the start menu and pop-ups")
        // the current style is listed even if the tool does not report it
        model: (page.plasmaStyles.indexOf(page.currentPlasmaStyle) < 0 ? page.plasmaStyles.concat([page.currentPlasmaStyle]) : page.plasmaStyles)
            .map(s => ({ value: s, text: s === "default" ? "Breeze" : s }))
        value: page.currentPlasmaStyle
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => { Sys.start("plasma-apply-desktoptheme", [v]); later.restart(); }
    }

    // ---- Windows -------------------------------------------------------
    SectionLabel { text: i18n("Windows") }
    ComboCard {
        iconName: "window"
        title: i18n("Application style")
        subtitle: i18n("Buttons, lists and menus inside the apps")
        model: page.widgetStyles.map(s => ({ value: s, text: s }))
        value: page.widgetStyles.find(s => s.toLowerCase() === page.currentWidgetStyle.toLowerCase()) || page.currentWidgetStyle
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => {
            Sys.write("kdeglobals", "KDE", "widgetStyle", v);
            Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [2, 0]);   // StyleChanged
            Sys.touch();
        }
    }
    ComboCard {
        iconName: "window-duplicate"
        title: i18n("Window frame")
        subtitle: i18n("Title bar and the buttons to close, maximise and minimise")
        model: page.decorations
        value: page.currentDecoration
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => { Sys.run("/usr/libexec/kwin-applywindowdecoration", [v]); Sys.touch(); }
    }

    // ---- Global theme --------------------------------------------------
    SectionLabel { text: i18n("Global theme") }
    QQC2.Label {
        text: i18n("A global theme changes colours, icons, pointer, window style and the start screen in one go. Panels and widgets stay as they are.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Grid {
        Repeater {
            model: page.globals
            delegate: Tile {
                required property var modelData
                implicitHeight: Kirigami.Units.gridUnit * 8
                name: modelData.name
                current: modelData.id === page.currentGlobal
                onClicked: if (!current) { globalDialog.theme = modelData; globalDialog.open(); }
                Image {
                    anchors.fill: parent
                    source: modelData.preview ? "file://" + modelData.preview : ""
                    sourceSize.width: 360
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
            }
        }
    }
    QQC2.Dialog {
        id: globalDialog
        property var theme: null
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: theme ? i18n("Use “%1”?", theme.name) : ""
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        QQC2.Label {
            width: Kirigami.Units.gridUnit * 20
            wrapMode: Text.Wrap
            text: i18n("Colours, icons, pointer and window style are replaced by the ones of this theme. Panels and widgets stay.")
        }
        onAccepted: { Sys.start("plasma-apply-lookandfeel", ["--apply", theme.id]); later.restart(); }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "color-picker"
        title: i18n("Edit colour schemes")
        subtitle: i18n("Change single colours, import and download schemes")
        onClicked: page.moduleClicked("kcm_colors")
    }
    SettingCard {
        iconName: "view-list-icons"
        title: i18n("More icon settings")
        subtitle: i18n("Icon sizes, install and download themes")
        onClicked: page.moduleClicked("kcm_icons")
    }
    SettingCard {
        iconName: "input-mouse"
        title: i18n("More pointer settings")
        subtitle: i18n("Pointer size, launch feedback, download themes")
        onClicked: page.moduleClicked("kcm_cursortheme")
    }
    SettingCard {
        iconName: "window"
        title: i18n("More application style settings")
        subtitle: i18n("Toolbar icons, GTK apps and the options of the style")
        onClicked: page.moduleClicked("kcm_style")
    }
    SettingCard {
        iconName: "window-duplicate"
        title: i18n("More window frame settings")
        subtitle: i18n("Button order, frame size and the options of the frame")
        onClicked: page.moduleClicked("kcm_kwindecoration")
    }
    SettingCard {
        iconName: "games-config-theme"
        title: i18n("More global theme settings")
        subtitle: i18n("Also replace the panel layout, download themes")
        onClicked: page.moduleClicked("kcm_lookandfeel")
    }
}
