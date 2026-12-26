/*
    The playing view: a video fills it; for music the big cover with
    title, artist and album over a blurred copy of the cover.
    A double click switches full screen, the
    button at the top left goes back to the library.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import QtMultimedia
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui

Rectangle {
    id: view

    required property Player player
    property bool fullScreen: false
    readonly property alias videoOutput: video
    readonly property var item: player.current
    readonly property bool showsVideo: player.hasVideo
    signal back()
    signal toggleFullScreen()
    // the pointer moved (shows the bar again in full screen)
    signal activity()

    color: showsVideo ? "black" : Style.window

    // ---- music: the blurred cover behind --------------------------------
    Image {
        id: backdrop
        anchors.fill: parent
        visible: false
        source: !view.showsVideo && view.item ? view.item.cover : ""
        sourceSize.width: 128
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    MultiEffect {
        anchors.fill: parent
        source: backdrop
        visible: !view.showsVideo && backdrop.status === Image.Ready
        blurEnabled: true
        blur: 1
        blurMax: 64
        saturation: 0.2
        autoPaddingEnabled: false
    }
    Rectangle {
        anchors.fill: parent
        visible: !view.showsVideo && backdrop.status === Image.Ready
        color: Style.alpha(Style.window, Style.dark ? 0.62 : 0.55)
    }

    RowLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, Kirigami.Units.gridUnit * 48)
        visible: !view.showsVideo
        spacing: Kirigami.Units.gridUnit * 2

        CoverArt {
            objectName: "bigCover"
            source: view.item ? view.item.cover : ""
            readonly property real side: Math.min(view.height - Kirigami.Units.gridUnit * 6, Kirigami.Units.gridUnit * 18, view.width * 0.4)
            Layout.preferredWidth: side
            Layout.preferredHeight: side
            radius: Style.radiusLarge
        }
        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            Kirigami.Heading {
                objectName: "bigTitle"
                textFormat: Text.PlainText
                text: view.item ? view.item.title : i18n("Nothing is playing")
                level: 1
                font.pointSize: Style.titleSize * 1.15
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                textFormat: Text.PlainText
                text: view.item ? (view.item.artist || i18n("Unknown artist")) : ""
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                textFormat: Text.PlainText
                text: !view.item ? "" : view.item.year > 0 && view.item.album ? i18nc("album · year", "%1 · %2", view.item.album, String(view.item.year))
                                                        : (view.item.album || "")
                color: Style.subText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                visible: view.player.errorString !== ""
                text: i18n("Cannot play this file: %1", view.player.errorString)
                color: Style.negative
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.largeSpacing
            }
        }
    }

    // ---- video ------------------------------------------------------------
    VideoOutput {
        id: video
        objectName: "videoOutput"
        anchors.fill: parent
        visible: view.showsVideo
        fillMode: VideoOutput.PreserveAspectFit
    }
    QQC2.Label {
        anchors.centerIn: parent
        visible: view.showsVideo && view.player.errorString !== ""
        text: i18n("Cannot play this file: %1", view.player.errorString)
        color: "white"
    }

    MouseArea {
        objectName: "stageMouse"
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        // the pointer goes with the bars in full screen
        cursorShape: view.showsVideo && view.fullScreen && !view.barShown ? Qt.BlankCursor : Qt.ArrowCursor
        onPositionChanged: view.activity()
        onClicked: if (view.showsVideo) view.player.toggle()
        onDoubleClicked: {
            // the single click paused: undo that
            if (view.showsVideo) view.player.toggle();
            view.toggleFullScreen();
        }
    }

    // back to the library
    QQC2.ToolButton {
        id: backButton
        objectName: "backButton"
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: Kirigami.Units.largeSpacing
        visible: !view.fullScreen || view.barShown
        icon.name: "go-previous"
        icon.color: view.showsVideo ? "white" : Style.text
        text: i18n("Library")
        display: QQC2.AbstractButton.TextBesideIcon
        Kirigami.Theme.inherit: !view.showsVideo
        Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
        onClicked: view.back()
        Accessible.name: i18n("Back to the library")
    }
    // the title of the video at the top
    QQC2.Label {
        anchors.left: backButton.right
        anchors.right: parent.right
        anchors.verticalCenter: backButton.verticalCenter
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.rightMargin: Kirigami.Units.largeSpacing
        visible: view.showsVideo && backButton.visible && view.item !== null
        text: view.item ? view.item.title : ""
        color: "white"
        elide: Text.ElideRight
        style: Text.Outline
        styleColor: Qt.rgba(0, 0, 0, 0.4)
    }
    property bool barShown: true
}
