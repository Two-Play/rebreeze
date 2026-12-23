/*
    One tab of the strip: icon, title, close button. The active tab grows
    out of the page below it (one shape with round top corners and soft
    curves at its foot, like the Files app and the terminal) and has the
    page's colour, so tab and text are one surface. A changed document shows
    a dot where the close button is; the button comes back under the pointer.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: tab

    property string title
    property string iconName: "text-plain"
    // the document has changes that are not saved
    property bool modified: false
    // the full path, for the tooltip
    property string toolTip
    property bool current: false
    // the colour of the page below (the terminal's background)
    property color surface: Style.raised
    signal closeRequested()
    signal menuRequested(real x, real y)

    hoverEnabled: true
    Accessible.role: Accessible.PageTab
    Accessible.name: title
    QQC2.ToolTip.text: toolTip !== "" ? toolTip : title
    QQC2.ToolTip.visible: hovered && (label.truncated || toolTip !== "")
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: tab.closeRequested()
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: eventPoint => tab.menuRequested(eventPoint.position.x, eventPoint.position.y)
    }

    background: Item {
        // inactive tabs: a faint chip, stronger on hover
        Rectangle {
            anchors.fill: parent
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            anchors.leftMargin: 2
            anchors.rightMargin: 2
            radius: Style.radius * 1.4
            color: Style.navHover
            opacity: tab.current ? 0 : tab.hovered ? 1 : 0.0
            Behavior on opacity { NumberAnimation { duration: Style.fast } }
        }
        Shape {
            id: shape
            visible: tab.current
            readonly property real r: Style.radius * 1.4
            readonly property real w: tab.width
            readonly property real h: tab.height
            x: -r
            width: w + 2 * r
            height: h
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: tab.surface
                startX: 0; startY: shape.h
                PathArc { x: shape.r; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                PathLine { x: shape.r; y: shape.r }
                PathArc { x: 2 * shape.r; y: 0; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: shape.w; y: 0 }
                PathArc { x: shape.w + shape.r; y: shape.r; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: shape.w + shape.r; y: shape.h - shape.r }
                PathArc { x: shape.w + 2 * shape.r; y: shape.h; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                PathLine { x: 0; y: shape.h }
            }
        }
    }

    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing * 2
        Kirigami.Icon {
            source: tab.iconName
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            Layout.bottomMargin: tab.current ? 0 : Kirigami.Units.smallSpacing
        }
        QQC2.Label {
            id: label
            text: tab.title
            textFormat: Text.PlainText
            font.italic: tab.modified
            elide: Text.ElideRight
            color: tab.current ? Style.text : Style.subText
            Layout.fillWidth: true
            Layout.bottomMargin: tab.current ? 0 : Kirigami.Units.smallSpacing
        }
        Item {
            implicitWidth: Kirigami.Units.gridUnit * 1.4
            implicitHeight: implicitWidth
            Layout.rightMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: tab.current ? 0 : Kirigami.Units.smallSpacing

            // unsaved changes: a dot, until the pointer comes
            Rectangle {
                objectName: "modifiedDot"
                anchors.centerIn: parent
                width: Kirigami.Units.gridUnit * 0.45
                height: width
                radius: width / 2
                color: tab.current ? Style.accent : Style.subText
                visible: tab.modified && !closeButton.hovered && !tab.hovered
            }
            QQC2.ToolButton {
                id: closeButton
                anchors.fill: parent
                icon.name: "window-close-symbolic"
                icon.width: Kirigami.Units.iconSizes.small
                icon.height: Kirigami.Units.iconSizes.small
                flat: true
                opacity: (tab.current && !tab.modified) || tab.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Style.fast } }
                onClicked: tab.closeRequested()
                Accessible.name: i18n("Close tab")
                QQC2.ToolTip.text: i18n("Close tab (Ctrl+W)")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
    }
}
