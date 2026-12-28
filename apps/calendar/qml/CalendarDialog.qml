/*
    A calendar's name and colour: a new one, an existing one, or one that
    follows an address (a subscription: read from https, http or a file,
    never written).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "calendarDialog"

    // "new", "edit" or "subscribe"
    property string mode: "new"
    property string calendarId: ""
    property string color: Store.palette[0]
    property string problem: ""
    readonly property alias nameField: nameField
    readonly property alias urlField: urlField
    signal removeRequested(string id)

    function openNew() {
        mode = "new"; calendarId = ""; problem = "";
        nameField.text = "";
        color = Store.palette[Store.calendars.length % Store.palette.length];
        open();
    }
    function openSubscribe() {
        mode = "subscribe"; calendarId = ""; problem = "";
        nameField.text = ""; urlField.text = "";
        color = Store.palette[Store.calendars.length % Store.palette.length];
        open();
    }
    function openEdit(cal) {
        mode = "edit"; calendarId = cal.id; problem = "";
        nameField.text = cal.name;
        color = cal.color;
        open();
    }

    title: mode === "edit" ? i18n("Edit calendar") : mode === "subscribe" ? i18n("Follow a calendar") : i18n("New calendar")
    acceptText: mode === "edit" ? i18n("Save") : mode === "subscribe" ? i18n("Follow") : i18n("Add")
    acceptEnabled: mode === "subscribe" ? urlField.text.trim() !== "" : nameField.text.trim() !== ""
    otherText: mode === "edit" ? i18n("Remove") : ""
    otherIcon: "edit-delete"
    contentWidth: Kirigami.Units.gridUnit * 22
    onOpened: (mode === "subscribe" ? urlField : nameField).forceActiveFocus()
    onOther: removeRequested(calendarId)
    // a subscription with an address that is none opens again with the reason
    function apply() {
        if (mode === "new") Store.addCalendar(nameField.text, color);
        else if (mode === "edit") Store.updateCalendar(calendarId, nameField.text, color);
        else if (Store.subscribe(nameField.text, color, urlField.text) === "") {
            problem = Store.lastError();
            return false;
        }
        close();
        return true;
    }
    onAccepted: if (!apply()) Qt.callLater(open)

    QQC2.TextField {
        id: urlField
        objectName: "urlField"
        visible: dialog.mode === "subscribe"
        Layout.fillWidth: true
        placeholderText: i18n("Address, such as https://example.org/holidays.ics")
        Accessible.name: i18n("Address of the calendar")
        inputMethodHints: Qt.ImhUrlCharactersOnly
    }
    QQC2.TextField {
        id: nameField
        objectName: "nameField"
        Layout.fillWidth: true
        placeholderText: dialog.mode === "subscribe" ? i18n("Name (optional)") : i18n("Name")
        Accessible.name: i18n("Name of the calendar")
        maximumLength: 80
    }
    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: Store.palette
            QQC2.AbstractButton {
                id: swatch
                required property string modelData
                required property int index
                objectName: "color-" + index
                width: Kirigami.Units.gridUnit * 1.8
                height: width
                checkable: true
                checked: dialog.color === modelData
                onClicked: dialog.color = modelData
                Accessible.name: i18n("Colour %1", index + 1)
                background: Rectangle {
                    radius: width / 2
                    color: swatch.modelData
                    border.width: swatch.checked || swatch.visualFocus ? 3 : 0
                    border.color: swatch.visualFocus ? Style.accent : Style.text
                }
                contentItem: Kirigami.Icon {
                    source: "checkmark"
                    isMask: true
                    color: "white"
                    visible: swatch.checked
                    anchors.centerIn: parent
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }
            }
        }
    }
    QQC2.Label {
        visible: dialog.mode === "subscribe"
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Style.subText
        font: Kirigami.Theme.smallFont
        text: i18n("The calendar is read from this address now and every few hours. Its events cannot be changed here.")
    }
    QQC2.Label {
        objectName: "problem"
        visible: dialog.problem !== ""
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Style.negative
        text: dialog.problem
    }
}
