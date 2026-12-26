/*
    One notification in the notification centre: a card with the app's
    icon, title, text, time and the app's actions. A click runs the default
    action (and brings the app forward); the cross on hover closes it. An
    app that takes a reply gets a field for it. Folded away (the older
    ones of a long group) it takes no room.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Notifications
import ReBreeze.Ui

QQC2.AbstractButton {
    id: item

    required property int notificationId
    required property string appIcon
    required property string summary
    required property string body
    required property var actions
    required property bool hasDefault
    required property string image
    required property int urgency
    required property int progress
    required property date time
    required property string appName
    required property int groupIndex
    required property bool canReply
    required property string replyLabel
    required property string replyPlaceholder
    property string when: ""
    // the older ones of a long group, until the group is opened
    property bool folded: false
    // room below the card (the list itself has no spacing: a folded entry
    // would leave a gap)
    readonly property int gap: Kirigami.Units.smallSpacing * 2
    visible: !folded
    height: folded ? 0 : implicitHeight
    bottomInset: gap
    bottomPadding: padding + gap
    function sendReply() {
        if (replyField.text.trim() !== "") Server.reply(notificationId, replyField.text);
    }

    objectName: "entry-" + notificationId
    hoverEnabled: true
    padding: Kirigami.Units.largeSpacing
    onClicked: if (hasDefault) Server.invoke(notificationId, "default", Window.window)
    // the title as plain text (it comes with HTML entities)
    readonly property string plainSummary: summary.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'").replace(/&amp;/g, "&")
    // the cross shows on hover and on keyboard focus
    readonly property bool showClose: hovered || activeFocus || closeButton.activeFocus || replyField.activeFocus
    focusPolicy: Qt.StrongFocus
    Accessible.name: plainSummary

    background: Rectangle {
        radius: Style.radius
        color: item.down && item.hasDefault ? Style.cardPressed : item.hovered ? Style.cardHover : Style.card
        border.color: item.visualFocus ? Style.accent : Style.cardBorder
        border.width: item.visualFocus ? 2 : 1
        Behavior on color { ColorAnimation { duration: Style.fast } }
        // critical: the red line, like the popup
        Rectangle {
            visible: item.urgency === 2
            anchors.verticalCenter: parent.verticalCenter
            width: Style.pillWidth
            height: parent.height - Style.radius * 2
            radius: width / 2
            color: Style.negative
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing * 2
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            // the picture, else the app's icon
            Item {
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                Layout.alignment: Qt.AlignTop
                readonly property string picture: item.image !== "" ? item.image : item.appIcon !== "" ? item.appIcon : "preferences-desktop-notification"
                readonly property bool isIcon: picture.indexOf(":") < 0
                Kirigami.Icon {
                    visible: parent.isIcon
                    anchors.fill: parent
                    source: parent.isIcon ? parent.picture : ""
                }
                Rectangle {
                    visible: !parent.isIcon
                    anchors.fill: parent
                    radius: Style.radiusSmall
                    clip: true
                    color: "transparent"
                    Image {
                        anchors.fill: parent
                        source: parent.parent.isIcon ? "" : parent.parent.picture
                        sourceSize.width: width * 2
                        sourceSize.height: height * 2
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        visible: text !== ""
                        text: item.summary
                        textFormat: Text.StyledText
                        font.weight: Font.DemiBold
                        color: Style.text
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        visible: !item.showClose
                        text: item.when
                        font: Kirigami.Theme.smallFont
                        color: Style.subText
                    }
                    // the cross where the time was
                    QQC2.AbstractButton {
                        id: closeButton
                        objectName: "close"
                        visible: item.showClose
                        hoverEnabled: true
                        focusPolicy: Qt.StrongFocus
                        implicitWidth: Kirigami.Units.gridUnit * 1.2
                        implicitHeight: implicitWidth
                        onClicked: Server.dismiss(item.notificationId)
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
                                color: Style.subText
                                width: Math.round(Kirigami.Units.iconSizes.small * 0.7)
                                height: width
                            }
                        }
                    }
                }
                QQC2.Label {
                    visible: text !== ""
                    text: item.body
                    textFormat: Text.StyledText
                    color: Style.alpha(Style.text, 0.8)
                    linkColor: Style.accent
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    onLinkActivated: link => Server.openLink(link)
                }
                UsageBar {
                    visible: item.progress >= 0
                    value: item.progress / 100
                    warnAt: 2
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                }
            }
        }
        // the app's actions
        RowLayout {
            visible: item.actions.length > 0
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.fillWidth: true
            Repeater {
                model: item.actions
                delegate: QQC2.Button {
                    required property var modelData
                    objectName: "action-" + modelData.id
                    text: modelData.text
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    onClicked: Server.invoke(item.notificationId, modelData.id, Window.window)
                }
            }
        }
        // the reply
        RowLayout {
            objectName: "replyRow"
            visible: item.canReply
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.fillWidth: true
            QQC2.TextField {
                id: replyField
                objectName: "replyField"
                placeholderText: item.replyPlaceholder !== "" ? item.replyPlaceholder : i18n("Write a reply")
                Layout.fillWidth: true
                Accessible.name: item.replyLabel !== "" ? item.replyLabel : i18n("Reply")
                onAccepted: item.sendReply()
            }
            QQC2.Button {
                objectName: "replySend"
                enabled: replyField.text.trim() !== ""
                text: i18n("Send")
                onClicked: item.sendReply()
            }
        }
    }
}
