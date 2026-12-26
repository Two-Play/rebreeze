/*
    The stopwatch: the time large, in hundredths of a second, the current
    lap below; start or stop, lap or reset, and the laps in a list with
    lap and total time, the best and the worst marked. The laps can be
    copied as a table. Space starts and stops, L takes a lap, R resets.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

FocusScope {
    id: page
    objectName: "stopwatchPage"
    focus: true

    // the shown time, refreshed while it runs
    property real elapsed: Stopwatch.elapsed()
    property real lap: Stopwatch.currentLap()
    readonly property alias lapList: lapList
    function refresh() {
        elapsed = Stopwatch.elapsed();
        lap = Stopwatch.currentLap();
    }
    Timer {
        interval: 30
        repeat: true
        running: Stopwatch.running && page.visible
        onTriggered: page.refresh()
    }
    Connections {
        target: Stopwatch
        function onChanged() { page.refresh(); }
    }
    Connections {
        target: Clock
        function onJumped() { page.refresh(); }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space) Stopwatch.toggle();
        else if (event.key === Qt.Key_L && Stopwatch.running) Stopwatch.lap();
        else if (event.key === Qt.Key_R && !Stopwatch.running) Stopwatch.reset();
        else return;
        event.accepted = true;
    }
    Component.onCompleted: forceActiveFocus()

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Kirigami.Units.gridUnit
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.largeSpacing

        PageTitle {
            title: i18n("Stopwatch")
            pinned: false
            QQC2.Button {
                objectName: "copyLaps"
                text: i18n("Copy laps")
                icon.name: "edit-copy"
                enabled: Stopwatch.lapCount > 0
                onClicked: System.copy(Stopwatch.lapsText())
            }
        }

        // the time
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.gridUnit
            spacing: 0
            QQC2.Label {
                objectName: "elapsed"
                Layout.alignment: Qt.AlignHCenter
                text: Stopwatch.text(page.elapsed)
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 5
                font.weight: Font.Light
                font.features: { "tnum": 1 }
            }
            QQC2.Label {
                objectName: "currentLap"
                Layout.alignment: Qt.AlignHCenter
                visible: Stopwatch.lapCount > 0
                text: i18n("Lap %1: %2", Stopwatch.lapCount + 1, Stopwatch.text(page.lap))
                color: Style.subText
                font.features: { "tnum": 1 }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.gridUnit
            QQC2.Button {
                objectName: "lapButton"
                text: Stopwatch.running || !Stopwatch.started ? i18n("Lap") : i18n("Reset")
                icon.name: Stopwatch.running || !Stopwatch.started ? "chronometer-lap" : "chronometer-reset"
                enabled: Stopwatch.started
                implicitWidth: Kirigami.Units.gridUnit * 8
                onClicked: Stopwatch.running ? Stopwatch.lap() : Stopwatch.reset()
            }
            AccentButton {
                objectName: "startButton"
                text: Stopwatch.running ? i18n("Stop") : Stopwatch.started ? i18n("Resume") : i18n("Start")
                icon.name: Stopwatch.running ? "media-playback-pause" : "media-playback-start"
                implicitWidth: Kirigami.Units.gridUnit * 8
                onClicked: Stopwatch.toggle()
            }
        }

        // the laps
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 36
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: Kirigami.Units.gridUnit
            visible: Stopwatch.lapCount > 0
            radius: Style.radiusLarge
            color: Style.card
            border.color: Style.cardBorder

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    Layout.rightMargin: Kirigami.Units.largeSpacing
                    QQC2.Label { text: i18n("Lap"); color: Style.subText; Layout.preferredWidth: Kirigami.Units.gridUnit * 7 }
                    QQC2.Label { text: i18n("Lap time"); color: Style.subText; Layout.fillWidth: true; horizontalAlignment: Text.AlignRight }
                    QQC2.Label { text: i18n("Total"); color: Style.subText; Layout.fillWidth: true; horizontalAlignment: Text.AlignRight }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Style.separator }
                ListView {
                    id: lapList
                    objectName: "lapList"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: Stopwatch.laps
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                    delegate: RowLayout {
                        id: row
                        required property var modelData
                        objectName: "lap-" + modelData.number
                        width: ListView.view.width
                        height: Style.rowHeight
                        readonly property color tone: modelData.best ? Style.positive : modelData.worst ? Style.negative : Style.text
                        RowLayout {
                            Layout.leftMargin: Kirigami.Units.largeSpacing
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                            spacing: Kirigami.Units.smallSpacing
                            QQC2.Label {
                                text: String(row.modelData.number).padStart(2, "0")
                                font.features: { "tnum": 1 }
                            }
                            // "Best" / "Worst" as a small chip
                            Rectangle {
                                visible: row.modelData.best || row.modelData.worst
                                implicitWidth: chip.implicitWidth + Kirigami.Units.smallSpacing * 3
                                implicitHeight: chip.implicitHeight + 2
                                radius: height / 2
                                color: Style.alpha(row.tone, 0.15)
                                QQC2.Label {
                                    id: chip
                                    anchors.centerIn: parent
                                    text: row.modelData.best ? i18nc("the best lap", "Best") : i18nc("the worst lap", "Worst")
                                    color: row.tone
                                    font: Kirigami.Theme.smallFont
                                }
                            }
                        }
                        QQC2.Label {
                            text: row.modelData.lapText
                            color: row.tone
                            font.features: { "tnum": 1 }
                            horizontalAlignment: Text.AlignRight
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: row.modelData.splitText
                            font.features: { "tnum": 1 }
                            horizontalAlignment: Text.AlignRight
                            Layout.fillWidth: true
                            Layout.rightMargin: Kirigami.Units.largeSpacing
                        }
                    }
                }
            }
        }
        Item {
            visible: Stopwatch.lapCount === 0
            Layout.fillHeight: true
        }
    }
}
