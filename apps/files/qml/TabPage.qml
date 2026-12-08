/*
    What one tab shows: an explorer, or two side by side (split view) to
    move files from one folder to another. The places stay on the left and
    the details pane on the right; both work on the side that has the focus,
    as do the keyboard shortcuts.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

Item {
    id: page

    property string initialUrl: "rebreeze:home"
    property bool current: false
    signal openInNewTab(url url, bool background)

    property bool split: false
    // 0 = left, 1 = right
    property int focusedSide: 0
    readonly property Item pane: split && focusedSide === 1 && second.item ? second.item : first
    readonly property Item leftPane: first
    readonly property Item rightPane: second.item
    readonly property string url: pane.url
    readonly property string title: pane.title
    readonly property string iconName: pane.iconName

    property string splitUrl: ""
    // how the room for the files is shared between the two sides
    property real ratio: 0.5
    readonly property real placesWidth: Files.sidebarWidth > 0 ? Files.sidebarWidth : Style.sidebarWidth
    readonly property real detailsWidth: Files.showDetailsPane ? Kirigami.Units.gridUnit * 16 : 0
    readonly property real filesRoom: width - placesWidth - detailsWidth - 1

    function toggleSplit() {
        if (split) {
            // the folder of the side in use stays
            const keep = pane.url;
            focusedSide = 0;
            split = false;
            if (keep !== first.url) first.navigate(keep);
            if (first.view) first.view.forceActiveFocus();
        } else {
            splitUrl = first.url;
            split = true;
            focusedSide = 1;
        }
    }
    // as a session left it
    function restoreSplit(url, share, side) {
        splitUrl = url || initialUrl;
        ratio = share;
        split = true;
        focusedSide = side;
    }
    function switchSide() {
        if (split) focusedSide = 1 - focusedSide;
    }

    // typing or tabbing into a side makes it the one in use
    Connections {
        target: page.Window.window
        enabled: page.split && page.current
        function onActiveFocusItemChanged() {
            for (let i = page.Window.window.activeFocusItem; i; i = i.parent) {
                if (i === first) page.focusedSide = 0;
                else if (second.item && i === second.item) page.focusedSide = 1;
            }
        }
    }

    BrowserTab {
        id: first
        width: page.split ? Math.round(page.placesWidth + page.filesRoom * page.ratio) : page.width
        height: page.height
        initialUrl: page.initialUrl
        active: page.current && page.pane === first
        splitPane: page.split
        otherPane: page.split ? second.item : null
        sideTarget: page.pane
        detailsShown: !page.split
        onOpenInNewTab: (url, background) => page.openInNewTab(url, background)
        onSplitToggleRequested: page.toggleSplit()
        onFocusRequested: page.focusedSide = 0
    }

    Loader {
        id: second
        active: page.split
        x: first.width + 1
        width: page.width - x
        height: page.height
        sourceComponent: BrowserTab {
            initialUrl: page.splitUrl
            active: page.current && page.focusedSide === 1
            splitPane: true
            otherPane: first
            sidebarShown: false
            detailsTarget: page.pane
            onOpenInNewTab: (url, background) => page.openInNewTab(url, background)
            onSplitToggleRequested: page.toggleSplit()
            onFocusRequested: page.focusedSide = 1
        }
    }

    // the line between the sides; drag it to share the room differently
    Rectangle {
        visible: page.split
        x: first.width
        width: 1
        height: page.height
        color: Style.separator
        z: 2

        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: -3
            anchors.rightMargin: -3
            cursorShape: Qt.SplitHCursor
            onPositionChanged: mouse => {
                if (!pressed || page.filesRoom <= 0) return;
                const at = mapToItem(page, mouse.x, 0).x - page.placesWidth;
                page.ratio = Math.max(0.25, Math.min(0.75, at / page.filesRoom));
            }
            onDoubleClicked: page.ratio = 0.5
        }
    }
}
