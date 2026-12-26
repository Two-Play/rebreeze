/*
    The start menu button (Kickoff & Co.) only shows a brighter icon on hover.
    To make it behave like the app icons in the taskbar, this element places
    the same rounded hover area behind it. It looks for the launcher in the
    same panel and attaches the area to that launcher's panel button.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: hover

    property Item from: null       // own widget, starting point of the search
    property int animDuration: 200
    // (the ReBreeze start menu draws the same plate itself: PanelHighlight.qml)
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
            // area over the whole widget (like a taskbar cell), the state comes from the button (host)
            plate.createObject(launcher, { launcher: launcher, host: host });
            attached.push(host);
        });
    }

    // The launcher may only be loaded after us (or be recreated)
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
            // as large as a taskbar cell (panel thickness minus Task.pad),
            // even if the launcher widget itself is narrower
            readonly property real cell: hover.from && hover.from.cellSize ? hover.from.cellSize : parent.height
            anchors.centerIn: parent
            width: Math.max(parent.width, cell) - 6
            height: Math.max(parent.height, cell) - 6
            z: -1
            radius: 6
            color: Kirigami.Theme.textColor
            // Kickoff's button is a MouseArea: use its state directly
            // (it handles hover itself), otherwise our own HoverHandler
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
