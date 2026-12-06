/*
    Notification settings of one app or system service (a level of the
    page "Notifications"): pop-ups, do not disturb, history and badges
    (plasmanotifyrc [Applications|Services][id]) and, if the app has an
    event file, every single event with pop-up and sound
    (~/.config/<app>.notifyrc), like the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    // {id, type, desktopEntry, notifyRc, name, icon}
    property var source: null
    spacing: 4
    Layout.fillWidth: true

    readonly property bool isApp: source !== null && source.type === "app"
    readonly property string group: source === null ? "" : (isApp ? "Applications/" + source.desktopEntry : "Services/" + source.notifyRc)
    function get(key, fallback) {
        Sys.revision;
        return group === "" ? fallback : Sys.read("plasmanotifyrc", group, key, fallback);
    }
    function set(key, value) { Sys.write("plasmanotifyrc", group, key, value); }

    property int tick: 0
    readonly property var events: { tick; return source && source.notifyRc !== "" ? DeskTools.notificationEvents(source.notifyRc) : []; }
    readonly property bool eventsChanged: events.some(e => e.actions.join() !== e.defaultActions.join() || e.sound !== e.defaultSound)
    function setEvent(e, actions, sound) {
        DeskTools.setNotificationEvent(source.notifyRc, e.id, actions, sound);
        tick++;
    }
    function toggle(e, action, on) {
        const list = e.actions.filter(a => a !== action);
        if (on) list.push(action);
        setEvent(e, list.sort(), e.sound);
    }
    function play(sound) {
        const file = DeskTools.soundFile(sound);
        if (file !== "") Sys.start("pw-play", [file]);
    }

    SectionLabel { first: true; text: i18n("Notifications") }
    ExpanderCard {
        iconName: "notifications"
        title: i18n("Show pop-ups")
        switchable: true
        isOn: root.get("ShowPopups", true) === true
        expanded: isOn
        onSwitched: on => root.set("ShowPopups", on)
        SwitchCard {
            title: i18n("Also in do not disturb mode")
            enabled: root.get("ShowPopups", true) === true
            isOn: root.get("ShowPopupsInDndMode", false) === true
            onSwitched: on => root.set("ShowPopupsInDndMode", on)
        }
    }
    SwitchCard {
        iconName: "view-history"
        title: i18n("Keep in the history")
        isOn: root.get("ShowInHistory", true) === true
        onSwitched: on => root.set("ShowInHistory", on)
    }
    SwitchCard {
        visible: root.isApp
        iconName: "games-config-board"
        title: i18n("Show badges on the app icon")
        subtitle: i18n("For example the number of unread messages")
        isOn: root.get("ShowBadges", true) === true
        onSwitched: on => root.set("ShowBadges", on)
    }

    SectionLabel { text: i18n("Events") }
    QQC2.Label {
        visible: root.events.length === 0
        text: i18n("This app has no events that can be set one by one.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: root.events
        delegate: ExpanderCard {
            id: ev
            required property var modelData
            readonly property bool popup: modelData.actions.indexOf("Popup") >= 0
            readonly property bool sound: modelData.actions.indexOf("Sound") >= 0
            iconName: popup || sound ? "notifications" : "notifications-disabled"
            title: modelData.name
            subtitle: {
                const parts = [];
                if (popup) parts.push(i18n("Pop-up"));
                if (sound) parts.push(i18n("Sound"));
                return (parts.length > 0 ? parts.join(" · ") : i18n("Nothing")) + (modelData.comment ? " — " + modelData.comment : "");
            }
            SwitchCard {
                title: i18n("Show a message in a pop-up")
                isOn: ev.popup
                onSwitched: on => root.toggle(ev.modelData, "Popup", on)
            }
            SwitchCard {
                title: i18n("Play a sound")
                isOn: ev.sound
                onSwitched: on => root.toggle(ev.modelData, "Sound", on)
            }
            SettingCard {
                title: i18n("Sound")
                subtitle: ev.modelData.sound !== ev.modelData.defaultSound ? i18n("Default: %1", ev.modelData.defaultSound || i18n("none")) : ""
                enabled: ev.sound
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                        text: ev.modelData.sound
                        onEditingFinished: if (text !== ev.modelData.sound) root.setEvent(ev.modelData, ev.modelData.actions, text)
                        Accessible.name: i18n("Sound")
                    }
                    QQC2.ToolButton {
                        icon.name: "media-playback-start"
                        enabled: DeskTools.soundFile(ev.modelData.sound) !== ""
                        onClicked: root.play(ev.modelData.sound)
                        QQC2.ToolTip.text: i18n("Listen")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "document-open-folder"
                        onClicked: { soundPicker.event = ev.modelData; soundPicker.open(); }
                        QQC2.ToolTip.text: i18n("Choose a sound file")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "edit-undo"
                        enabled: ev.modelData.sound !== ev.modelData.defaultSound
                        onClicked: root.setEvent(ev.modelData, ev.modelData.actions, ev.modelData.defaultSound)
                        QQC2.ToolTip.text: i18n("Back to the default sound")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
    }
    SettingCard {
        visible: root.eventsChanged
        iconName: "edit-undo"
        title: i18n("Put all events back to their defaults")
        onClicked: { DeskTools.resetNotificationEvents(root.source.notifyRc); root.tick++; }
    }

    FileDialog {
        id: soundPicker
        property var event: null
        title: i18n("Choose a sound file")
        currentFolder: "file:///usr/share/sounds"
        nameFilters: [i18n("Sounds (*.oga *.ogg *.wav *.mp3 *.flac)")]
        onAccepted: if (event) root.setEvent(event, event.actions, DeskTools.localFile(selectedFile))
    }
}
