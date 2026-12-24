/*
    Media playback: app, cover, title and artist, a progress
    bar with times, and back · play/pause · forward (play in the accent colour).
    Shown in its own box above the quick settings (MediaFlyout).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: card

    readonly property var media: root.media
    readonly property var player: media ? media.player : null
    readonly property bool hasLength: player !== null && player.length > 0
    readonly property int pad: Kirigami.Units.largeSpacing * 1.5

    implicitWidth: Kirigami.Units.gridUnit * 21
    implicitHeight: content.implicitHeight + pad * 2

    // position in microseconds: the player reports it only on request
    property real position: 0
    Timer {
        interval: 1000
        repeat: true
        running: card.visible && card.media !== null && card.media.playing
        triggeredOnStart: true
        onTriggered: {
            if (card.player) {
                card.player.updatePosition();
                card.position = card.player.position;
            }
        }
    }
    Connections {
        target: card.player
        function onPositionChanged() { card.position = card.player.position; }
    }
    function raisePlayer() {
        if (card.player && card.player.canRaise) {
            card.player.Raise();
            root.expanded = false;
        }
    }
    function time(usec) {
        const s = Math.max(0, Math.floor(usec / 1000000));
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = s % 60;
        const mm = h > 0 ? String(m).padStart(2, "0") : String(m);
        return (h > 0 ? h + ":" : "") + mm + ":" + String(sec).padStart(2, "0");
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: card.pad }
        spacing: Kirigami.Units.largeSpacing

        // app: icon and name, click brings the player to the front
        Item {
            id: appRow
            Layout.fillWidth: true
            implicitHeight: appContent.implicitHeight
            opacity: appArea.containsMouse || activeFocus ? 1 : 0.7
            // keyboard: Tab, then Space/Enter/Return bring the player to the front
            activeFocusOnTab: appArea.enabled
            Accessible.role: Accessible.Button
            Accessible.name: card.player ? i18n("Show %1", card.player.identity) : ""
            Accessible.focusable: true
            Accessible.onPressAction: card.raisePlayer()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    card.raisePlayer();
                    event.accepted = true;
                }
            }
            RowLayout {
                id: appContent
                anchors { left: parent.left; right: parent.right }
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Layout.preferredWidth
                    source: card.player && card.player.iconName ? card.player.iconName : "media-default-album"
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: card.player ? card.player.identity : ""
                    textFormat: Text.PlainText
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                }
            }
            FocusRing { visible: appRow.activeFocus; radius: Kirigami.Units.cornerRadius }
            HoverHandler {
                id: appArea
                enabled: card.player !== null && card.player.canRaise
                cursorShape: Qt.PointingHandCursor
                readonly property bool containsMouse: hovered
            }
            TapHandler {
                enabled: appArea.enabled
                onTapped: card.raisePlayer()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing * 1.5

            Kirigami.ShadowedImage {
                id: cover
                Layout.preferredWidth: Kirigami.Units.gridUnit * 4.5
                Layout.preferredHeight: Layout.preferredWidth
                radius: Kirigami.Units.cornerRadius + 4
                source: card.player ? card.player.artUrl : ""
                fillMode: Image.PreserveAspectCrop
                color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.medium
                    height: width
                    visible: cover.status !== Image.Ready
                    source: "media-default-album"
                    opacity: 0.6
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Kirigami.Units.smallSpacing / 2
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: card.player && card.player.track ? card.player.track : (card.player ? card.player.identity : "")
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    visible: text !== ""
                    text: card.player ? [card.player.artist, card.player.album].filter(x => x).join(" · ") : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    opacity: 0.7
                }
            }
        }

        // progress: thin, in the accent colour, with times below
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: card.hasLength
            Item {
                Layout.fillWidth: true
                implicitHeight: 4
                Rectangle {
                    anchors.fill: parent
                    radius: 2
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                }
                Rectangle {
                    width: card.hasLength ? parent.width * Math.min(1, card.position / card.player.length) : 0
                    height: parent.height
                    radius: 2
                    color: root.accent
                    Behavior on width { NumberAnimation { duration: 950 } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.Label {
                    text: card.time(card.position)
                    font: Kirigami.Theme.smallFont
                    opacity: 0.6
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents3.Label {
                    text: card.hasLength ? card.time(card.player.length) : ""
                    font: Kirigami.Theme.smallFont
                    opacity: 0.6
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.gridUnit
            PlasmaComponents3.ToolButton {
                icon.name: "media-skip-backward"
                icon.width: Kirigami.Units.iconSizes.smallMedium
                icon.height: Kirigami.Units.iconSizes.smallMedium
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Previous")
                enabled: card.player !== null && card.player.canGoPrevious
                onClicked: card.player.Previous()
            }
            // play/pause: an accent circle
            Rectangle {
                implicitWidth: Kirigami.Units.gridUnit * 2.6
                implicitHeight: implicitWidth
                radius: width / 2
                color: playArea.pressed ? Qt.darker(root.accent, 1.15) : playArea.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent
                opacity: card.player && (card.player.canPlay || card.player.canPause) ? 1 : 0.4
                id: playButton
                Accessible.role: Accessible.Button
                Accessible.name: card.media && card.media.playing ? i18n("Pause") : i18n("Play")
                Accessible.focusable: true
                Accessible.onPressAction: playButton.activate()
                // keyboard: Tab reaches it, Space/Enter/Return play and pause
                activeFocusOnTab: true
                function activate() { if (card.player) card.player.PlayPause(); }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        playButton.activate();
                        event.accepted = true;
                    }
                }
                FocusRing { visible: playButton.activeFocus }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.smallMedium
                    height: width
                    source: card.media && card.media.playing ? "media-playback-pause" : "media-playback-start"
                    color: root.onAccent
                    isMask: true
                }
                MouseArea {
                    id: playArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: playButton.activate()
                }
            }
            PlasmaComponents3.ToolButton {
                icon.name: "media-skip-forward"
                icon.width: Kirigami.Units.iconSizes.smallMedium
                icon.height: Kirigami.Units.iconSizes.smallMedium
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Next")
                enabled: card.player !== null && card.player.canGoNext
                onClicked: card.player.Next()
            }
        }
    }
}
