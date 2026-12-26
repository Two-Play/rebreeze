/*
    The recordings: "New recording" on top, a search (names and
    transcripts), the list newest first, the settings at the bottom.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui

ColumnLayout {
    id: side

    property string page: ""
    property string current: ""
    signal recordingClicked(string path)
    signal pageClicked(string name)

    readonly property alias list: list
    readonly property alias searchField: search
    function focusSearch() {
        search.forceActiveFocus();
        search.selectAll();
    }

    spacing: Kirigami.Units.smallSpacing
    clip: true

    NavItem {
        objectName: "nav-record"
        text: Recorder.active ? i18n("Recording…") : i18n("New recording")
        iconName: "media-record"
        selected: side.page === "record"
        onClicked: side.pageClicked("record")
        // a recording runs: a red dot
        Rectangle {
            visible: Recorder.active
            width: Kirigami.Units.smallSpacing * 2
            height: width
            radius: width / 2
            color: Recorder.state === "paused" ? Style.neutral : Style.negative
        }
    }

    SearchField {
        id: search
        objectName: "search"
        placeholderText: i18n("Search recordings")
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing * 2
        Layout.rightMargin: Kirigami.Units.smallSpacing * 2
        Layout.topMargin: Kirigami.Units.smallSpacing
        onTextChanged: Library.search = text
        Keys.onDownPressed: {
            list.forceActiveFocus();
            if (list.count > 0) list.currentIndex = 0;
        }
    }

    QQC2.Label {
        text: Library.search.trim() !== "" ? i18np("1 recording found", "%1 recordings found", Library.count)
                                           : i18np("1 recording", "%1 recordings", Library.total)
        visible: Library.total > 0
        color: Style.subText
        font: Kirigami.Theme.smallFont
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.topMargin: Kirigami.Units.smallSpacing
    }

    ListView {
        id: list
        objectName: "recordingList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: Library
        spacing: 2
        keyNavigationEnabled: true
        currentIndex: -1
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        delegate: RecordingRow {
            width: ListView.view.width
            selected: side.current !== "" && path === side.current
            onClicked: side.recordingClicked(path)
        }
        Keys.onReturnPressed: if (currentIndex >= 0) side.recordingClicked(Library.pathAt(currentIndex))

        // nothing yet, or nothing found
        ColumnLayout {
            objectName: "emptyList"
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            visible: list.count === 0
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: Library.total === 0 ? "audio-input-microphone" : "search"
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                isMask: true
                color: Style.subText
                opacity: 0.6
            }
            QQC2.Label {
                text: Library.total === 0 ? i18n("No recordings yet") : i18n("Nothing found")
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: Library.total === 0 ? i18n("Your recordings show up here.") : i18n("No name or transcript contains “%1”.", Library.search.trim())
                textFormat: Text.PlainText
                color: Style.subText
                font: Kirigami.Theme.smallFont
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }

    NavItem {
        objectName: "nav-settings"
        text: i18n("Settings")
        iconName: "configure"
        selected: side.page === "settings"
        onClicked: side.pageClicked("settings")
    }
    Item { implicitHeight: Kirigami.Units.smallSpacing }
}
