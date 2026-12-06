/*
    The button in the panel: network, volume and battery icons on one hover
    area. Click: quick settings; scrolling: volume; middle click: mute.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

MouseArea {
    id: button

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property real thickness: vertical ? width : height
    readonly property int iconSize: Kirigami.Units.iconSizes.roundedIconSize(Math.min(thickness * 0.42, Kirigami.Units.iconSizes.smallMedium))
    readonly property int pad: Math.round(thickness * 0.3)

    Layout.minimumWidth: vertical ? 0 : icons.implicitWidth + pad * 2
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: vertical ? Infinity : Layout.minimumWidth
    Layout.minimumHeight: vertical ? icons.implicitHeight + pad * 2 : 0
    Layout.preferredHeight: Layout.minimumHeight
    Layout.maximumHeight: vertical ? Layout.minimumHeight : Infinity

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Quick settings")
    Accessible.description: root.toolTipMainText + ", " + root.toolTipSubText

    property bool wasExpanded
    onPressed: mouse => { wasExpanded = root.expanded; }
    onClicked: mouse => {
        if (mouse.button === Qt.MiddleButton) {
            if (root.audio)
                root.audio.toggleMute();
            return;
        }
        root.expanded = !wasExpanded;
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
            root.expanded = !root.expanded;
            event.accepted = true;
        }
    }

    // scroll: volume, in whole steps (touchpads deliver small deltas)
    property int wheelDelta: 0
    onWheel: wheel => {
        wheelDelta += wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : -wheel.angleDelta.x;
        const steps = Math.trunc(wheelDelta / 120);
        if (steps !== 0) {
            wheelDelta -= steps * 120;
            root.volumeStep(steps);
        }
    }

    // hover area, rounded like the taskbar buttons
    Rectangle {
        anchors.fill: parent
        anchors.margins: Math.round(button.thickness * 0.1)
        radius: Kirigami.Units.cornerRadius + 1
        color: Kirigami.Theme.textColor
        opacity: button.pressed ? 0.12 : root.expanded ? 0.10 : button.containsMouse || button.activeFocus ? 0.08 : 0
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
    }

    GridLayout {
        id: icons
        anchors.centerIn: parent
        flow: button.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        rowSpacing: Math.round(button.iconSize * 0.75)
        columnSpacing: Math.round(button.iconSize * 0.75)

        Kirigami.Icon {
            visible: root.net !== null
            Layout.preferredWidth: button.iconSize
            Layout.preferredHeight: button.iconSize
            source: root.net ? root.net.icon : ""
            active: button.containsMouse
        }
        Kirigami.Icon {
            visible: root.audio !== null
            Layout.preferredWidth: button.iconSize
            Layout.preferredHeight: button.iconSize
            source: root.audio ? root.audio.icon : ""
            active: button.containsMouse
        }
        Kirigami.Icon {
            visible: root.power !== null && root.power.hasBattery
            Layout.preferredWidth: button.iconSize
            Layout.preferredHeight: button.iconSize
            source: root.power ? root.power.batteryIcon : ""
            active: button.containsMouse
        }
    }
}
