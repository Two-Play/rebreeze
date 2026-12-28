/*
    The popup: one see-through layer over the whole screen (a click beside
    the card closes it, and the layer learns where the pointer is), with
    the card at the pointer. A program cannot ask Wayland where the text
    cursor of another window is, so the pointer it is, as with Plasma's
    own clipboard popup.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import ReBreeze.Clipboard
import ReBreeze.Ui

Window {
    id: win
    objectName: "clipboardPopup"
    title: "ReBreeze clipboard"

    readonly property int cardWidth: Kirigami.Units.gridUnit * 21
    readonly property int cardHeight: Kirigami.Units.gridUnit * 25
    readonly property int edge: Kirigami.Units.gridUnit
    // the card has its place (it is invisible until then)
    property bool placed: false
    property point spot: Qt.point(0, 0)
    readonly property alias card: card
    readonly property alias historyPage: historyPage
    readonly property alias emojiPage: emojiPage
    readonly property Item page: Popup.mode === "emoji" ? emojiPage : historyPage

    LayerShell.Window.scope: "rebreeze-clipboard"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.wantsToBeOnActiveScreen: true

    color: "transparent"
    flags: Qt.FramelessWindowHint
    visible: Popup.open

    function put(x, y) {
        // below and right of the pointer; above or left of it where the screen ends
        let cx = x + 4, cy = y + 4;
        if (cx + cardWidth > width - edge) cx = Math.max(edge, x - 4 - cardWidth);
        if (cy + cardHeight > height - edge) cy = y - 4 - cardHeight >= edge ? y - 4 - cardHeight : Math.max(edge, height - edge - cardHeight);
        spot = Qt.point(Math.max(edge, Math.round(cx)), Math.round(cy));
        placed = true;
        page.reset();
    }
    // shown, but not on the screen yet: the pointer is known only after that
    property bool waiting: false
    onVisibleChanged: {
        fallback.stop();
        placed = false;
        waiting = visible;
    }
    onFrameSwapped: {
        if (!waiting) return;
        waiting = false;
        if (hover.hovered) put(hover.point.position.x, hover.point.position.y);
        else fallback.restart();
    }
    Connections {
        target: Popup
        // the other popup's shortcut while one is open
        function onModeChanged() { if (win.placed) win.page.reset(); }
    }
    HoverHandler {
        id: hover
        onHoveredChanged: if (hovered && win.visible && !win.placed) win.put(point.position.x, point.position.y)
        onPointChanged: if (hovered && win.visible && !win.placed) win.put(point.position.x, point.position.y)
    }
    // no pointer over this screen (touch, keyboard only): the middle, low
    Timer {
        id: fallback
        interval: 180
        onTriggered: if (!win.placed) win.put((win.width - win.cardWidth) / 2, win.height * 0.55 - win.cardHeight / 2)
    }
    readonly property rect blurRect: placed && visible ? Qt.rect(card.x, card.y, card.width, card.height) : Qt.rect(0, 0, 0, 0)
    onBlurRectChanged: Popup.place(win, blurRect.x, blurRect.y, blurRect.width, blurRect.height, Style.radiusLarge)

    // a click beside the card
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: Popup.close()
    }

    Item {
        id: card
        objectName: "card"
        x: win.spot.x
        y: win.spot.y
        width: win.cardWidth
        height: Math.min(win.cardHeight, win.height - win.edge * 2)
        visible: win.placed

        RectangularShadow {
            anchors.fill: parent
            radius: Style.radiusLarge
            offset.y: 6
            blur: 28
            color: Qt.rgba(0, 0, 0, Style.dark ? 0.45 : 0.2)
        }
        Rectangle {
            anchors.fill: parent
            radius: Style.radiusLarge
            color: Style.windowBackground
            border.color: Style.cardBorder
        }
        // clicks on the card stay in it
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        HistoryPage {
            id: historyPage
            objectName: "historyPage"
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            visible: Popup.mode === "history"
            focus: visible
        }
        EmojiPage {
            id: emojiPage
            objectName: "emojiPage"
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            visible: Popup.mode === "emoji"
            focus: visible
        }

        // "Copied …" before the popup closes (when it may not paste)
        Rectangle {
            objectName: "notice"
            visible: Popup.notice !== ""
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Kirigami.Units.largeSpacing
            height: noticeLabel.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Style.radius
            color: Style.raisedSolid
            border.color: Style.selectedBorder
            QQC2.Label {
                id: noticeLabel
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                text: Popup.notice
                color: Style.text
                wrapMode: Text.Wrap
                verticalAlignment: Text.AlignVCenter
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }
        }
    }
}
