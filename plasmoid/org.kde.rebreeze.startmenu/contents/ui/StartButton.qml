/*
    The button in the panel, with the same hover plate as the task bar's
    buttons and the other ReBreeze panel buttons (PanelHighlight.qml).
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
    readonly property bool inPanel: Plasmoid.location === PlasmaCore.Types.TopEdge
        || Plasmoid.location === PlasmaCore.Types.BottomEdge
        || Plasmoid.location === PlasmaCore.Types.LeftEdge
        || Plasmoid.location === PlasmaCore.Types.RightEdge
    readonly property real thickness: vertical ? width : height

    Layout.minimumWidth: vertical ? 0 : (inPanel ? thickness : Kirigami.Units.iconSizes.medium)
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: vertical ? Infinity : Layout.minimumWidth
    Layout.minimumHeight: vertical ? thickness : (inPanel ? 0 : Kirigami.Units.iconSizes.medium)
    Layout.preferredHeight: Layout.minimumHeight
    Layout.maximumHeight: vertical ? Layout.minimumHeight : Infinity

    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Start")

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

    Kirigami.Icon {
        id: icon
        anchors.centerIn: parent
        width: Kirigami.Units.iconSizes.roundedIconSize(Math.min(button.width, button.height) * 0.6)
        height: width
        source: Plasmoid.icon
    }
}
