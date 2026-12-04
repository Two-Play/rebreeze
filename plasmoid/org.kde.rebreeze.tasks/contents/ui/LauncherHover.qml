/*
    Der Startmenü-Knopf (Kickoff & Co.) zeigt beim Überfahren nur ein helleres
    Symbol. Damit er sich wie die App-Symbole der Taskleiste verhält, legt
    dieses Element dieselbe abgerundete Hover-Fläche hinter ihn. Es sucht dazu
    den Starter im selben Panel und hängt die Fläche in dessen Panel-Knopf.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: hover

    property Item from: null       // eigenes Widget, Startpunkt der Suche
    property int animDuration: 200
    readonly property var launcherPlugins: ["org.kde.plasma.kickoff", "org.kde.plasma.kicker",
                                            "org.kde.plasma.kickerdash"]

    property var attached: []

    function findLaunchers() {
        let top = from;
        for (let i = 0; i < 12 && top && top.parent; ++i) top = top.parent;
        const found = [];
        const queue = [top];
        let seen = 0;
        while (queue.length > 0 && seen < 4000) {
            const it = queue.shift();
            ++seen;
            if (it !== from && it.plasmoid && it.compactRepresentationItem !== undefined
                && launcherPlugins.indexOf(String(it.plasmoid.pluginName)) !== -1) {
                found.push(it);
                continue;
            }
            const kids = it.children || [];
            for (let k = 0; k < kids.length; ++k) queue.push(kids[k]);
        }
        return found;
    }

    function attach() {
        if (!from) return;
        findLaunchers().forEach(launcher => {
            const host = launcher.compactRepresentationItem;
            if (!host || attached.indexOf(host) !== -1) return;
            // Fläche über das ganze Widget (wie eine Taskleisten-Zelle), den
            // Zustand liefert der Knopf (host)
            plate.createObject(launcher, { launcher: launcher, host: host });
            attached.push(host);
        });
    }

    // Der Starter wird evtl. erst nach uns geladen (oder neu angelegt)
    Timer {
        id: retry
        interval: 1500
        repeat: true
        running: true
        property int tries: 0
        onTriggered: {
            hover.attach();
            if (++tries >= 8) stop();
        }
    }

    Component {
        id: plate
        Rectangle {
            id: bg
            property Item launcher
            property Item host
            // so groß wie eine Taskleisten-Zelle (Panel-Dicke minus Task.pad),
            // auch wenn das Starter-Widget selbst schmaler ist
            readonly property real cell: hover.from && hover.from.cellSize ? hover.from.cellSize : parent.height
            anchors.centerIn: parent
            width: Math.max(parent.width, cell) - 6
            height: Math.max(parent.height, cell) - 6
            z: -1
            radius: 6
            color: Kirigami.Theme.textColor
            // Kickoffs Knopf ist eine MouseArea: deren Zustand direkt nutzen
            // (sie nimmt den Hover selbst an), sonst den eigenen HoverHandler
            readonly property bool isHovered: host && host.containsMouse !== undefined ? host.containsMouse : hh.hovered
            readonly property bool isPressed: !!host && host.pressed === true
            opacity: {
                if (isPressed) return 0.14;
                if (isHovered) return 0.10;
                if (launcher && launcher.expanded) return 0.07;
                return 0;
            }
            Behavior on opacity { NumberAnimation { duration: hover.animDuration * 0.6; easing.type: Easing.OutCubic } }
            HoverHandler { id: hh }
            Component.onDestruction: {
                const i = hover.attached.indexOf(host);
                if (i !== -1) hover.attached.splice(i, 1);
            }
        }
    }
}
