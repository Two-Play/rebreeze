/*
    A new alarm or the changes to one: the time, a name, the days it
    repeats on, its sound (one of the system's or a file), how long it
    snoozes, and when it would ring. Delete in the corner when editing.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "alarmDialog"

    // empty: a new alarm
    property string alarmId: ""
    property int days: 0
    property string sound: ""
    property int snooze: Config.snoozeMinutes
    // the chosen sound plays (a few seconds), to hear it
    property bool previewing: false
    // "Delete alarm" asks once more (U-15)
    property bool confirmDelete: false
    onSoundChanged: previewing = false
    onClosed: { previewing = false; confirmDelete = false; }
    onOpened: confirmDelete = false
    Timer { interval: 6000; running: dialog.previewing; onTriggered: dialog.previewing = false }
    // QtMultimedia only when it plays, and never in the tests
    Loader {
        active: dialog.previewing && !System.muted
        source: "SoundPlayer.qml"
        onLoaded: {
            item.loop = false;
            item.source = System.soundUrl(System.resolveSound(dialog.sound));
        }
    }
    readonly property alias picker: picker
    readonly property alias nameField: nameField

    title: alarmId === "" ? i18n("New alarm") : i18n("Edit alarm")
    acceptText: i18n("Save")
    acceptIcon: "document-save"
    contentWidth: Kirigami.Units.gridUnit * 24

    function openNew() {
        alarmId = "";
        picker.hour = 7;
        picker.minute = 0;
        nameField.text = "";
        days = 0;
        sound = "";
        snooze = Config.snoozeMinutes;
        open();
    }
    function openEdit(id) {
        const a = Alarms.get(id);
        if (a.alarmId === undefined) return;
        alarmId = id;
        picker.hour = a.hour;
        picker.minute = a.minute;
        nameField.text = a.name;
        days = a.days;
        sound = a.sound;
        snooze = a.snooze;
        open();
    }
    function save() {
        if (alarmId === "") {
            alarmId = Alarms.add(picker.hour, picker.minute, nameField.text.trim(), days, sound, snooze);
        } else {
            Alarms.update(alarmId, { hour: picker.hour, minute: picker.minute, name: nameField.text.trim(), days: days, sound: sound, snooze: snooze });
        }
    }

    onAccepted: save()

    TimePicker {
        id: picker
        Layout.alignment: Qt.AlignHCenter
    }
    QQC2.Label {
        objectName: "preview"
        Layout.alignment: Qt.AlignHCenter
        readonly property var at: { Clock.nowMs; return Alarms.preview(picker.hour, picker.minute, dialog.days); }
        text: Config.use24, at > 0 ? i18n("Rings %1 at %2, in %3", Config.format(at, "dddd"), Config.timeText(at), Config.until(at)) : ""
        color: Style.subText
    }

    QQC2.TextField {
        id: nameField
        objectName: "nameField"
        placeholderText: i18n("Name (optional)")
        Layout.fillWidth: true
    }

    // the days of the week, in the language's order
    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                text: i18n("Repeat")
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: Alarms.daysText(dialog.days)
                color: Style.subText
            }
        }
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            Repeater {
                model: Alarms.weekDays()
                delegate: QQC2.AbstractButton {
                    id: dayButton
                    required property var modelData
                    readonly property bool chosen: (dialog.days & modelData.day) !== 0
                    objectName: "day-" + modelData.day
                    text: modelData.name
                    checkable: true
                    checked: chosen
                    hoverEnabled: true
                    Accessible.name: modelData.longName
                    Layout.fillWidth: true
                    implicitHeight: Kirigami.Units.gridUnit * 2
                    onToggled: dialog.days = dialog.days ^ modelData.day
                    background: Rectangle {
                        radius: height / 2
                        color: dayButton.chosen ? Style.accent : dayButton.hovered ? Style.chipHover : Style.chip
                        border.color: dayButton.visualFocus ? Kirigami.Theme.focusColor : dayButton.chosen ? "transparent" : Style.chipBorder
                        border.width: dayButton.visualFocus ? 2 : 1
                    }
                    contentItem: QQC2.Label {
                        text: dayButton.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: dayButton.chosen ? Style.accentText : Style.text
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    GridLayout {
        columns: 2
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        QQC2.Label { text: i18n("Sound") }
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
        QQC2.ComboBox {
            id: soundBox
            objectName: "soundBox"
            Layout.fillWidth: true
            textRole: "text"
            valueRole: "value"
            model: {
                const list = [{ text: Config.defaultSound === "" ? i18nc("the default alarm sound", "Default") : i18n("Default (%1)", System.soundName(Config.defaultSound)), value: "" }];
                for (const s of System.sounds) list.push({ text: s.name, value: s.path });
                if (dialog.sound !== "" && !System.sounds.some(s => s.path === dialog.sound))
                    list.push({ text: System.soundName(dialog.sound), value: dialog.sound });
                list.push({ text: i18n("Choose a file…"), value: "\u0001file" });
                return list;
            }
            currentIndex: Math.max(0, model.findIndex(e => e.value === dialog.sound))
            onActivated: index => {
                const v = model[index].value;
                if (v === "\u0001file") {
                    currentIndex = Qt.binding(() => Math.max(0, model.findIndex(e => e.value === dialog.sound)));
                    fileDialog.open();
                } else {
                    dialog.sound = v;
                }
            }
        }
            QQC2.ToolButton {
                objectName: "previewSound"
                visible: !System.muted
                checkable: true
                checked: dialog.previewing
                icon.name: dialog.previewing ? "media-playback-stop" : "media-playback-start"
                display: QQC2.AbstractButton.IconOnly
                text: dialog.previewing ? i18n("Stop the sound") : i18n("Play the sound")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: dialog.previewing = !dialog.previewing
            }
        }
        QQC2.Label { text: i18n("Snooze") }
        QQC2.ComboBox {
            id: snoozeBox
            objectName: "snoozeBox"
            Layout.fillWidth: true
            textRole: "text"
            valueRole: "value"
            model: {
                const list = [{ text: i18nc("no snoozing", "Off"), value: 0 }];
                for (const m of [1, 3, 5, 10, 15, 20, 30]) list.push({ text: i18np("1 minute", "%1 minutes", m), value: m });
                if (!list.some(e => e.value === dialog.snooze)) list.push({ text: i18np("1 minute", "%1 minutes", dialog.snooze), value: dialog.snooze });
                return list;
            }
            currentIndex: Math.max(0, model.findIndex(e => e.value === dialog.snooze))
            onActivated: index => dialog.snooze = model[index].value
        }
    }

    // only for an alarm that exists
    QQC2.Button {
        objectName: "deleteButton"
        visible: dialog.alarmId !== ""
        text: dialog.confirmDelete ? i18n("Click again to delete the alarm") : i18n("Delete alarm")
        icon.name: "edit-delete"
        palette.buttonText: Style.negative
        onClicked: {
            if (!dialog.confirmDelete) {
                dialog.confirmDelete = true;
                return;
            }
            Alarms.remove(dialog.alarmId);
            dialog.close();
        }
    }

    Dialogs.FileDialog {
        id: fileDialog
        title: i18n("Choose a sound")
        nameFilters: [i18n("Sounds (*.oga *.ogg *.opus *.wav *.flac *.mp3)"), i18n("All files (*)")]
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""));
            dialog.sound = path;
        }
    }
}
