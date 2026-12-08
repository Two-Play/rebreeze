/*
    A pinned app: icon with the name below, in a rounded cell. Hover and
    press only change the fill (no fades). The keyboard-current tile gets an
    accent ring while the grid has focus.

    Pinned tiles can be dragged to another position: the tile follows the
    pointer as a small ghost and lands on release (GridView "dropIndex").
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: tile

    required property int index
    required property var model
    readonly property string title: model.display || ""
    readonly property var iconSource: model.decoration
    readonly property string favoriteId: model.favoriteId || ""
    readonly property var actionList: model.actionList || []

    readonly property GridView view: GridView.view
    readonly property bool isCurrent: GridView.isCurrentItem
    readonly property bool dragSource: view.dragFrom === index
    readonly property bool dropTarget: view.dragFrom !== -1 && view.dropIndex === index && !dragSource

    signal activated()
    signal contextMenuRequested(real x, real y)

    width: view.cellWidth
    height: view.cellHeight
    Accessible.role: Accessible.Button
    Accessible.name: title

    Rectangle {
        id: cell
        anchors.fill: parent
        anchors.margins: 2
        radius: Kirigami.Units.cornerRadius + 2
        color: area.pressed && !tile.dragSource ? root.pressFill
             : area.containsMouse || tile.dropTarget ? root.hoverFill
             : "transparent"
        border.width: tile.isCurrent && tile.view.activeFocus ? 2 : (tile.dropTarget ? 1 : 0)
        border.color: tile.dropTarget ? Qt.alpha(root.accent, 0.8) : root.accent
        opacity: tile.dragSource ? 0.35 : 1
    }

    ColumnLayout {
        anchors {
            left: parent.left; right: parent.right; top: parent.top
            leftMargin: Kirigami.Units.smallSpacing; rightMargin: Kirigami.Units.smallSpacing
            topMargin: Kirigami.Units.largeSpacing
        }
        spacing: Kirigami.Units.smallSpacing + 2
        opacity: tile.dragSource ? 0.35 : 1

        Kirigami.Icon {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            source: tile.iconSource
            animated: false
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: tile.title
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font: Kirigami.Theme.smallFont
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true

        property point pressPos
        property bool dragging: false

        onPressed: mouse => {
            pressPos = Qt.point(mouse.x, mouse.y);
            dragging = false;
            if (mouse.button === Qt.RightButton)
                tile.contextMenuRequested(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (!pressed || !(pressedButtons & Qt.LeftButton) || !tile.view.reorderable)
                return;
            const p = mapToItem(tile.view.contentItem, mouse.x, mouse.y);
            if (!dragging && Math.hypot(mouse.x - pressPos.x, mouse.y - pressPos.y) >= Qt.styleHints.startDragDistance) {
                dragging = true;
                tile.view.dragFrom = tile.index;
                tile.view.tileDragStarted(tile.iconSource);
            }
            if (dragging) {
                const target = tile.view.indexAt(p.x, p.y);
                if (target !== -1)
                    tile.view.dropIndex = target;
                tile.view.tileDragMoved(mapToItem(null, mouse.x, mouse.y));
            }
        }
        onReleased: mouse => {
            // "dragging" stays set until the next press, so the click that
            // follows the release does not launch the app
            if (dragging)
                tile.view.tileDragFinished();
        }
        onCanceled: {
            if (dragging) {
                tile.view.dropIndex = -1;
                tile.view.tileDragFinished();
                dragging = false;
            }
        }
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton && !dragging)
                tile.activated();
        }
    }
}
