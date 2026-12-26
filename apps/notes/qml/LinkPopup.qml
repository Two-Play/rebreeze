/*
    The address of a link, asked for inside the note: a field, Apply and
    (for a link that exists) Remove.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.Popup {
    id: popup

    property color ink
    property color paper
    property bool existing: false
    readonly property alias field: field
    signal applied(string url)
    signal removed()

    function openFor(current) {
        existing = current !== "";
        field.text = current;
        open();
        field.forceActiveFocus();
        field.selectAll();
    }

    x: Kirigami.Units.smallSpacing
    y: Kirigami.Units.gridUnit * 2
    width: parent ? parent.width - 2 * Kirigami.Units.smallSpacing : 200
    padding: Kirigami.Units.smallSpacing * 2
    modal: false
    focus: true
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside

    background: Rectangle {
        radius: Style.radius
        color: Qt.tint(popup.paper, Qt.rgba(popup.ink.r, popup.ink.g, popup.ink.b, 0.06))
        border.color: Qt.rgba(popup.ink.r, popup.ink.g, popup.ink.b, 0.2)
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.TextField {
            id: field
            objectName: "linkField"
            Layout.fillWidth: true
            placeholderText: i18n("Web address")
            onAccepted: {
                popup.applied(text);
                popup.close();
            }
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.Button {
                text: i18n("Remove link")
                visible: popup.existing
                onClicked: {
                    popup.removed();
                    popup.close();
                }
            }
            Item { Layout.fillWidth: true }
            QQC2.Button {
                objectName: "applyLink"
                text: i18n("Apply")
                enabled: field.text.trim() !== ""
                onClicked: {
                    popup.applied(field.text);
                    popup.close();
                }
            }
        }
    }
}
