/*
    The pictures of the folder as small previews along the bottom, the
    current one framed in the accent colour and kept in view. A click
    shows a picture, the wheel scrolls the strip.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.ImageViewer
import ReBreeze.Ui

ListView {
    id: strip
    objectName: "filmstrip"

    readonly property int thumbHeight: Math.round(Kirigami.Units.gridUnit * 3.2)
    implicitHeight: thumbHeight + Kirigami.Units.smallSpacing * 4
    orientation: ListView.Horizontal
    spacing: Kirigami.Units.smallSpacing
    clip: true
    model: Viewer.images
    currentIndex: Viewer.currentIndex
    highlightFollowsCurrentItem: true
    highlightMoveDuration: Style.animDuration
    preferredHighlightBegin: width / 2 - thumbHeight * 0.75
    preferredHighlightEnd: width / 2 + thumbHeight * 0.75
    highlightRangeMode: ListView.ApplyRange
    boundsBehavior: Flickable.StopAtBounds
    // few pictures: in the middle
    leftMargin: Math.max(Kirigami.Units.largeSpacing, (width - contentWidth) / 2)
    rightMargin: Kirigami.Units.largeSpacing
    QQC2.ScrollBar.horizontal: QQC2.ScrollBar { policy: QQC2.ScrollBar.AsNeeded }
    Accessible.role: Accessible.List
    Accessible.name: i18n("Pictures in this folder")

    // the wheel scrolls sideways
    WheelHandler {
        onWheel: event => {
            const d = event.angleDelta.y || event.angleDelta.x;
            strip.contentX = Math.max(-strip.leftMargin, Math.min(strip.contentWidth - strip.width + strip.rightMargin, strip.contentX - d));
            event.accepted = true;
        }
    }

    delegate: QQC2.AbstractButton {
        id: thumb
        required property url modelData
        required property int index
        readonly property bool current: index === Viewer.currentIndex
        objectName: "thumb-" + index
        y: Kirigami.Units.smallSpacing * 2
        height: strip.thumbHeight
        // the picture's own shape, between square and wide
        width: preview.status === Image.Ready && preview.implicitHeight > 0
               ? Math.max(height * 0.75, Math.min(height * 1.6, height * preview.implicitWidth / preview.implicitHeight)) : height
        hoverEnabled: true
        onClicked: Viewer.currentIndex = index
        Accessible.name: modelData.toString().split("/").pop()
        Behavior on width { NumberAnimation { duration: Style.fast } }

        scale: down ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: Style.fast } }

        contentItem: Item {
            Rectangle {
                anchors.fill: parent
                radius: Style.radius
                color: Style.chip
            }
            Image {
                id: preview
                anchors.fill: parent
                anchors.margins: thumb.current ? 3 : 0
                source: thumb.modelData
                sourceSize.height: strip.thumbHeight * 2
                autoTransform: true
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                clip: true
                smooth: true
                opacity: status === Image.Ready ? (thumb.current || thumb.hovered ? 1 : 0.8) : 0
                Behavior on opacity { NumberAnimation { duration: Style.fast } }
            }
        }
        background: Rectangle {
            radius: Style.radius + 2
            anchors.fill: parent
            anchors.margins: -2
            color: "transparent"
            border.width: thumb.current ? 2 : (thumb.hovered ? 1 : 0)
            border.color: thumb.current ? Style.accent : Style.chipBorder
        }
    }
}
