/*
    ReBreeze Clipboard (bridge)

    Shows nothing. It lives in plasmashell, where Klipper keeps the
    clipboard history, and hands that history to the ReBreeze clipboard
    popup (rebreeze-clipboard, apps/clipboard) over the session bus:

      - only while the popup is open (between its signals "opened" and
        "closed"): the entries as JSON, again whenever they change;
      - and it carries out what the popup asks for on Klipper's own model:
        put an entry on the clipboard, delete one, pin (star) one, clear all
        but the pinned ones.

    So there is one history and one program that records the clipboard:
    Klipper. What Klipper does not store (entries marked as passwords,
    pictures when they are turned off in its settings) never gets here.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQml.Models

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.clipboard as Klipper
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root

    readonly property string service: "org.kde.rebreeze.clipboard"
    // the popup is open and wants the entries
    property bool open: false
    // longer texts are cut for the list; "paste as plain text" asks for the whole one
    readonly property int textLimit: 4000

    Plasmoid.status: PlasmaCore.Types.HiddenStatus
    preferredRepresentation: compactRepresentation
    // seen only when someone puts the widget into a panel by hand
    compactRepresentation: Kirigami.Icon { source: "klipper" }
    fullRepresentation: Item {}

    function call(member, args, signature) {
        const message = { service: root.service, path: "/Popup", iface: root.service, member: member };
        if (args) { message.arguments = args; message.signature = signature; }
        DBus.SessionBus.asyncCall(message);
    }
    function entry(uuid) {
        for (let i = 0; i < entries.count; ++i) {
            const o = entries.objectAt(i);
            if (o && o.uuid === uuid) return o;
        }
        return null;
    }
    function send() {
        if (!root.open) return;
        const list = [];
        for (let i = 0; i < entries.count; ++i) {
            const o = entries.objectAt(i);
            if (!o) continue;
            list[o.index] = { uuid: o.uuid, type: o.type, starred: o.starred, text: o.text.slice(0, root.textLimit), image: o.image };
        }
        root.call("setEntries", [JSON.stringify(list.filter(e => e))], "(s)");
    }

    // Klipper's own model: the one the clipboard widget of Plasma shows
    Klipper.HistoryModel { id: history }

    Instantiator {
        id: entries
        active: root.open
        model: history
        delegate: QtObject {
            required property var model
            required property int index
            readonly property string uuid: String(model.uuid)
            readonly property int type: Number(model.type)
            readonly property bool starred: model.starred === true
            readonly property string text: model.display === undefined || model.display === null ? "" : String(model.display)
            // a file of the picture, when Klipper names one
            readonly property string image: typeof model.decoration === "string" || model.decoration instanceof URL ? String(model.decoration) : ""
            onIndexChanged: push.restart()
            onStarredChanged: push.restart()
            onTextChanged: push.restart()
        }
        onObjectAdded: push.restart()
        onObjectRemoved: push.restart()
    }
    // one message for a burst of changes
    Timer {
        id: push
        interval: 30
        onTriggered: root.send()
    }

    DBus.DBusServiceWatcher {
        id: watcher
        busType: DBus.BusType.Session
        watchedService: root.service
        onRegisteredChanged: {
            if (registered) root.call("bridgeReady");
            else root.open = false;
        }
    }
    Component.onCompleted: if (watcher.registered) root.call("bridgeReady")

    DBus.SignalWatcher {
        enabled: true
        busType: DBus.BusType.Session
        service: root.service
        path: "/Popup"
        iface: root.service

        function dbusopened() {
            root.open = true;
            push.restart();
        }
        function dbusclosed() {
            root.open = false;
        }
        function dbuscommand(name, argument) {
            if (!root.open) return;
            const uuid = String(argument);
            const what = String(name);
            switch (what) {
            case "select":
                history.moveToTop(uuid);
                break;
            case "text": {
                const o = root.entry(uuid);
                if (o) root.call("setText", [uuid, o.text], "(ss)");
                break;
            }
            case "star":
            case "unstar": {
                const o = root.entry(uuid);
                if (o) o.model.starred = what === "star";
                break;
            }
            case "remove": {
                // Klipper asks before it removes a starred entry; the popup's delete button is the answer
                const o = root.entry(uuid);
                if (o && o.starred) o.model.starred = false;
                history.remove(uuid);
                break;
            }
            case "clear": {
                // everything but the pinned entries, one by one: Klipper's own
                // "clear history" would ask again with a dialog of its own
                const gone = [];
                for (let i = 0; i < entries.count; ++i) {
                    const o = entries.objectAt(i);
                    if (o && !o.starred) gone.push(o.uuid);
                }
                gone.forEach(u => history.remove(u));
                break;
            }
            }
        }
    }
}
