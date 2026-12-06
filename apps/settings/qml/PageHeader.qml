/*
    Title of a page as a path, like the Windows 11 settings:
    "Network & internet › Proxy" in one large line. The earlier parts
    are links back (grey, highlighted on hover), the last part is the
    page itself. trail adds deeper levels (e.g. one app's shortcuts);
    levelClicked(0) means the page itself, i the i-th trail entry.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: header

    property string category
    property string title
    property bool crumb: true
    property var trail: []
    property string description
    // the smaller version that stays at the top while scrolling
    property bool compact: false
    signal categoryClicked(string id)
    signal levelClicked(int index)

    spacing: Kirigami.Units.smallSpacing
    Layout.fillWidth: true
    Layout.bottomMargin: compact ? 0 : Kirigami.Units.largeSpacing

    // [{text, action}]; action -1 = the area, i >= 0 = levelClicked(i)
    readonly property var parts: {
        const list = [];
        if (crumb) list.push({ text: Nav.area(category).name, action: -1 });
        list.push({ text: title, action: 0 });
        for (let i = 0; i < trail.length; ++i) list.push({ text: trail[i], action: i + 1 });
        return list;
    }

    component Part: QQC2.AbstractButton {
        id: part
        property bool last
        hoverEnabled: !last
        enabled: !last
        activeFocusOnTab: !last
        Layout.fillWidth: last
        Layout.minimumWidth: last ? Kirigami.Units.gridUnit * 4 : implicitWidth
        Accessible.role: last ? Accessible.Heading : Accessible.Link
        contentItem: Kirigami.Heading {
            text: part.text
            level: header.compact ? 2 : 1
            font.pointSize: header.compact ? Kirigami.Theme.defaultFont.pointSize * 1.25 : Style.titleSize
            font.weight: part.last ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
            color: part.last ? Style.text : (part.hovered || part.visualFocus ? Style.accent : Style.subText)
            Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
        }
        background: Rectangle {
            visible: part.visualFocus
            color: "transparent"
            radius: Style.radius
            border.width: 2
            border.color: Style.accent
        }
        HoverHandler { cursorShape: part.last ? Qt.ArrowCursor : Qt.PointingHandCursor }
    }

    Item { visible: !header.compact; implicitHeight: Kirigami.Units.gridUnit * 1.2 - header.spacing }
    RowLayout {
        Layout.fillWidth: true
        spacing: header.compact ? Kirigami.Units.smallSpacing : Kirigami.Units.smallSpacing * 2
        Repeater {
            model: header.parts
            delegate: RowLayout {
                id: step
                required property var modelData
                required property int index
                readonly property bool last: index === header.parts.length - 1
                spacing: Kirigami.Units.smallSpacing * 2
                Layout.fillWidth: last
                Part {
                    text: step.modelData.text
                    last: step.last
                    onClicked: {
                        if (step.modelData.action < 0) header.categoryClicked(header.category);
                        else header.levelClicked(step.modelData.action);
                    }
                }
                Kirigami.Icon {
                    visible: !step.last
                    source: "go-next-symbolic"
                    isMask: true
                    color: Style.subText
                    Layout.preferredWidth: header.compact ? Kirigami.Units.iconSizes.small : Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: header.compact ? Kirigami.Units.iconSizes.small : Kirigami.Units.iconSizes.smallMedium
                }
            }
        }
    }
    QQC2.Label {
        visible: header.description !== "" && !header.compact
        text: header.description
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
}
