/*
    One row in a page: icon, title, short description and either a
    chevron (opens something) or its own control (e.g. a switch).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui.Native

QQC2.AbstractButton {
    id: card

    property string iconName
    property string title
    property string subtitle
    property bool chevron: true
    // single-colour icon (true) or the original colours
    property bool maskIcon: true
    // without its own background (header of an ExpanderCard)
    property bool flat: false
    // a row inside an ExpanderCard: flat, a line on top, indented to the
    // title of the expander
    property bool nested: false
    default property alias trailing: trailingHost.data

    Layout.fillWidth: true
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 3.4, row.implicitHeight + topPadding + bottomPadding)
    leftPadding: nested ? Kirigami.Units.gridUnit + Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.gridUnit * 0.8 : Kirigami.Units.gridUnit
    rightPadding: Kirigami.Units.gridUnit
    topPadding: Kirigami.Units.smallSpacing * 2
    bottomPadding: Kirigami.Units.smallSpacing * 2
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: title
    Accessible.description: subtitle

    // a light press feedback
    scale: down && !nested && !flat ? 0.99 : 1
    Behavior on scale { NumberAnimation { duration: Style.animDuration / 2; easing.type: Easing.OutCubic } }

    background: Rectangle {
        readonly property bool plain: card.flat || card.nested
        radius: card.nested ? 0 : Style.radius
        color: card.down ? Style.cardPressed
             : card.hovered && (card.chevron || card.flat) ? Style.cardHover
             : plain ? "transparent" : Style.card
        border.width: card.visualFocus ? 2 : (plain ? 0 : 1)
        border.color: card.visualFocus ? Style.accent : Style.cardBorder
        Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
        Rectangle {
            visible: card.nested
            anchors.top: parent.top
            width: parent.width
            height: 1
            color: Style.cardBorder
        }
    }

    contentItem: RowLayout {
        id: row
        spacing: Kirigami.Units.gridUnit * 0.8

        Kirigami.Icon {
            // single-coloured like the other symbols where it can (the
            // symbol of a coloured tile), the original colours otherwise
            source: card.maskIcon ? Icons.symbolic(card.iconName) : card.iconName
            visible: card.iconName !== "" && !card.nested
            // tinted only when it is a single-colour icon: a colourful one
            // would become a filled square
            isMask: card.maskIcon && Icons.monochrome(source)
            color: Style.text
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        }
        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            QQC2.Label {
                textFormat: Text.PlainText
                text: card.title
                color: Style.text
                elide: Text.ElideRight
                Layout.fillWidth: true
                HoverHandler { id: titleHover }
                QQC2.ToolTip.visible: titleHover.hovered && truncated
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                QQC2.ToolTip.text: card.title
            }
            QQC2.Label {
                textFormat: Text.PlainText
                text: card.subtitle
                visible: text !== ""
                color: Style.subText
                font: Kirigami.Theme.smallFont
                // up to three lines, then cut; the whole text as a tooltip
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                Layout.fillWidth: true
                HoverHandler { id: subtitleHover }
                QQC2.ToolTip.visible: subtitleHover.hovered && truncated
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                QQC2.ToolTip.text: card.subtitle
            }
        }
        Item {
            id: trailingHost
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            Layout.alignment: Qt.AlignVCenter
        }
        Chevron {
            visible: card.chevron
            direction: "right"
            // nudges towards where the card leads
            transform: Translate {
                x: card.hovered ? 2 : 0
                Behavior on x { NumberAnimation { duration: Style.animDuration / 2; easing.type: Easing.OutCubic } }
            }
        }
    }
}
