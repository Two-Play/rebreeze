/*
    The button in the panel: the time, and below it the date. It answers the
    pointer like the other ReBreeze panel buttons (PanelHighlight.qml). The
    digits have one width each, so the button does not twitch as time passes.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: button

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property real thickness: vertical ? width : height
    readonly property bool showDate: Plasmoid.configuration.showDate
    readonly property int pad: Math.round(Kirigami.Units.largeSpacing * 1.25)
    // two lines fit a panel of usual height; a thin one gets smaller text
    readonly property int textSize: Math.max(8, Math.min(Kirigami.Theme.defaultFont.pixelSize,
                                                         Math.floor((thickness - 6) / (showDate ? 2.5 : 1.6))))
    readonly property alias timeItem: timeLabel
    readonly property alias dateItem: dateLabel

    Layout.minimumWidth: vertical ? 0 : Math.ceil(Math.max(timeLabel.implicitWidth, showDate ? dateLabel.implicitWidth : 0)) + pad * 2
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: vertical ? Infinity : Layout.minimumWidth
    Layout.minimumHeight: vertical ? lines.implicitHeight + pad : 0
    Layout.preferredHeight: Layout.minimumHeight
    Layout.maximumHeight: vertical ? Layout.minimumHeight : Infinity

    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Date and time")
    Accessible.description: root.timeText + ", " + root.clock.now.toLocaleDateString(Qt.locale(), Locale.LongFormat)

    property bool wasExpanded
    onPressed: wasExpanded = root.expanded
    onClicked: root.expanded = !wasExpanded
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
            root.expanded = !root.expanded;
            event.accepted = true;
        }
    }

    PanelHighlight {
        hovered: button.containsMouse
        pressed: button.pressed
        open: root.expanded
        focused: button.activeFocus
    }

    Column {
        id: lines
        anchors.centerIn: parent
        width: button.vertical ? button.width - 4 : undefined
        spacing: 0

        PlasmaComponents3.Label {
            id: timeLabel
            anchors.right: button.vertical ? undefined : parent.right
            width: button.vertical ? parent.width : undefined
            horizontalAlignment: button.vertical ? Text.AlignHCenter : Text.AlignRight
            text: root.timeText
            textFormat: Text.PlainText
            font.pixelSize: button.textSize
            font.features: { "tnum": 1 }
            fontSizeMode: button.vertical ? Text.HorizontalFit : Text.FixedSize
            minimumPixelSize: 7
        }
        PlasmaComponents3.Label {
            id: dateLabel
            visible: button.showDate
            anchors.right: button.vertical ? undefined : parent.right
            width: button.vertical ? parent.width : undefined
            horizontalAlignment: button.vertical ? Text.AlignHCenter : Text.AlignRight
            text: root.dateText
            textFormat: Text.PlainText
            font.pixelSize: button.textSize
            font.features: { "tnum": 1 }
            fontSizeMode: button.vertical ? Text.HorizontalFit : Text.FixedSize
            minimumPixelSize: 7
        }
    }
}
