/*
    The code of a sample: folded away behind "Code" with a chevron, opens
    to the QML in a fixed-width font with a copy button.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ColumnLayout {
    id: view

    property string code
    property bool open: false
    spacing: Kirigami.Units.smallSpacing

    // the code as written in the page, without the indentation it has there
    readonly property string clean: {
        const lines = code.replace(/^\n+|\s+$/g, "").split("\n");
        let indent = Infinity;
        for (const l of lines) if (l.trim() !== "") indent = Math.min(indent, l.match(/^ */)[0].length);
        return lines.map(l => l.slice(indent === Infinity ? 0 : indent)).join("\n");
    }

    // a quiet text button (a ToolButton would draw its own text as well)
    QQC2.AbstractButton {
        id: toggle
        objectName: "codeToggle"
        text: view.open ? i18n("Hide code") : i18n("Show code")
        hoverEnabled: true
        activeFocusOnTab: true
        onClicked: view.open = !view.open
        Accessible.role: Accessible.ButtonDropDown
        Accessible.name: text
        leftPadding: Kirigami.Units.smallSpacing * 2
        rightPadding: Kirigami.Units.smallSpacing * 2
        topPadding: Kirigami.Units.smallSpacing
        bottomPadding: Kirigami.Units.smallSpacing
        background: Rectangle {
            radius: Style.radius
            color: toggle.down ? Style.navSelected : toggle.hovered ? Style.navHover : "transparent"
            border.width: toggle.visualFocus ? 2 : 0
            border.color: Style.accent
        }
        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing * 1.5
            Kirigami.Icon {
                source: "code-context"
                isMask: true
                color: Style.subText
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }
            QQC2.Label { text: toggle.text; color: Style.subText }
            Chevron { open: view.open }
        }
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: view.open ? box.implicitHeight : 0
        visible: implicitHeight > 0
        clip: true
        Behavior on implicitHeight { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }

        Rectangle {
            id: box
            width: parent.width
            implicitHeight: codeText.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Style.radius
            color: Style.dark ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.035)
            border.color: Style.cardBorder

            TextEdit {
                id: codeText
                x: Kirigami.Units.largeSpacing
                y: Kirigami.Units.largeSpacing
                width: parent.width - Kirigami.Units.largeSpacing * 2 - copy.width
                text: view.clean
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                font: Kirigami.Theme.fixedWidthFont
                color: Style.text
                selectionColor: Style.selected
                selectedTextColor: Style.text
            }
            QQC2.ToolButton {
                id: copy
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Kirigami.Units.smallSpacing
                icon.name: copied ? "checkmark" : "edit-copy"
                property bool copied: false
                onClicked: {
                    codeText.selectAll();
                    codeText.copy();
                    codeText.deselect();
                    copied = true;
                    reset.restart();
                }
                Timer { id: reset; interval: 1500; onTriggered: copy.copied = false }
                QQC2.ToolTip.text: copied ? i18n("Copied") : i18n("Copy code")
                QQC2.ToolTip.visible: hovered || copied
                QQC2.ToolTip.delay: copied ? 0 : Kirigami.Units.toolTipDelay
                Accessible.name: i18n("Copy code")
            }
        }
    }
}
