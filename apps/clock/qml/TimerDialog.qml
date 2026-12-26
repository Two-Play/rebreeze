/*
    A new timer, or another name and length for one: hours, minutes and
    seconds, and a name (without one the timer is called by its length).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "timerDialog"

    // empty: a new timer
    property string timerId: ""
    readonly property int length: (hours.value * 3600 + minutes.value * 60 + seconds.value) * 1000
    readonly property alias nameField: nameField
    readonly property alias hours: hours
    readonly property alias minutes: minutes
    readonly property alias seconds: seconds

    title: timerId === "" ? i18n("New timer") : i18n("Change timer")
    acceptText: timerId === "" ? i18n("Start") : i18n("Save")
    acceptIcon: timerId === "" ? "media-playback-start" : "document-save"
    acceptEnabled: length > 0

    function setLength(ms) {
        const s = Math.round(ms / 1000);
        hours.value = Math.floor(s / 3600);
        minutes.value = Math.floor(s / 60) % 60;
        seconds.value = s % 60;
    }
    function openNew() {
        timerId = "";
        nameField.text = "";
        setLength(5 * 60000);
        open();
    }
    function openEdit(id) {
        const t = Timers.get(id);
        if (t.timerId === undefined) return;
        timerId = id;
        // the name as typed, not the length shown for a timer without one
        nameField.text = t.name === Timers.durationText(t.duration) ? "" : t.name;
        setLength(t.duration);
        open();
    }
    onAccepted: {
        if (timerId === "") {
            timerId = Timers.add(nameField.text.trim(), length, true);
        } else {
            Timers.rename(timerId, nameField.text.trim());
            if (length !== Timers.get(timerId).duration) Timers.setDuration(timerId, length);
        }
    }

    component Field: ColumnLayout {
        property alias value: spin.value
        property alias to: spin.to
        property string label
        spacing: 2
        Layout.fillWidth: true
        QQC2.SpinBox {
            id: spin
            editable: true
            from: 0
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.6
            font.features: { "tnum": 1 }
            textFromValue: (v, locale) => String(v).padStart(2, "0")
            valueFromText: (t, locale) => parseInt(t, 10) || 0
            Accessible.name: parent.label
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: parent.label
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Layout.alignment: Qt.AlignHCenter
        }
    }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Field { id: hours; objectName: "hours"; to: 99; label: i18n("Hours") }
        Field { id: minutes; objectName: "minutes"; to: 59; label: i18n("Minutes") }
        Field { id: seconds; objectName: "seconds"; to: 59; label: i18n("Seconds") }
    }
    QQC2.TextField {
        id: nameField
        objectName: "nameField"
        placeholderText: i18n("Name (optional)")
        Layout.fillWidth: true
        onAccepted: if (dialog.acceptEnabled) dialog.accept()
    }
}
