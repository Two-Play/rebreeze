/*
    A card that opens downwards (accordion, like the expanders of the
    Windows 11 settings): icon, title and description on top, an
    optional control in the header (control: e.g. a switch) and the
    dependent settings inside, as flat rows below a line.

    ExpanderCard {
        title: "…"; control: QQC2.Switch {…}
        ComboCard {…}      // shown flat and indented
    }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

Rectangle {
    id: exp

    property string iconName
    property string title
    property string subtitle
    property bool expanded: false
    default property alias content: inner.data
    property alias control: controlHost.data
    // a switch in the header (the common case): isOn, switched(on)
    property bool switchable: false
    property bool isOn: false
    signal switched(bool on)

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    radius: Style.radius
    color: Style.card
    border.color: Style.cardBorder

    // the rows inside draw flat and indented
    function adopt() {
        for (let i = 0; i < inner.children.length; ++i) {
            const c = inner.children[i];
            if (c.nested !== undefined) c.nested = true;
        }
    }
    Component.onCompleted: adopt()

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 0

        SettingCard {
            id: head
            flat: true
            iconName: exp.iconName
            title: exp.title
            subtitle: exp.subtitle
            chevron: false
            onClicked: exp.expanded = !exp.expanded
            Accessible.role: Accessible.ButtonDropDown
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                QQC2.Switch {
                    visible: exp.switchable
                    checked: exp.isOn
                    onToggled: exp.switched(checked)
                    Accessible.name: exp.title
                }
                Item {
                    id: controlHost
                    implicitWidth: childrenRect.width
                    implicitHeight: childrenRect.height
                    Layout.alignment: Qt.AlignVCenter
                }
                Kirigami.Icon {
                    source: "go-down-symbolic"
                    isMask: true
                    color: Style.subText
                    rotation: exp.expanded ? 180 : 0
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    Behavior on rotation { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                }
            }
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: exp.expanded ? inner.implicitHeight : 0
            visible: implicitHeight > 0
            clip: true
            Behavior on implicitHeight { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
            ColumnLayout {
                id: inner
                width: parent.width
                spacing: 0
                opacity: exp.expanded ? 1 : 0
                onChildrenChanged: exp.adopt()
                Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
            }
        }
    }
}
