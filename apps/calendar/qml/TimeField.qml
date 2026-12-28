/*
    A time of day to type: "9", "9:30", "930", "9 pm". Up and down move
    it by a quarter of an hour. `minute` is minutes since midnight.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

QQC2.TextField {
    id: field

    property int minute: 9 * 60
    signal edited(int minute)
    readonly property bool valid: Dates.parseTime(text) >= 0

    implicitWidth: Kirigami.Units.gridUnit * 6
    horizontalAlignment: Text.AlignHCenter
    color: valid ? Style.text : Style.negative
    selectByMouse: true
    Accessible.description: i18n("A time, such as 9:30. Up and down change it by 15 minutes.")

    function show() { text = Dates.timeText(minute); }
    function take() {
        const m = Dates.parseTime(text);
        if (m >= 0 && m !== minute) {
            minute = m;
            edited(m);
        }
        show();
    }
    function step(by) {
        const from = Dates.parseTime(text) >= 0 ? Dates.parseTime(text) : minute;
        minute = Math.max(0, Math.min(24 * 60 - 15, Math.round((from + by) / 15) * 15));
        show();
        edited(minute);
    }
    onMinuteChanged: if (!activeFocus) show()
    onEditingFinished: take()
    onActiveFocusChanged: if (activeFocus) selectAll()
    Keys.onUpPressed: step(15)
    Keys.onDownPressed: step(-15)
    Component.onCompleted: show()
}
