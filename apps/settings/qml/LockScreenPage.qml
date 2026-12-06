/*
    Own page "Lock screen": its picture, when the screen locks and how
    soon a password is needed. Values live in kscreenlockerrc like in the
    KDE module; the screen locker re-reads them.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Lock screen")

    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kscreenlockerrc", "Daemon", key, fallback);
    }
    function set(key, value) {
        Sys.write("kscreenlockerrc", "Daemon", key, value);
        Sys.call("session", "org.freedesktop.ScreenSaver", "/ScreenSaver", "org.kde.screensaver", "configure");
    }
    readonly property string picture: {
        Sys.revision;
        const img = Sys.read("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image", "");
        return img === "" ? Desktop.wallpaper : (img.startsWith("/") ? "file://" + img : img);
    }

    // ---- Preview -------------------------------------------------------
    Item {
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        implicitHeight: Kirigami.Units.gridUnit * 11
        Image {
            id: wall
            width: Kirigami.Units.gridUnit * 18
            height: parent.height
            source: page.picture
            sourceSize.width: 720
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        Rectangle { id: mask; anchors.fill: wall; radius: Style.radius * 1.5; layer.enabled: true; visible: false }
        // while the (often large) picture loads
        Rectangle { anchors.fill: wall; radius: mask.radius; color: Style.cardHover; visible: wall.status !== Image.Ready }
        MultiEffect {
            anchors.fill: wall
            source: wall
            maskEnabled: true
            maskSource: mask
        }
        // clock like on the lock screen
        ColumnLayout {
            anchors.centerIn: wall
            spacing: 0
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
        QQC2.Button {
            anchors.left: wall.right
            anchors.leftMargin: Kirigami.Units.gridUnit
            anchors.verticalCenter: parent.verticalCenter
            text: i18n("Change picture")
            icon.name: "edit-image"
            onClicked: page.moduleClicked("kcm_screenlocker")
        }
    }

    // ---- Locking -------------------------------------------------------
    SwitchCard {
        iconName: "system-lock-screen"
        title: i18n("Lock automatically")
        subtitle: i18n("When the PC has not been used for a while")
        isOn: page.get("Autolock", true)
        onSwitched: on => page.set("Autolock", on)
    }
    ComboCard {
        visible: page.get("Autolock", true)
        iconName: "chronometer"
        title: i18n("Lock after")
        model: {
            const list = [1, 2, 3, 5, 10, 15, 30, 60];
            const cur = page.get("Timeout", 5);
            if (list.indexOf(cur) < 0) list.push(cur);
            return list.sort((a, b) => a - b).map(m => ({ value: m, text: i18np("%1 minute", "%1 minutes", m) }));
        }
        value: page.get("Timeout", 5)
        onActivated: v => page.set("Timeout", v)
    }
    SwitchCard {
        iconName: "system-suspend"
        title: i18n("Lock after waking from sleep")
        isOn: page.get("LockOnResume", true)
        onSwitched: on => page.set("LockOnResume", on)
    }
    ComboCard {
        iconName: "object-locked"
        title: i18n("Ask for the password")
        subtitle: i18n("Moving the mouse right after locking unlocks without a password")
        model: [0, 5, 10, 30, 60, 120, 300].map(s => ({
            value: s,
            text: s === 0 ? i18n("Immediately") : s < 60 ? i18np("After %1 second", "After %1 seconds", s) : i18np("After %1 minute", "After %1 minutes", s / 60)
        }))
        value: page.get("LockGrace", 5)
        onActivated: v => page.set("LockGrace", v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "system-suspend"
        title: i18n("Power")
        subtitle: i18n("When the screen turns off and the PC sleeps")
        onClicked: page.moduleClicked("@power")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Picture, media controls and the complete KDE module")
        onClicked: page.moduleClicked("kcm_screenlocker")
    }
}
