/*
    One entry of the navigation on the left: single-colour icon and name,
    the accent pill when selected. Put it in a ColumnLayout.

    NavItem { text: i18n("Processes"); iconName: "view-process-all"; selected: … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.AbstractButton {
    id: nav

    property string iconName
    property bool selected: false
    // single-colour icon (true) or the original colours
    property bool maskIcon: true
    default property alias trailing: trailingHost.data

    Layout.fillWidth: true
    Layout.leftMargin: Kirigami.Units.smallSpacing * 2
    Layout.rightMargin: Kirigami.Units.smallSpacing * 2
    implicitHeight: Style.navHeight
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: text

    background: NavHighlight {
        selected: nav.selected
        hovered: nav.hovered
        focused: nav.visualFocus
    }
    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: nav.iconName
            isMask: nav.maskIcon
            color: nav.selected ? Style.accent : Style.text
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }
        QQC2.Label {
            text: nav.text
            elide: Text.ElideRight
            color: Style.text
            Layout.fillWidth: true
        }
        Item {
            id: trailingHost
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            visible: children.length > 0
            Layout.rightMargin: Kirigami.Units.smallSpacing
        }
    }
}
