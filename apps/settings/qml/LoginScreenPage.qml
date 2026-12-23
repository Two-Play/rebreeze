/*
    Own page "Login screen": the screen where you sign in, for the login
    manager in use: SDDM (theme, its background and clock, automatic
    sign-in, commands to shut down and restart, user range) or Plasma Login
    (background with all wallpaper settings, clock, preselected user and
    session, screen off, automatic sign-in). Both can take over the Plasma
    look (cursor, fonts, keyboard, screens).

    The files belong to the system: changes are collected and saved in
    one go through the same root helpers the KDE modules use (KAuth,
    org.kde.kcontrol.kcmsddm / kcmplasmalogin), which ask for the
    administrator password. The arguments come from LookLogin.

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
    title: i18n("Login screen")

    // "" = the page; "themes" = all SDDM themes
    property string level: ""
    trail: level === "themes" ? [i18n("Themes")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    // nothing is saved while true (tests)
    property bool dryRun: false
    // "sddm", "plasmalogin" or "" (settable for tests)
    property string manager: LookLogin.manager()
    readonly property bool sddm: manager === "sddm"
    readonly property bool plasmaLogin: manager === "plasmalogin"
    readonly property string helper: sddm ? "org.kde.kcontrol.kcmsddm" : "org.kde.kcontrol.kcmplasmalogin"

    // what the system has now, and the changes not saved yet
    readonly property var current: { LookLogin.revision; return sddm ? LookLogin.sddmSettings() : plasmaLogin ? LookLogin.plasmaLoginSettings() : ({}); }
    property var pending: ({})
    readonly property bool dirty: Object.keys(pending).length > 0
    function val(key, fallback) {
        if (pending[key] !== undefined) return pending[key];
        const v = current[key];
        // numbers and switches: an empty entry is the default too
        return v === undefined || (v === "" && fallback !== undefined && typeof fallback !== "string") ? fallback : v;
    }
    function flag(key, fallback) { const v = val(key, fallback); return v === true || v === "true"; }
    function change(key, value) {
        const p = Object.assign({}, pending);
        p[key] = value;
        pending = p;
    }
    function unchange(key) {
        const p = Object.assign({}, pending);
        delete p[key];
        pending = p;
    }
    function discard() { pending = {}; }
    // what the "apply the changes?" question of the window calls
    signal applied(bool ok)
    function apply() { save(); }
    function reset() { discard(); }
    // sessions are named by their file ("plasma.desktop"); old configs
    // may leave out the ending
    function sessionOf(key) {
        const v = String(val(key, ""));
        return v === "" || v.endsWith(".desktop") ? v : v + ".desktop";
    }

    // ---- SDDM values -----------------------------------------------------
    // goes up after "Get new login screens"
    property int downloads: 0
    readonly property var themes: { LookLogin.revision; downloads; return sddm ? LookLogin.sddmThemes() : []; }
    readonly property string themeId: String(val("Theme/Current", ""))
    readonly property var theme: themes.find(t => t.id === themeId) || null
    readonly property string themeBackground: pending._background !== undefined ? pending._background : (theme ? theme.background : "")
    readonly property bool showClock: pending._showClock !== undefined ? pending._showClock : (theme ? theme.showClock : true)

    // ---- common lists -----------------------------------------------------
    readonly property var uids: LookLogin.uidRange()
    readonly property var users: LookLogin.users(sddm ? Number(val("Users/MinimumUid", uids[0])) : uids[0],
                                                 sddm ? Number(val("Users/MaximumUid", uids[1])) : uids[1])
    readonly property var sessions: LookLogin.sessions()

    // ---- Plasma Login wallpaper ------------------------------------------
    readonly property string wallPlugin: String(val("Greeter/WallpaperPluginId", "org.kde.image"))
    function wallKey(key) { return "Greeter/Wallpaper/" + wallPlugin + "/General/" + key; }

    // ---- Saving ------------------------------------------------------------
    // the arguments of the helper's "save" for the changes so far
    function saveArgs() {
        if (sddm) {
            const values = {};
            for (const k of ["Autologin/User", "Autologin/Session", "Autologin/Relogin", "Users/MinimumUid", "Users/MaximumUid",
                             "General/HaltCommand", "General/RebootCommand"])
                values[k] = val(k, k === "Autologin/Relogin" ? false : k.endsWith("Uid") ? (k.startsWith("Users/Min") ? uids[0] : uids[1]) : "");
            return LookLogin.sddmSaveArgs(values, themeId, themeBackground, showClock);
        }
        // Plasma Login: only the changed keys, the helper gets the whole file
        const changes = {};
        for (const k in pending) if (!k.startsWith("_")) changes[k] = pending[k];
        return LookLogin.plasmaLoginSaveArgs(changes);
    }
    property string status: ""
    property bool failed: false
    function run(action, args) {
        page.status = "";
        if (page.dryRun) return;
        LookLogin.perform(helper + "." + action, args);
    }
    function save() { run("save", saveArgs()); }
    Connections {
        target: LookLogin
        function onDone(action, ok, message) {
            page.failed = !ok;
            if (ok && action.endsWith(".save")) page.pending = {};
            if (action.endsWith(".save")) page.applied(ok);
            page.status = ok ? (action.endsWith(".sync") ? i18n("The login screen now uses your Plasma settings.")
                              : action.endsWith(".reset") ? i18n("The login screen is back to its own settings.")
                              : i18n("Saved."))
                             : i18n("Could not save: %1", message);
        }
    }

    // ---- No login manager of KDE ------------------------------------------
    Notice {
        visible: !page.sddm && !page.plasmaLogin
        Layout.fillWidth: true
        type: "warning"
        text: i18n("Neither SDDM nor Plasma Login is the login manager of this system. Its settings cannot be changed here.")
    }

    // ---- Save bar (while there are changes) -------------------------------
    Notice {
        objectName: "saveBar"
        visible: page.dirty
        Layout.fillWidth: true
        text: i18n("The login screen belongs to the whole system. Saving asks for the administrator password.")
        actionText: LookLogin.busy ? i18n("Saving…") : i18n("Save")
        onAction: if (!LookLogin.busy) page.save()
    }
    RowLayout {
        visible: page.dirty
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Discard changes")
            icon.name: "edit-undo"
            enabled: !LookLogin.busy
            onClicked: page.discard()
        }
    }
    Notice {
        visible: page.status !== ""
        Layout.fillWidth: true
        type: page.failed ? "error" : "info"
        text: page.status
    }

    // ---- SDDM: theme ----------------------------------------------------
    component ThemeGrid: GridLayout {
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 13)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
    }
    component ThemeTile: PreviewTile {
        id: tile
        required property var modelData
        implicitHeight: Kirigami.Units.gridUnit * 9
        name: modelData.name
        current: modelData.id === page.themeId
        onClicked: {
            // the change rebuilds the list and with it this tile: what is
            // needed afterwards is taken first
            const p = page, id = modelData.id;
            // background and clock belong to the theme
            p.unchange("_background");
            p.unchange("_showClock");
            p.change("Theme/Current", id);
        }
        Image {
            anchors.fill: parent
            source: tile.modelData.preview ? Nav.fileUrl(tile.modelData.preview) : ""
            sourceSize.width: 400
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        QQC2.ToolButton {
            z: 2
            anchors.top: parent.top
            anchors.right: parent.right
            visible: tile.modelData.removable && !tile.current
            icon.name: "edit-delete"
            onClicked: { removeDialog.theme = tile.modelData; removeDialog.open(); }
            QQC2.ToolTip.text: i18n("Remove")
            QQC2.ToolTip.visible: hovered
            Accessible.name: i18n("Remove %1", tile.modelData.name)
        }
    }

    ColumnLayout {
        visible: page.sddm && page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Theme") }
        ThemeGrid {
            objectName: "sddmThemes"
            Repeater {
                // the current theme first, at most two rows here
                model: {
                    const cur = page.themes.filter(t => t.id === page.themeId);
                    return cur.concat(page.themes.filter(t => t.id !== page.themeId)).slice(0, 6);
                }
                delegate: ThemeTile {}
            }
        }
        SettingCard {
            visible: page.themes.length > 6
            iconName: "view-preview"
            title: i18n("All themes")
            subtitle: i18np("%1 theme", "%1 themes", page.themes.length)
            onClicked: page.level = "themes"
        }
        LookGetNew {
            knsrc: "sddmtheme.knsrc"
            title: i18n("Get new login screens")
            subtitle: i18n("SDDM themes from the KDE Store")
            onFinished: page.downloads++
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Install a theme from a file")
            subtitle: i18n("An SDDM theme archive (.tar.gz, .zip …)")
            chevron: false
            QQC2.Button {
                text: i18n("Browse…")
                enabled: !LookLogin.busy
                onClicked: themePicker.open()
            }
        }

        SectionLabel { visible: page.theme && page.theme.configFile !== ""; text: i18n("Theme settings") }
        SettingCard {
            visible: page.theme && page.theme.configFile !== ""
            iconName: "edit-image"
            title: i18n("Background")
            subtitle: page.themeBackground === "" ? i18n("Plain colour of the theme") : page.themeBackground.split("/").pop()
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    text: i18n("No picture")
                    visible: page.themeBackground !== ""
                    onClicked: page.change("_background", "")
                }
                QQC2.Button {
                    text: i18n("Browse…")
                    onClicked: backgroundPicker.open()
                }
            }
        }
        SwitchCard {
            visible: page.theme && page.theme.configFile !== ""
            iconName: "clock"
            title: i18n("Show the clock")
            isOn: page.showClock
            onSwitched: on => page.change("_showClock", on)
        }
    }
    ColumnLayout {
        visible: page.sddm && page.level === "themes"
        spacing: 4
        Layout.fillWidth: true
        ThemeGrid {
            Repeater {
                model: page.level === "themes" ? page.themes : []
                delegate: ThemeTile {}
            }
        }
    }

    // ---- Plasma Login: look -----------------------------------------------
    ColumnLayout {
        visible: page.plasmaLogin
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Background") }
        LookLockWallpaper {
            systemOnly: true
            plugin: page.wallPlugin
            reader: (key, fallback) => page.val(page.wallKey(key), fallback)
            onPluginChosen: id => page.change("Greeter/WallpaperPluginId", id)
            onEdited: (key, value) => page.change(page.wallKey(key), value)
        }
        SectionLabel { text: i18n("On the login screen") }
        SwitchCard {
            iconName: "clock"
            title: i18n("Show the clock")
            isOn: page.flag("Greeter/ShowClock", true)
            onSwitched: on => page.change("Greeter/ShowClock", on)
        }
        ComboCard {
            iconName: "user"
            title: i18n("Preselected user")
            model: [{ value: "", text: i18n("The last one") }].concat(page.users)
            value: String(page.val("Greeter/PreselectedUser", ""))
            onActivated: v => page.change("Greeter/PreselectedUser", v)
        }
        ComboCard {
            iconName: "preferences-system-windows"
            title: i18n("Preselected session")
            model: [{ value: "", text: i18n("The last one") }].concat(page.sessions)
            value: page.sessionOf("Greeter/PreselectedSession")
            onActivated: v => page.change("Greeter/PreselectedSession", v)
        }
        SpinCard {
            iconName: "video-display"
            title: i18n("Turn the screen off after")
            subtitle: i18n("While nobody signs in")
            suffix: " " + i18n("s")
            from: 0; to: 3600
            value: Number(page.val("Greeter/ScreenOffTimeout", 30))
            onChanged: v => page.change("Greeter/ScreenOffTimeout", v)
        }
    }

    // ---- Automatic sign-in (both) -----------------------------------------
    ColumnLayout {
        visible: (page.sddm || page.plasmaLogin) && page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Signing in") }
        ExpanderCard {
            objectName: "autologin"
            iconName: "user-identity"
            title: i18n("Sign in automatically")
            subtitle: i18n("Starts the desktop without asking for a password")
            switchable: true
            isOn: String(page.val("Autologin/User", "")) !== ""
            expanded: isOn
            onSwitched: on => {
                if (on) {
                    const me = page.users.find(u => u.value === Sys.run("id", ["-un"]).trim()) || page.users[0];
                    page.change("Autologin/User", me ? me.value : "");
                    if (String(page.val("Autologin/Session", "")) === "" && page.sessions.length > 0)
                        page.change("Autologin/Session", (page.sessions.find(s => s.value === "plasma.desktop") || page.sessions[0]).value);
                } else {
                    page.change("Autologin/User", "");
                }
            }
            ComboCard {
                title: i18n("User")
                model: page.users
                value: String(page.val("Autologin/User", ""))
                onActivated: v => page.change("Autologin/User", v)
            }
            ComboCard {
                title: i18n("Session")
                model: page.sessions
                value: page.sessionOf("Autologin/Session")
                onActivated: v => page.change("Autologin/Session", v)
            }
            SwitchCard {
                title: i18n("Sign in again after signing out")
                isOn: page.flag("Autologin/Relogin", false)
                onSwitched: on => page.change("Autologin/Relogin", on)
            }
        }
    }

    // ---- SDDM: advanced -----------------------------------------------------
    ColumnLayout {
        visible: page.sddm && page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Advanced") }
        TextCard {
            iconName: "system-shutdown"
            title: i18n("Shut down command")
            placeholder: "/usr/bin/systemctl poweroff"
            text: String(page.val("General/HaltCommand", ""))
            onAccepted: t => page.change("General/HaltCommand", t)
        }
        TextCard {
            iconName: "system-reboot"
            title: i18n("Restart command")
            placeholder: "/usr/bin/systemctl reboot"
            text: String(page.val("General/RebootCommand", ""))
            onAccepted: t => page.change("General/RebootCommand", t)
        }
        SpinCard {
            iconName: "user"
            title: i18n("Lowest user ID shown")
            from: 0; to: 2147483647
            value: Number(page.val("Users/MinimumUid", page.uids[0]))
            onChanged: v => page.change("Users/MinimumUid", v)
        }
        SpinCard {
            iconName: "user"
            title: i18n("Highest user ID shown")
            from: 0; to: 2147483647
            value: Number(page.val("Users/MaximumUid", page.uids[1]))
            onChanged: v => page.change("Users/MaximumUid", v)
        }
    }

    // ---- Plasma settings (both) ---------------------------------------------
    ColumnLayout {
        visible: (page.sddm || page.plasmaLogin) && page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Plasma settings") }
        SettingCard {
            objectName: "syncCard"
            iconName: "edit-copy"
            title: i18n("Use your Plasma settings")
            subtitle: page.sddm ? i18n("Pointer, font, Num Lock, screen layout and colours on the login screen too")
                                : i18n("Colours, pointer, fonts, keyboard layout, screens and night light on the login screen too")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    text: i18n("Apply")
                    enabled: !LookLogin.busy
                    onClicked: page.run("sync", page.sddm ? LookLogin.sddmSyncArgs() : LookLogin.plasmaLoginSyncArgs())
                }
                QQC2.Button {
                    text: i18n("Reset")
                    enabled: !LookLogin.busy
                    onClicked: page.run("reset", page.sddm ? LookLogin.sddmResetArgs() : ({}))
                }
            }
        }
    }

    // ---- Dialogs --------------------------------------------------------------
    FileDialog {
        id: themePicker
        title: i18n("Install a theme from a file")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Theme archives (*.tar.gz *.tar.xz *.tar.bz2 *.tgz *.zip)")]
        onAccepted: page.run("installtheme", LookLogin.sddmInstallArgs(Nav.localPath(selectedFile)))
    }
    FileDialog {
        id: backgroundPicker
        title: i18n("Choose a picture")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Pictures (*.jpg *.jpeg *.png *.webp *.avif *.svg)")]
        onAccepted: page.change("_background", Nav.localPath(selectedFile))
    }
    FormDialog {
        id: removeDialog
        property var theme: null
        title: theme ? i18n("Remove “%1”?", theme.name) : ""
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: page.run("uninstalltheme", LookLogin.sddmRemoveArgs(theme.path))
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18n("The theme is deleted from the system. This asks for the administrator password.")
        }
    }
}
