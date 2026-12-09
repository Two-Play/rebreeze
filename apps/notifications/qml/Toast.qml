/*
    One notification, like a toast of Windows 11: the app's icon and name
    small on top (the close button appears on hover), the picture on the
    left, the title in bold and the text below, a progress bar, and the
    app's actions as buttons of equal width. A click on the card is the
    app's default action; a swipe to the right dismisses it. The time it
    stays pauses while the pointer is on it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Notifications
import ReBreeze.Ui
import ReBreeze.Ui.Native

Item {
    id: toast

    required property int index
    required property int notificationId
    required property string appName
    required property string appIcon
    required property string summary
    required property string body
    required property var actions
    required property bool hasDefault
    required property string image
    required property int urgency
    required property int timeout
    required property int progress
    required property int serial

    objectName: "toast-" + notificationId
    readonly property bool critical: urgency === 2
    // moved to the right: sliding in and out, and while swiped
    property real slide: 0
    // time left (ms); paused while hovered
    property int remaining: 0
    readonly property bool hovered: hover.hovered

    implicitHeight: card.implicitHeight
    height: implicitHeight

    // the required properties arrive in any order while the card is made:
    // the time starts once all are there, and again when the app replaces it
    property bool ready: false
    Component.onCompleted: {
        remaining = timeout;
        ready = true;
    }
    onSerialChanged: if (ready) remaining = timeout
    Timer {
        interval: 100
        repeat: true
        running: toast.ready && toast.timeout > 0 && !toast.hovered && !drag.active
        onTriggered: {
            toast.remaining -= interval;
            if (toast.remaining <= 0) {
                stop();
                Server.expire(toast.notificationId);
            }
        }
    }

    // the shadow under the card
    RectangularShadow {
        anchors.fill: card
        anchors.leftMargin: toast.slide
        anchors.rightMargin: -toast.slide
        radius: card.radius
        offset.y: 3
        blur: 18
        spread: 0
        color: Qt.rgba(0, 0, 0, Style.dark ? 0.45 : 0.18)
        opacity: card.opacity
    }

    Rectangle {
        id: card
        objectName: "card"
        x: toast.slide + (drag.active ? drag.translation.x : 0)
        width: parent.width
        implicitHeight: column.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: Style.radius + 2
        // the surface of a raised band, nearly solid: readable on any wallpaper
        color: Style.dark ? Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.04)) : Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.6))
        border.color: Style.chipBorder
        opacity: 1 - Math.min(0.8, Math.max(0, x) / width)

        // critical: a red line on the left, like a Notice
        Rectangle {
            visible: toast.critical
            x: 0
            anchors.verticalCenter: parent.verticalCenter
            width: Style.pillWidth
            height: parent.height - card.radius * 2
            radius: width / 2
            color: Style.negative
        }

        HoverHandler { id: hover }
        TapHandler {
            enabled: toast.hasDefault
            onTapped: Server.invoke(toast.notificationId, "default", toast.Window.window)
        }
        DragHandler {
            id: drag
            target: null
            xAxis.enabled: true
            yAxis.enabled: false
            onActiveChanged: if (!active && translation.x > card.width / 3) Server.dismiss(toast.notificationId)
        }
        Behavior on x { enabled: !drag.active; NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: column
            x: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            y: Kirigami.Units.largeSpacing
            width: parent.width - x * 2
            spacing: Kirigami.Units.smallSpacing * 2

            // ---- app ----
            RowLayout {
                spacing: Kirigami.Units.smallSpacing * 2
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: toast.appIcon !== "" ? toast.appIcon : "preferences-desktop-notification"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: toast.appName !== "" ? toast.appName : i18n("Notification")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                // a small close button, shown on hover (and always when it stays)
                QQC2.AbstractButton {
                    id: closeButton
                    objectName: "close"
                    hoverEnabled: true
                    opacity: toast.hovered || toast.timeout === 0 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Style.fast } }
                    implicitWidth: Kirigami.Units.gridUnit * 1.3
                    implicitHeight: implicitWidth
                    onClicked: Server.dismiss(toast.notificationId)
                    Accessible.name: i18n("Close")
                    background: Rectangle {
                        radius: Style.radiusSmall
                        color: closeButton.down ? Style.chip : closeButton.hovered ? Style.chipHover : "transparent"
                    }
                    contentItem: Item {
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "window-close-symbolic"
                            isMask: true
                            color: closeButton.hovered ? Style.text : Style.subText
                            width: Math.round(Kirigami.Units.iconSizes.small * 0.7)
                            height: width
                        }
                    }
                }
            }

            // ---- what it says ----
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true

                Item {
                    visible: toast.image !== ""
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Kirigami.Units.iconSizes.large
                    Layout.alignment: Qt.AlignTop
                    // a picture round-cornered; an icon name as it is
                    readonly property bool isIcon: toast.image.indexOf(":") < 0
                    Kirigami.Icon {
                        visible: parent.isIcon
                        anchors.fill: parent
                        source: parent.isIcon ? toast.image : ""
                    }
                    Image {
                        id: picture
                        visible: false
                        anchors.fill: parent
                        source: parent.isIcon ? "" : toast.image
                        sourceSize.width: width * 2
                        sourceSize.height: height * 2
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    MultiEffect {
                        visible: !parent.isIcon
                        anchors.fill: parent
                        source: picture
                        maskEnabled: true
                        maskSource: pictureMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                    }
                    Rectangle {
                        id: pictureMask
                        anchors.fill: parent
                        radius: Style.radius
                        visible: false
                        layer.enabled: true
                    }
                }

                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    QQC2.Label {
                        objectName: "summary"
                        visible: text !== ""
                        text: toast.summary
                        textFormat: Text.StyledText
                        color: Style.text
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        objectName: "body"
                        visible: text !== ""
                        text: toast.body
                        textFormat: Text.StyledText
                        color: Style.dark ? Style.alpha(Style.text, 0.82) : Style.alpha(Style.text, 0.78)
                        linkColor: Style.accent
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        onLinkActivated: link => Qt.openUrlExternally(link)
                        HoverHandler { cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }
                }
            }

            // ---- progress ----
            RowLayout {
                visible: toast.progress >= 0
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                UsageBar {
                    value: toast.progress / 100
                    warnAt: 2
                }
                QQC2.Label {
                    text: toast.progress + " %"
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
            }

            // ---- actions: buttons of equal width ----
            RowLayout {
                visible: toast.actions.length > 0
                spacing: Kirigami.Units.smallSpacing * 2
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Repeater {
                    model: toast.actions
                    // the first one filled with the accent when it matters
                    // (critical), the others plain
                    delegate: Loader {
                        id: actionHost
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        sourceComponent: index === 0 && toast.critical ? accentAction : plainAction
                        Component {
                            id: plainAction
                            QQC2.Button {
                                objectName: "action-" + actionHost.modelData.id
                                text: actionHost.modelData.text
                                onClicked: Server.invoke(toast.notificationId, actionHost.modelData.id, toast.Window.window)
                            }
                        }
                        Component {
                            id: accentAction
                            AccentButton {
                                objectName: "action-" + actionHost.modelData.id
                                text: actionHost.modelData.text
                                onClicked: Server.invoke(toast.notificationId, actionHost.modelData.id, toast.Window.window)
                            }
                        }
                    }
                }
            }
        }
    }
}
