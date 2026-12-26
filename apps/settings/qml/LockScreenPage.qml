/*
    Own page "Lock screen": when the screen locks, how soon a password is
    needed, the key to lock it, and (one level deeper) how it looks: the
    background with all settings of its wallpaper plugin, the clock and
    the media controls. Everything lives in kscreenlockerrc like in the
    KDE module; the screen locker is told to re-read it. The key is a
    global shortcut of ksmserver ("Lock Session").

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Lock screen")

    // "" = the page, "look" = background, clock and media controls
    property string level: ""
    trail: level === "look" ? [i18n("Appearance")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property string file: "kscreenlockerrc"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(file, "Daemon", key, fallback);
    }
    function flag(v) { return v === true || v === "true"; }
    // tells the screen locker to read its settings again (like the module)
    function reload() {
        Sys.call("session", "org.freedesktop.ScreenSaver", "/ScreenSaver", "org.kde.screensaver", "configure");
    }
    function set(key, value) {
        Sys.write(file, "Daemon", key, value);
        reload();
    }

    // ---- Appearance values ----------------------------------------------
    readonly property string plugin: { Sys.revision; return String(Sys.read(file, "Greeter", "WallpaperPlugin", "org.kde.image")); }
    function wallGet(key, fallback) {
        Sys.revision;
        return Sys.read(file, "Greeter/Wallpaper/" + plugin + "/General", key, fallback);
    }
    function wallSet(key, value) {
        Sys.write(file, "Greeter/Wallpaper/" + plugin + "/General", key, value);
        reload();
    }
    function lnf(key, fallback) {
        Sys.revision;
        return flag(Sys.read(file, "Greeter/LnF/General", key, fallback));
    }
    function setLnf(key, value) {
        Sys.write(file, "Greeter/LnF/General", key, value);
        reload();
    }
    readonly property string picture: {
        Sys.revision;
        if (plugin !== "org.kde.image") return "";
        const img = String(wallGet("Image", ""));
        if (img === "") return Desktop.wallpaper;
        const path = img.replace(/^file:\/\//, "");
        // a wallpaper package: one of its pictures
        if (Sys.exists(path + "/contents/images")) {
            const files = Sys.listDir(path + "/contents/images", "*");
            return files.length > 0 ? Nav.fileUrl(path + "/contents/images/" + files[files.length - 1]) : "";
        }
        return Nav.fileUrl(path);
    }

    // ---- ReBreeze lock screen (lockscreen.sh) ---------------------------
    // installed by ./lockscreen.sh enable; its guard reads this switch at
    // every sign-in, so a change shows after the next one
    readonly property bool ownInstalled: { Sys.revision; return Sys.hasData("plasma/shells/org.kde.rebreeze.lockscreen/metadata.json"); }
    readonly property bool ownOn: { Sys.revision; return ownInstalled && flag(Sys.read("rebreezerc", "LockScreen", "Enabled", true)); }

    // ---- Lock key (kglobalaccel) ----------------------------------------
    property int keyTick: 0
    readonly property var lockShortcut: {
        page.keyTick;
        return Sys.shortcuts().find(s => s.component === "ksmserver" && s.action === "Lock Session") || null;
    }

    // ---- Preview (both levels) ------------------------------------------
    Item {
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        implicitHeight: Kirigami.Units.gridUnit * 11
        Item {
            id: frame
            width: Kirigami.Units.gridUnit * 18
            height: parent.height
            Image {
                id: wall
                anchors.fill: parent
                source: page.picture
                sourceSize.width: 720
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            Rectangle { id: mask; anchors.fill: parent; radius: Style.radius * 1.5; layer.enabled: true; visible: false }
            // plain colour, other plugins and while the picture loads
            Rectangle {
                anchors.fill: parent
                radius: mask.radius
                color: page.plugin === "org.kde.color" ? String(page.wallGet("Color", "#1d99f3")).replace(/^(\d+),(\d+),(\d+)$/, (m, r, g, b) => "#" + [r, g, b].map(x => Number(x).toString(16).padStart(2, "0")).join(""))
                                                       : Style.cardHover
                visible: wall.status !== Image.Ready
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                maskEnabled: true
                maskSource: mask
                visible: wall.status === Image.Ready
            }
            // clock like on the lock screen
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0
                visible: page.lnf("alwaysShowClock", true)
                QQC2.Label {
                    text: Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat))
                    color: "white"
                    font.pixelSize: Kirigami.Units.gridUnit * 2.4
                    font.weight: Font.Light
                    Layout.alignment: Qt.AlignHCenter
                }
                QQC2.Label {
                    text: Qt.formatDate(new Date(), "dddd, d. MMMM")
                    color: "white"
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
        QQC2.Button {
            visible: page.level === ""
            anchors.left: frame.right
            anchors.leftMargin: Kirigami.Units.gridUnit
            anchors.verticalCenter: parent.verticalCenter
            text: i18n("Change the look")
            icon.name: "edit-image"
            onClicked: page.level = "look"
        }
    }

    // ---- The page itself -----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Locking") }
        ComboCard {
            objectName: "lockAfter"
            iconName: "chronometer"
            title: i18n("Lock automatically")
            subtitle: i18n("When the PC has not been used for a while")
            model: {
                const list = [1, 2, 5, 10, 15, 30];
                const cur = Number(page.get("Timeout", 5));
                if (page.flag(page.get("Autolock", true)) && list.indexOf(cur) < 0) list.push(cur);
                return [{ value: 0, text: i18n("Never") }]
                    .concat(list.sort((a, b) => a - b).map(m => ({ value: m, text: i18np("After %1 minute", "After %1 minutes", m) })))
                    .concat([{ value: -1, text: i18n("Custom…") }]);
            }
            value: page.flag(page.get("Autolock", true)) ? Number(page.get("Timeout", 5)) : 0
            onActivated: v => {
                if (v === -1) { custom.target = "Timeout"; custom.open(); return; }
                page.set("Autolock", v !== 0);
                if (v !== 0) page.set("Timeout", v);
            }
        }
        ComboCard {
            objectName: "lockGrace"
            enabled: page.flag(page.get("Autolock", true))
            iconName: "object-locked"
            title: i18n("Ask for the password")
            subtitle: i18n("Moving the mouse right after locking unlocks without a password")
            model: {
                const list = [0, 5, 30, 60, 300, 900];
                const cur = Number(page.get("LockGrace", 5));
                if (page.flag(page.get("RequirePassword", true)) && list.indexOf(cur) < 0) list.push(cur);
                return list.sort((a, b) => a - b).map(s => ({
                    value: s,
                    text: s === 0 ? i18n("Immediately")
                        : s < 60 || s % 60 !== 0 ? i18np("After %1 second", "After %1 seconds", s) : i18np("After %1 minute", "After %1 minutes", s / 60)
                })).concat([{ value: -1, text: i18n("Never") }, { value: -2, text: i18n("Custom…") }]);
            }
            value: page.flag(page.get("RequirePassword", true)) ? Number(page.get("LockGrace", 5)) : -1
            onActivated: v => {
                if (v === -2) { custom.target = "LockGrace"; custom.open(); return; }
                page.set("RequirePassword", v !== -1);
                if (v !== -1) page.set("LockGrace", v);
            }
        }
        SwitchCard {
            iconName: "system-suspend"
            title: i18n("Lock after waking from sleep")
            isOn: page.flag(page.get("LockOnResume", true))
            onSwitched: on => page.set("LockOnResume", on)
        }
        SwitchCard {
            iconName: "system-log-out"
            title: i18n("Lock right after signing in")
            subtitle: i18n("Useful with automatic sign-in")
            isOn: page.flag(page.get("LockOnStart", false))
            onSwitched: on => page.set("LockOnStart", on)
        }
        SettingCard {
            iconName: "input-keyboard"
            title: i18n("Keyboard shortcut")
            subtitle: i18n("Locks the screen at once")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                KQuickControls.KeySequenceItem {
                    keySequence: page.lockShortcut && page.lockShortcut.keys.length > 0 ? page.lockShortcut.keys[0] : ""
                    showCancelButton: true
                    modifierlessAllowed: false
                    checkForConflictsAgainst: KQuickControls.ShortcutType.GlobalShortcuts | KQuickControls.ShortcutType.StandardShortcuts
                    // the first keys change here; further ones stay
                    onKeySequenceModified: {
                        const rest = page.lockShortcut ? page.lockShortcut.keys.slice(1) : [];
                        Sys.setShortcut("ksmserver", "Lock Session", [Sys.keyPortable(keySequence)].concat(rest).filter(k => k !== ""));
                        page.keyTick++;
                    }
                }
                QQC2.ToolButton {
                    visible: page.lockShortcut !== null && page.lockShortcut.keys.join() !== page.lockShortcut.defaults.join()
                    icon.name: "edit-undo"
                    onClicked: { Sys.setShortcut("ksmserver", "Lock Session", page.lockShortcut.defaults); page.keyTick++; }
                    QQC2.ToolTip.text: i18n("Back to default")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }

        SectionLabel { text: i18n("Appearance") }
        SettingCard {
            objectName: "lookEntry"
            iconName: "preferences-desktop-theme"
            title: i18n("Appearance")
            subtitle: i18n("Background, clock and media controls")
            onClicked: page.level = "look"
        }
        SwitchCard {
            objectName: "ownLockScreen"
            iconName: "preferences-desktop-user-password"
            title: i18n("ReBreeze lock screen")
            subtitle: page.ownInstalled ? i18n("Lock screen and log-out dialog in the look of the sign-in screen. A change shows after the next sign-in")
                                        : i18n("Not installed: ./lockscreen.sh enable sets it up")
            enabled: page.ownInstalled
            isOn: page.ownOn
            onSwitched: on => Sys.write("rebreezerc", "LockScreen", "Enabled", on)
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "system-suspend"
            title: i18n("Power")
            subtitle: i18n("When the screen turns off and the PC sleeps")
            onClicked: page.moduleClicked("@power")
        }
    }

    // ---- Level: appearance ---------------------------------------------
    ColumnLayout {
        visible: page.level === "look"
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Background") }
        LookLockWallpaper {
            plugin: page.plugin
            reader: (key, fallback) => page.wallGet(key, fallback)
            onPluginChosen: id => { Sys.write(page.file, "Greeter", "WallpaperPlugin", id); page.reload(); }
            onEdited: (key, value) => page.wallSet(key, value)
        }
        SettingCard {
            visible: page.plugin === "org.kde.image"
            iconName: "edit-copy"
            title: i18n("Same picture as the desktop")
            chevron: false
            QQC2.Button {
                text: i18n("Use it")
                onClicked: {
                    const w = Desktop.wallpaper.replace(/^file:\/\//, "").replace(/\/contents\/images.*$/, "");
                    page.wallSet("Image", Nav.fileUrl(w));
                    page.wallSet("PreviewImage", Nav.fileUrl(w));
                }
            }
        }

        SectionLabel { text: i18n("On the lock screen") }
        SwitchCard {
            iconName: "clock"
            title: i18n("Show the clock")
            isOn: page.lnf("alwaysShowClock", true)
            onSwitched: on => page.setLnf("alwaysShowClock", on)
        }
        SwitchCard {
            enabled: page.lnf("alwaysShowClock", true)
            iconName: "view-hidden"
            title: i18n("Hide the clock while the password field is hidden")
            isOn: page.lnf("hideClockWhenIdle", false)
            onSwitched: on => page.setLnf("hideClockWhenIdle", on)
        }
        SwitchCard {
            iconName: "media-playback-start"
            title: i18n("Media controls")
            subtitle: i18n("Shows what is playing, with buttons to pause or skip")
            isOn: page.lnf("showMediaControls", true)
            onSwitched: on => page.setLnf("showMediaControls", on)
        }
    }

    // ---- A duration outside the list ------------------------------------
    FormDialog {
        id: custom
        property string target: "Timeout"   // or "LockGrace" (seconds)
        title: i18n("Custom duration")
        acceptText: i18n("Set")
        onAboutToShow: {
            // the time before locking is kept in whole minutes: no seconds there
            if (target === "Timeout") { amount.value = Number(page.get("Timeout", 5)); unit.currentIndex = 0; }
            else {
                const s = Number(page.get("LockGrace", 5));
                if (s >= 60 && s % 60 === 0) { amount.value = s / 60; unit.currentIndex = 1; }
                else { amount.value = s; unit.currentIndex = 0; }
            }
        }
        onAccepted: {
            const seconds = amount.value * (target === "Timeout" ? [60, 3600] : [1, 60, 3600])[unit.currentIndex];
            if (target === "Timeout") {
                page.set("Autolock", true);
                page.set("Timeout", Math.max(1, Math.round(seconds / 60)));
            } else {
                page.set("RequirePassword", true);
                page.set("LockGrace", seconds);
            }
        }
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.SpinBox { id: amount; from: 1; to: 999; editable: true; Accessible.name: i18n("Duration") }
            QQC2.ComboBox {
                id: unit
                model: custom.target === "Timeout" ? [i18n("minutes"), i18n("hours")] : [i18n("seconds"), i18n("minutes"), i18n("hours")]
                Accessible.name: i18n("Unit")
            }
        }
    }
}
