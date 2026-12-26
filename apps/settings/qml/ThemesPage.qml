/*
    Own page "Themes": accent colour, colour scheme, icons and pointer in
    one place, each as a grid of previews; a click applies it at once
    (with the same tools the KDE modules use). The ReBreeze schemes come
    first. Every theme kind has a level of its own with everything KDE's
    module for it offers (installing, removing, editing, options):
    colours (and the colour editor), icons, pointer, Plasma style,
    application style, GTK apps, window frame (with Breeze's window rules
    and all Klassy options) and global themes. The parts are in the
    Look*.qml files.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Themes")

    // "" = the page; the other values are levels (see levelTitles); a
    // level below another one names its parent in levelParents
    property string level: ""
    readonly property var levelTitles: ({
        colors: i18n("Colours"), coloredit: i18n("Edit colours"), icons: i18n("Icons"), cursors: i18n("Pointer"),
        plasma: i18n("Plasma style"), global: i18n("Global theme"), style: i18n("Application style"), gtk: i18n("GTK apps"),
        frame: i18n("Window frame"), exceptions: i18n("Settings for certain windows"), klassy: i18n("All options of Klassy"),
        klassypresets: i18n("Presets of Klassy"), klassyexceptions: i18n("Settings for certain windows")
    })
    readonly property var levelParents: ({ coloredit: "colors", exceptions: "frame", klassy: "frame", klassypresets: "frame", klassyexceptions: "frame" })
    trail: level === "" ? [] : (levelParents[level] ? [levelTitles[levelParents[level]], levelTitles[level]] : [levelTitles[level]])
    function goToLevel(index) {
        // colour changes that are not saved: ask first
        if (level === "coloredit" && colorEditor.dirty) {
            leaveIndex = index;
            leaveAsk.open();
            return;
        }
        leaveLevel(index);
    }
    function leaveLevel(index) {
        if (index === 0) level = "";
        else if (index === 1 && levelParents[level]) level = levelParents[level];
    }
    property int leaveIndex: 0
    ConfirmDialog {
        id: leaveAsk
        title: i18n("Save the colour changes?")
        text: i18n("The colours of this scheme were changed but not saved.")
        acceptText: i18n("Save")
        acceptIcon: "document-save"
        otherText: i18n("Discard")
        otherIcon: "edit-delete"
        onAccepted: { colorEditor.saveChanges(); page.leaveLevel(page.leaveIndex); }
        onOther: { colorEditor.reload(); page.leaveLevel(page.leaveIndex); close(); }
    }
    // what the window asks before it goes to another page
    readonly property bool dirty: level === "coloredit" && colorEditor.dirty
    function apply() { colorEditor.saveChanges(); }
    function reset() { colorEditor.reload(); }
    // the scheme open in the colour editor
    property string editedScheme: ""
    onLevelChanged: contentItem.contentY = 0

    // the lists of the theme kinds (the parts show them; tests read them here)
    readonly property var schemes: { LookThemes.revision; return LookThemes.schemes(); }
    readonly property string currentScheme: { Sys.revision; LookThemes.revision; return Sys.read("kdeglobals", "General", "ColorScheme", ""); }
    readonly property var icons: { LookThemes.revision; return LookThemes.iconThemes(); }
    readonly property var cursors: { LookThemes.revision; return LookThemes.cursorThemes(); }
    readonly property var globals: { LookThemes.revision; return LookThemes.globalThemes(); }
    readonly property var plasmaStyles: { LookThemes.revision; return LookThemes.plasmaStyles().map(s => s.id); }
    readonly property string currentPlasmaStyle: { Sys.revision; return Sys.read("plasmarc", "Theme", "name", "default"); }
    readonly property var widgetStyles: Sys.widgetStyles().filter(s => s.toLowerCase() !== "union")
    readonly property var unionStyles: { LookThemes.revision; return LookThemes.unionStyles(); }
    readonly property string currentUnionStyle: { Sys.revision; return Sys.read("kdeglobals", "KDE", "unionStyle", "breeze"); }
    readonly property var userGtkThemes: { LookThemes.revision; return LookThemes.userGtkThemes(); }
    readonly property var gtkThemes: { Sys.revision; LookThemes.revision; return Sys.gtkThemes(); }
    // what KDE's GTK settings module (kded "gtkconfig") currently set; asked
    // without waiting (kded may have to start first), again after each change
    property string currentGtkTheme: ""
    function readGtkTheme() {
        Sys.callThen(page, "session", "org.kde.kded6", "/GtkConfig", "org.kde.GtkConfig", "gtkTheme", [],
                     v => page.currentGtkTheme = v ? String(v) : "");
    }
    Component.onCompleted: readGtkTheme()
    Connections {
        target: Sys
        function onChanged() { page.readGtkTheme(); }
    }
    // whether the GTK theme also goes to Flatpak apps (the user's choice,
    // kept even while a built-in theme needs nothing there)
    readonly property bool gtkForFlatpak: {
        Sys.revision;
        const v = Sys.read("rebreezesettingsrc", "Themes", "GtkInFlatpak", "");
        return v === "" ? Sys.gtkThemeForFlatpak() : (v === true || v === "true");
    }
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
    // the plugin of the current frame (Breeze, Klassy, Aurorae)
    readonly property string currentFramePlugin: { Sys.revision; return Sys.read("kwinrc", "org.kde.kdecoration2", "library", "org.kde.breeze"); }
    Timer { id: later; interval: 1500; onTriggered: Sys.touch() }

    component Grid: GridLayout {
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
    }
    // a preview tile: content on top, name below, accent border if current

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        // ---- Colours -------------------------------------------------------
        SectionLabel { first: true; text: i18n("Colours") }
        LookColors {
            onOpenLevel: page.level = "colors"
            onEditScheme: id => { page.editedScheme = id; page.level = "coloredit"; }
        }

        // ---- Icons ---------------------------------------------------------
        SectionLabel { text: i18n("Icons") }
        LookIcons { onOpenLevel: page.level = "icons" }

        // ---- Pointer -------------------------------------------------------
        SectionLabel { text: i18n("Pointer") }
        LookCursors { onOpenLevel: page.level = "cursors" }

        // ---- Plasma style --------------------------------------------------
        SectionLabel { text: i18n("Panel and pop-ups") }
        SettingCard {
            objectName: "plasmaEntry"
            iconName: "user-desktop"
            title: i18n("Plasma style")
            subtitle: i18n("Look of the panel, the start menu and pop-ups")
            onClicked: page.level = "plasma"
            QQC2.Label {
                textFormat: Text.PlainText
                text: { const s = LookThemes.plasmaStyles().find(s => s.id === page.currentPlasmaStyle); return page.currentPlasmaStyle === "default" ? "Breeze" : (s ? s.name : page.currentPlasmaStyle); }
                color: Style.subText
            }
        }

        // ---- Windows -------------------------------------------------------
        SectionLabel { text: i18n("Windows") }
        SettingCard {
            objectName: "styleEntry"
            iconName: "window"
            title: i18n("Application style")
            subtitle: i18n("Buttons, lists, menus and toolbars inside the apps")
            onClicked: page.level = "style"
            QQC2.Label { text: page.currentStyleName; color: Style.subText }
        }
        SettingCard {
            objectName: "gtkEntry"
            iconName: "preferences-desktop-theme-applications"
            title: i18n("GTK apps")
            subtitle: i18n("The look of GNOME and other GTK apps (Firefox, GIMP, Inkscape …)")
            visible: page.currentGtkTheme !== "" || page.gtkThemes.length > 2
            onClicked: page.level = "gtk"
            QQC2.Label { text: page.currentGtkTheme; color: Style.subText }
        }
        SettingCard {
            objectName: "frameEntry"
            iconName: "window-duplicate"
            title: i18n("Window frame")
            subtitle: i18n("Title bar, its buttons and the border of windows")
            onClicked: page.level = "frame"
            QQC2.Label { text: (page.decorations.find(d => d.current) || { text: "" }).text; color: Style.subText }
        }

        // ---- Global theme --------------------------------------------------
        SectionLabel { text: i18n("Global theme") }
        LookGlobal {
            onOpenLevel: page.level = "global"
            onOpenPage: id => page.moduleClicked(id)
        }
    }

    // ---- Levels of the theme kinds ----------------------------------------
    LookColors {
        visible: page.level === "colors"
        full: true
        onEditScheme: id => { page.editedScheme = id; page.level = "coloredit"; }
    }
    LookColorEditor {
        id: colorEditor
        visible: page.level === "coloredit"
        schemeId: page.level === "coloredit" ? page.editedScheme : ""
        onDone: id => page.editedScheme = id
    }
    LookIcons { visible: page.level === "icons"; full: true }
    LookCursors { visible: page.level === "cursors"; full: true }
    LookPlasmaStyle { visible: page.level === "plasma" }
    LookGlobal {
        visible: page.level === "global"
        full: true
        onOpenPage: id => page.moduleClicked(id)
    }
    LookFrameExceptions { visible: page.level === "exceptions" }
    LookKlassyPresets { visible: page.level === "klassypresets" }
    LookKlassyExceptions { visible: page.level === "klassyexceptions" }
    ColumnLayout {
        visible: page.level === "klassy"
        spacing: 4
        Layout.fillWidth: true
        Kirigami.SearchField { id: klassySearch; Layout.fillWidth: true }
        LookKcfgOptions {
            objectName: "klassyOptions"
            kcfg: page.level === "klassy" ? "klassy-decoration" : ""
            file: "klassy/klassyrc"
            labels: LookKlassyLabels {}
            skipGroups: ["Global", "Exceptions"]
            filter: klassySearch.text
            onEdited: {
                Sys.emitSignal("/KlassyDecoration", "org.kde.Klassy.Style", "reparseConfiguration");
                Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
            }
        }
    }

    // ---- Levels: every choice as a picture -----------------------------
    // the controls of the pictures for the application styles
    readonly property var sampleLabels: [i18n("Cancel"), i18n("OK"), i18n("Option"), i18n("Choice"), i18n("List"), i18n("Text")]
    readonly property string currentStyleName: page.widgetStyles.find(s => s.toLowerCase() === page.currentWidgetStyle.toLowerCase()) || page.currentWidgetStyle
    function applyStyle(v) {
        Sys.write("kdeglobals", "KDE", "widgetStyle", v);
        Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [2, 0]);   // StyleChanged
        Sys.touch();
    }
    function applyGtk(v) {
        Sys.callAsync("session", "org.kde.kded6", "/GtkConfig", "org.kde.GtkConfig", "setGtkTheme", [v]);
        // KDE's setting reaches GTK 3 only: GTK 4 and Flatpak apps too
        Sys.applyGtkTheme(v, page.gtkForFlatpak);
        later.restart();
    }
    function applyFrame(v) {
        Sys.run("/usr/libexec/kwin-applywindowdecoration", [v]);
        Sys.touch();
    }
    // the frame plugin of a theme as kwin-applywindowdecoration names it
    readonly property var decorationPlugins: Previews.decorationPlugins()
    function framePlugin(theme) {
        if (theme.startsWith("__aurorae__") || theme.startsWith("kwin4_decoration_qml_"))
            return { plugin: "org.kde.kwin.aurorae", theme: theme };
        const p = decorationPlugins.find(p => p.name === theme || p.id === theme);
        return p ? { plugin: p.id, theme: "" } : null;
    }

    // wider tiles for the larger pictures
    component WideGrid: GridLayout {
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 14)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
    }
    // a picture drawn in the background (see Previews): busy while it is
    // being drawn, a plain sign if it could not be drawn
    component Shot: Item {
        id: shot
        property string source
        anchors.fill: parent
        Image {
            anchors.fill: parent
            source: shot.source.length > 1 ? shot.source : ""
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            asynchronous: true
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
        }
        QQC2.BusyIndicator {
            anchors.centerIn: parent
            running: shot.source === ""
            visible: running
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            visible: shot.source === "!"
            width: Kirigami.Units.iconSizes.medium
            height: width
            source: "image-missing"
            isMask: true
            color: Style.subText
        }
    }
    // a small GTK window in the colours of its theme
    component GtkMock: Rectangle {
        id: mock
        property var colors: ({})
        readonly property color bg: colors.bg || Style.window
        readonly property color fg: colors.fg || Style.text
        readonly property color base: colors.base || Style.card
        readonly property color text: colors.text || fg
        readonly property color accent: colors.accent || Style.accent
        readonly property color header: colors.header || Qt.darker(bg, 1.12)
        anchors.fill: parent
        radius: Style.radius
        color: bg
        border.color: Qt.rgba(0.5, 0.5, 0.5, 0.35)
        clip: true
        // header bar: title and the close button
        Rectangle {
            id: bar
            width: parent.width; height: parent.height * 0.22
            radius: mock.radius
            color: mock.header
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
            Rectangle { anchors.centerIn: parent; width: parent.width * 0.3; height: 4; radius: 2; color: mock.fg; opacity: 0.8 }
            Rectangle {
                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                width: parent.height * 0.45; height: width; radius: width / 2; color: Qt.rgba(mock.fg.r, mock.fg.g, mock.fg.b, 0.15)
            }
        }
        // a list on the view colour
        Rectangle {
            x: 8; y: bar.height + 8
            width: parent.width * 0.5; height: parent.height - bar.height - 16
            radius: 4
            color: mock.base
            Column {
                x: 6; y: 7; spacing: 6
                Repeater {
                    model: [0.7, 0.5, 0.6]
                    delegate: Rectangle { required property real modelData; width: (mock.width * 0.5 - 12) * modelData; height: 3; radius: 1.5; color: mock.text; opacity: 0.55 }
                }
            }
            Rectangle { x: 3; y: parent.height - 13; width: parent.width - 6; height: 10; radius: 3; color: mock.accent }
        }
        // a suggested button, a plain one and a switch
        Column {
            x: parent.width * 0.5 + 16; y: bar.height + 8
            spacing: 6
            Rectangle { width: mock.width * 0.5 - 24; height: 12; radius: 4; color: mock.accent }
            Rectangle { width: mock.width * 0.5 - 24; height: 12; radius: 4; color: "transparent"; border.color: Qt.rgba(mock.fg.r, mock.fg.g, mock.fg.b, 0.3) }
            Rectangle {
                width: 22; height: 12; radius: 6; color: mock.accent
                Rectangle { x: parent.width - width - 2; y: 2; width: 8; height: 8; radius: 4; color: "white" }
            }
        }
    }

    // ---- Level: application style ---------------------------------------
    ColumnLayout {
        visible: page.level === "style"
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("How buttons, lists and menus look inside the apps. Open apps change at once.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        WideGrid {
            objectName: "styleGrid"
            Repeater {
                model: page.level === "style" ? page.widgetStyles : []
                delegate: PreviewTile {
                    required property string modelData
                    implicitHeight: Kirigami.Units.gridUnit * 10
                    name: modelData
                    current: modelData.toLowerCase() === page.currentWidgetStyle.toLowerCase()
                    onClicked: page.applyStyle(modelData)
                    Shot { source: { Previews.revision; return Previews.style(modelData, page.sampleLabels); } }
                }
            }
        }
        // Union styles (the new style engine): the style "Union" with one of them
        SectionLabel { visible: page.unionStyles.length > 0; text: i18n("Union styles (in development)") }
        Grid {
            visible: page.unionStyles.length > 0
            Repeater {
                model: page.level === "style" ? page.unionStyles : []
                delegate: PreviewTile {
                    required property var modelData
                    name: modelData.name
                    current: page.currentWidgetStyle.toLowerCase() === "union" && page.currentUnionStyle === modelData.id
                    onClicked: { Sys.write("kdeglobals", "KDE", "unionStyle", modelData.id); page.applyStyle("Union"); }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.large; height: width
                        source: "preferences-desktop-theme-applications"
                    }
                }
            }
        }
        // styles installed into the home folder can be removed (to the trash)
        Repeater {
            model: page.level === "style" ? page.unionStyles.filter(u => u.removable) : []
            delegate: SettingCard {
                required property var modelData
                objectName: "unionRemove-" + modelData.id
                iconName: "preferences-desktop-theme-applications"
                title: modelData.name
                subtitle: i18n("Installed by you")
                chevron: false
                QQC2.Button {
                    text: i18n("Remove")
                    icon.name: "edit-delete"
                    enabled: !(page.currentWidgetStyle.toLowerCase() === "union" && page.currentUnionStyle === modelData.id)
                    QQC2.ToolTip.visible: hovered && !enabled
                    QQC2.ToolTip.text: i18n("Choose another style first")
                    onClicked: page.ask(i18n("Remove this style?"), modelData.name || modelData.id, () => LookThemes.removeFolderTheme("union", modelData.id))
                }
            }
        }
        LookStyleOptions { style: page.currentWidgetStyle }
    }

    // ---- Level: GTK apps --------------------------------------------------
    ColumnLayout {
        visible: page.level === "gtk"
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("The colours of each theme. Apps that are already open take the theme when they are started again.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Grid {
            objectName: "gtkGrid"
            Repeater {
                model: page.level === "gtk" ? page.gtkThemes : []
                delegate: PreviewTile {
                    required property string modelData
                    implicitHeight: Kirigami.Units.gridUnit * 7
                    name: modelData
                    current: modelData === page.currentGtkTheme
                    onClicked: page.applyGtk(modelData)
                    GtkMock { colors: Sys.gtkThemeColors(modelData) }
                    QQC2.RoundButton {
                        visible: page.userGtkThemes.indexOf(modelData) >= 0 && !current
                        anchors.top: parent.top
                        anchors.right: parent.right
                        icon.name: "edit-delete"
                        width: Kirigami.Units.gridUnit * 1.5; height: width
                        onClicked: page.ask(i18n("Move this theme to the trash?"), modelData, () => { LookThemes.removeFolderTheme("gtk", modelData); later.restart(); })
                        QQC2.ToolTip.text: i18n("Move to the trash")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
        SettingCard {
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            iconName: "view-preview"
            title: i18n("Try it in a GTK window")
            subtitle: i18n("Opens a window with all controls in the chosen theme")
            enabled: page.currentGtkTheme !== ""
            onClicked: Sys.callAsync("session", "org.kde.kded6", "/GtkConfig", "org.kde.GtkConfig", "showGtkThemePreview", [page.currentGtkTheme])
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Install a GTK theme from a file")
            subtitle: i18n("A theme archive (.tar.xz, .tar.gz, .tar.bz2)")
            onClicked: gtkInstall.open()
        }
        Notice { id: gtkMessage; visible: text !== ""; text: "" }
        FileDialog {
            id: gtkInstall
            title: i18n("Install a GTK theme")
            currentFolder: Nav.fileUrl(Sys.homePath())
            nameFilters: [i18n("Theme archives (*.tar.gz *.tgz *.tar.bz2 *.tar.xz)")]
            onAccepted: {
                // unpacked in a thread; LookThemes.archiveInstalled tells how it went
                gtkMessage.type = "info";
                gtkMessage.text = i18n("Installing the archive …");
                LookThemes.installArchiveAsync(String(selectedFile), "gtk");
            }
            property var archiveDone: Connections {
                target: LookThemes
                function onArchiveInstalled(kind, err) {
                    if (kind !== "gtk") return;
                    gtkMessage.type = err === "" ? "positive" : "error";
                    gtkMessage.text = err === "" ? i18n("The GTK theme was installed.") : i18n("The GTK theme could not be installed: %1", err);
                }
            }
        }
        SwitchCard {
            objectName: "gtkFlatpak"
            iconName: "flatpak-discover"
            title: i18n("GTK theme in Flatpak apps too")
            subtitle: i18n("Lets all Flatpak apps read your themes. Takes effect when an app is started again.")
            isOn: page.gtkForFlatpak
            onSwitched: on => {
                Sys.write("rebreezesettingsrc", "Themes", "GtkInFlatpak", on);
                Sys.applyGtkTheme(page.currentGtkTheme, on);
            }
        }
    }

    // ---- Level: window frame ---------------------------------------------
    ColumnLayout {
        visible: page.level === "frame"
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("The title bar of every window. It changes at once.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        WideGrid {
            objectName: "frameGrid"
            Repeater {
                model: page.level === "frame" ? page.decorations : []
                delegate: PreviewTile {
                    required property var modelData
                    readonly property var plugin: page.framePlugin(modelData.value)
                    implicitHeight: Kirigami.Units.gridUnit * 10
                    name: modelData.text
                    current: modelData.current
                    onClicked: page.applyFrame(modelData.value)
                    Shot { source: { Previews.revision; return plugin ? Previews.decoration(plugin.plugin, plugin.theme, i18n("Window")) : "!"; } }
                }
            }
        }
        LookFrame {
            plugin: page.currentFramePlugin
            theme: page.currentDecoration
            onOpenLevel: l => page.level = l
        }
    }

    // "Get new …" of each level: KDE's download window, the lists read
    // again when it is closed (LookThemes.revision)
    Repeater {
        model: [
            ["colors", "colorschemes.knsrc", i18n("Get new colour schemes")],
            ["icons", "icons.knsrc", i18n("Get new icon themes")],
            ["cursors", "xcursor.knsrc", i18n("Get new pointer themes")],
            ["plasma", "plasma-themes.knsrc", i18n("Get new Plasma styles")],
            ["global", "lookandfeel.knsrc", i18n("Get new global themes")],
            ["gtk", "gtk_themes.knsrc", i18n("Get new GTK themes")],
            ["frame", "window-decorations.knsrc", i18n("Get new window frames")],
            ["frame", "aurorae.knsrc", i18n("Get new Aurorae window frames")]
        ]
        delegate: LookGetNew {
            required property var modelData
            visible: page.level === modelData[0] && LookThemes.canGetNew()
            knsrc: modelData[1]
            title: modelData[2]
        }
    }

    // asks before something is removed
    function ask(title, text, action) {
        sure.title = title;
        sure.text = text;
        sure.action = action;
        sure.open();
    }
    ConfirmDialog {
        id: sure
        property var action: null
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (action) action()
    }
}
