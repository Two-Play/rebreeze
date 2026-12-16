/*
    Focus sessions: a large ring for the phase that runs (focus, a short
    or a long break), the round within the cycle, start or pause, skip
    and reset; below, today's sessions against the daily goal and the
    lengths.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "focusPage"

    readonly property string phaseName: Focus.phase === "longBreak" ? i18n("Long break") : Focus.phase === "break" ? i18n("Short break") : i18n("Focus")

    PageTitle {
        title: i18n("Focus")
        subtitle: i18n("Work in rounds, with breaks in between")
    }

    Card {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        ProgressRing {
            objectName: "focusRing"
            value: Focus.total > 0 ? Focus.remaining / Focus.total : 0
            color: Focus.phase === "work" ? Style.accent : Style.positive
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            Layout.preferredHeight: Kirigami.Units.gridUnit * 12
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: page.phaseName
                    color: Style.subText
                }
                QQC2.Label {
                    objectName: "focusRemaining"
                    Layout.alignment: Qt.AlignHCenter
                    text: Focus.remainingText
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 3
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: i18n("Round %1 of %2", Focus.round, Config.focusRounds)
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.largeSpacing
            QQC2.Button {
                objectName: "focusReset"
                text: i18n("Reset")
                icon.name: "chronometer-reset"
                enabled: Focus.active
                onClicked: Focus.reset()
            }
            AccentButton {
                objectName: "focusStart"
                text: Focus.running ? i18n("Pause") : Focus.active ? i18n("Continue") : i18n("Start focus")
                icon.name: Focus.running ? "media-playback-pause" : "media-playback-start"
                onClicked: Focus.toggle()
            }
            QQC2.Button {
                objectName: "focusSkip"
                text: Focus.phase === "work" ? i18n("Skip to the break") : i18n("Skip the break")
                icon.name: "media-skip-forward"
                onClicked: Focus.skip()
            }
        }
    }

    SectionLabel { text: i18n("Today") }
    Card {
        objectName: "goalCard"
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                objectName: "goalText"
                text: i18np("%2 of 1 session", "%2 of %1 sessions", Config.focusGoal, Focus.doneToday)
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: Focus.doneToday >= Config.focusGoal ? i18n("Goal reached") : i18np("1 to go", "%1 to go", Config.focusGoal - Focus.doneToday)
                color: Focus.doneToday >= Config.focusGoal ? Style.positive : Style.subText
            }
        }
        UsageBar {
            Layout.fillWidth: true
            value: Math.min(1, Focus.doneToday / Config.focusGoal)
            warnAt: 2
        }
    }

    SectionLabel { text: i18n("Lengths") }
    SpinCard {
        iconName: "view-time-schedule"
        title: i18n("Focus")
        from: 1; to: 180
        value: Config.focusWork
        suffix: " " + i18nc("minutes, after a number", "min")
        onChanged: v => Config.focusWork = v
    }
    SpinCard {
        iconName: "chronometer-pause"
        title: i18n("Short break")
        from: 1; to: 60
        value: Config.focusBreak
        suffix: " " + i18nc("minutes, after a number", "min")
        onChanged: v => Config.focusBreak = v
    }
    SpinCard {
        iconName: "chronometer-pause"
        title: i18n("Long break")
        subtitle: i18n("After the last round of a cycle")
        from: 1; to: 120
        value: Config.focusLongBreak
        suffix: " " + i18nc("minutes, after a number", "min")
        onChanged: v => Config.focusLongBreak = v
    }
    SpinCard {
        iconName: "view-refresh"
        title: i18n("Rounds in a cycle")
        from: 1; to: 12
        value: Config.focusRounds
        onChanged: v => Config.focusRounds = v
    }
    SpinCard {
        iconName: "flag"
        title: i18n("Daily goal")
        subtitle: i18n("Focus sessions a day")
        from: 1; to: 24
        value: Config.focusGoal
        onChanged: v => Config.focusGoal = v
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
