/*
    Slider row: icon button (e.g. mute), slider, value, optional chevron.
    The slider is drawn as a thin track filled with the
    accent, a round thumb with an accent dot that grows on hover and
    shrinks while dragging.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

RowLayout {
    id: row

    property string iconName
    property string iconToolTip
    property real value
    property real to: 100
    property bool hasDetails
    property string detailsToolTip
    property string accessibleName
    // false: the icon only says what the slider is for (no hover, no click)
    property bool iconClickable: true
    signal moved(real value)
    signal iconClicked()
    signal detailsRequested()

    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents3.ToolButton {
        id: iconButton
        visible: row.iconClickable
        icon.name: row.iconName
        display: PlasmaComponents3.AbstractButton.IconOnly
        text: row.iconToolTip
        PlasmaComponents3.ToolTip.text: row.iconToolTip
        PlasmaComponents3.ToolTip.visible: hovered && row.iconToolTip !== ""
        onClicked: row.iconClicked()
    }
    // the same place and size as the button, so all sliders line up
    Item {
        visible: !row.iconClickable
        implicitWidth: iconButton.implicitWidth
        implicitHeight: iconButton.implicitHeight
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: width
            source: row.iconName
        }
        HoverHandler { id: iconHover }
        PlasmaComponents3.ToolTip.text: row.iconToolTip
        PlasmaComponents3.ToolTip.visible: iconHover.hovered && row.iconToolTip !== ""
    }

    T.Slider {
        id: slider
        Layout.fillWidth: true
        implicitHeight: Kirigami.Units.gridUnit * 1.6
        from: 0
        to: row.to
        stepSize: 1
        focusPolicy: Qt.StrongFocus
        Accessible.name: row.accessibleName
        // follow the system without fighting the user's drag
        Binding on value { value: row.value; when: !slider.pressed }
        onMoved: row.moved(value)

        // whole even pixels, like the 4 pixel track: both centre exactly
        readonly property int thumb: 2 * Math.round(Kirigami.Units.gridUnit * 0.55)

        background: Item {
            x: slider.leftPadding
            y: slider.topPadding + Math.round((slider.availableHeight - height) / 2)
            width: slider.availableWidth
            height: 4
            Rectangle {
                anchors.fill: parent
                radius: 2
                color: Qt.alpha(Kirigami.Theme.textColor, 0.22)
            }
            Rectangle {
                width: slider.handle.x - slider.leftPadding + slider.thumb / 2
                height: parent.height
                radius: 2
                color: root.accent
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + Math.round((slider.availableHeight - height) / 2)
            width: slider.thumb
            height: width
            radius: width / 2
            // the thumb ring: popup colour with a hairline
            color: Qt.lighter(Kirigami.Theme.backgroundColor, 1.35)
            border.width: 1
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: root.accent
                antialiasing: true
                // not resized: that moved it by half pixels
                scale: slider.pressed ? 0.42 : slider.hovered || slider.visualFocus ? 0.66 : 0.52
                Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
            }
        }

        leftPadding: thumb / 2 - 2
        rightPadding: thumb / 2 - 2

        // scrolling changes in steps of 5 % (like the panel button)
        // (touchpads deliver small deltas: summed up to whole steps of 120)
        WheelHandler {
            property int delta: 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.angleDelta.y === 0) return;
                delta += event.angleDelta.y;
                const steps = Math.trunc(delta / 120);
                if (steps === 0) return;
                delta -= steps * 120;
                row.moved(Math.max(0, Math.min(row.to, slider.value + row.to / 20 * steps)));
            }
        }
    }

    PlasmaComponents3.Label {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 1.6
        horizontalAlignment: Text.AlignRight
        text: Math.round(slider.value / row.to * 100)
        font.features: { "tnum": 1 }
        opacity: 0.8
    }

    PlasmaComponents3.ToolButton {
        // keeps its place without details, so all sliders line up
        opacity: row.hasDetails ? 1 : 0
        enabled: row.hasDetails
        icon.name: "go-next-symbolic"
        display: PlasmaComponents3.AbstractButton.IconOnly
        text: row.detailsToolTip
        PlasmaComponents3.ToolTip.text: row.detailsToolTip
        PlasmaComponents3.ToolTip.visible: hovered
        onClicked: row.detailsRequested()
    }
}
