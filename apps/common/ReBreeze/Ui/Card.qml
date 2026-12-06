/*
    A plain card: the card surface with border and radius, without click
    behaviour. Children are laid out in a column inside.

    Card { SectionLabel { … }; QQC2.Label { … } }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: card

    default property alias content: inner.data
    // room between the edge and the content
    property real padding: Kirigami.Units.gridUnit
    property real verticalPadding: padding
    property alias spacing: inner.spacing

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + verticalPadding * 2
    radius: Style.radius
    color: Style.card
    border.color: Style.cardBorder

    ColumnLayout {
        id: inner
        anchors.fill: parent
        anchors.leftMargin: card.padding
        anchors.rightMargin: card.padding
        anchors.topMargin: card.verticalPadding
        anchors.bottomMargin: card.verticalPadding
        spacing: Kirigami.Units.largeSpacing
    }
}
