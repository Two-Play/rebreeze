/*
    One event as a small bar: its calendar's colour, the time (for timed
    events) and the title. Used in the month view, the all-day row of the
    week view and wherever an event is one line. It takes the keyboard
    (Tab), and says what it is to a screen reader.

    Titles come from files and other programs: always plain text.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

Item {
    id: chip

    // an occurrence as Store.days gives it
    required property var occ
    property bool selected: false
    // timed events show a dot and their start; all-day ones are filled
    readonly property bool filled: occ.allDay
    // dragged to another day (month view): where to, as an item of the view
    property bool dragEnabled: !occ.readOnly
    signal activated()      // click, Space: details
    signal edit()           // double click, Enter
    signal remove()         // Delete
    signal menu(real x, real y)
    signal dragStarted()
    signal dragMoved(real sceneX, real sceneY)
    signal dragEnded(bool cancelled)

    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.15)
    activeFocusOnTab: true
    objectName: "event-" + occ.uid
    Accessible.role: Accessible.Button
    Accessible.name: occ.holiday ? i18nc("%1: the name of a holiday", "Holiday: %1", occ.title)
                                 : i18nc("%1: title of an event, %2: its time", "%1, %2", occ.title, occ.timeText)
    Accessible.description: occ.location
    Accessible.onPressAction: activated()

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { chip.edit(); event.accepted = true; }
        else if (event.key === Qt.Key_Space) { chip.activated(); event.accepted = true; }
        else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) { chip.remove(); event.accepted = true; }
        else if (event.key === Qt.Key_Menu) { chip.menu(width / 2, height); event.accepted = true; }
        else if (event.key === Qt.Key_Escape) { chip.focus = false; event.accepted = true; }
    }

    Rectangle {
        id: plate
        anchors.fill: parent
        anchors.rightMargin: 1
        radius: Style.radiusSmall
        // rounded only where the event really starts and ends
        topLeftRadius: chip.occ.continuesBefore ? 0 : radius
        bottomLeftRadius: topLeftRadius
        topRightRadius: chip.occ.continuesAfter ? 0 : radius
        bottomRightRadius: topRightRadius
        color: chip.filled ? Style.alpha(Qt.color(chip.occ.color), chip.selected ? 0.55 : mouse.containsMouse ? 0.42 : 0.3)
                           : chip.selected ? Style.selected : mouse.containsMouse ? Style.navHover : "transparent"
        border.width: chip.activeFocus ? 2 : 0
        border.color: Style.accent
    }
    Rectangle {
        id: mark
        visible: !chip.filled
        anchors.verticalCenter: parent.verticalCenter
        x: Kirigami.Units.smallSpacing
        width: Kirigami.Units.smallSpacing * 2
        height: width
        radius: width / 2
        color: chip.occ.color
    }
    Rectangle {
        visible: chip.filled && !chip.occ.continuesBefore
        width: 3
        height: parent.height
        radius: 1.5
        color: chip.occ.color
    }
    QQC2.Label {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: chip.filled ? Kirigami.Units.smallSpacing * 2 : mark.x + mark.width + Kirigami.Units.smallSpacing
        anchors.rightMargin: Kirigami.Units.smallSpacing
        textFormat: Text.PlainText
        text: chip.filled || chip.occ.continuesBefore ? chip.occ.title : Dates.timeText(chip.occ.startMinute) + " " + chip.occ.title
        elide: Text.ElideRight
        font: Kirigami.Theme.smallFont
        color: Style.text
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point pressAt
        property bool dragging: false
        // the view decides what a drag means; nothing else may take it
        preventStealing: true
        onPressed: e => {
            chip.forceActiveFocus();
            pressAt = Qt.point(e.x, e.y);
            if (e.button === Qt.RightButton) chip.menu(e.x, e.y);
        }
        onPositionChanged: e => {
            if (!(pressedButtons & Qt.LeftButton) || !chip.dragEnabled) return;
            if (!dragging && Math.abs(e.x - pressAt.x) + Math.abs(e.y - pressAt.y) > Kirigami.Units.gridUnit * 0.6) {
                dragging = true;
                chip.dragStarted();
            }
            if (dragging) {
                const p = mapToItem(null, e.x, e.y);
                chip.dragMoved(p.x, p.y);
            }
        }
        onReleased: e => {
            if (dragging) {
                dragging = false;
                chip.dragEnded(false);
            } else if (e.button === Qt.LeftButton) {
                chip.activated();
            }
        }
        onCanceled: {
            if (dragging) chip.dragEnded(true);
            dragging = false;
        }
        onDoubleClicked: e => { if (e.button === Qt.LeftButton) chip.edit(); }
    }
    QQC2.ToolTip.text: occ.title + "\n" + occ.timeText + (occ.location !== "" ? "\n" + occ.location : "")
    QQC2.ToolTip.visible: mouse.containsMouse && !mouse.pressed && label.truncated
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
}
