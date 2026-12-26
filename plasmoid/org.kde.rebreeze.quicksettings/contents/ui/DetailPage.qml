/*
    Detail page: back button, title, optional switch, list, link to settings.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

ColumnLayout {
    id: page

    property string title
    property bool hasSwitch
    property bool switchChecked
    property string emptyText
    property string settingsText: i18n("More settings")
    property alias model: list.model
    property alias delegate: list.delegate
    // below the rows, scrolling with them
    property alias listFooter: list.footer
    readonly property alias listItem: list
    signal back()
    signal switchToggled(bool on)
    signal settingsRequested()
    // the keyboard starts at the back button
    function focusFirst() { backButton.forceActiveFocus(Qt.OtherFocusReason); }
    readonly property alias backItem: backButton

    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        PlasmaComponents3.ToolButton {
            id: backButton
            icon.name: "go-previous-symbolic"
            display: PlasmaComponents3.AbstractButton.IconOnly
            text: i18n("Back")
            PlasmaComponents3.ToolTip.text: text
            PlasmaComponents3.ToolTip.visible: hovered
            onClicked: page.back()
        }
        Kirigami.Heading {
            Layout.fillWidth: true
            level: 4
            text: page.title
            elide: Text.ElideRight
        }
        PlasmaComponents3.Switch {
            visible: page.hasSwitch
            checked: page.switchChecked
            onToggled: page.switchToggled(checked)
            Accessible.name: page.title
        }
    }

    PlasmaComponents3.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            clip: true
            spacing: 2
            reuseItems: true
            Kirigami.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: list.count === 0 && page.emptyText !== ""
                text: page.emptyText
            }
        }
    }

    PlasmaComponents3.ToolButton {
        Layout.alignment: Qt.AlignLeft
        text: page.settingsText
        icon.name: "configure-symbolic"
        onClicked: page.settingsRequested()
    }
}
