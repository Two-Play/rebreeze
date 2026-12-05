/*
    Own page "Your account": picture, name and type of the account
    (AccountsService), and the places for password, online accounts and
    passwords of apps.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

OwnPage {
    id: page
    area: "accounts"
    title: i18n("Your account")

    readonly property string ac: "org.freedesktop.Accounts"
    readonly property string userPath: Sys.call("system", ac, "/org/freedesktop/Accounts", ac, "FindUserByName", [Sys.run("id", ["-un"]).trim()]) || ""
    function user(name) {
        Sys.revision;
        return userPath === "" ? "" : Sys.prop("system", ac, userPath, ac + ".User", name);
    }
    readonly property string realName: user("RealName") || ""
    readonly property string iconFile: user("IconFile") || ""
    readonly property bool admin: Number(user("AccountType")) === 1

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: row.implicitHeight + Kirigami.Units.gridUnit * 1.6
        radius: Style.radius
        color: Style.card
        border.width: 1
        border.color: Style.cardBorder
        RowLayout {
            id: row
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 0.8
            spacing: Kirigami.Units.gridUnit
            Item {
                implicitWidth: Kirigami.Units.gridUnit * 4.5
                implicitHeight: implicitWidth
                Image {
                    id: avatar
                    anchors.fill: parent
                    source: page.iconFile !== "" && Sys.exists(page.iconFile) ? "file://" + page.iconFile : ""
                    sourceSize.width: 160
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                Rectangle { id: round; anchors.fill: parent; radius: width / 2; layer.enabled: true; visible: false }
                MultiEffect {
                    anchors.fill: parent
                    source: avatar
                    maskEnabled: true
                    maskSource: round
                    visible: avatar.status === Image.Ready
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: avatar.status !== Image.Ready
                    color: Qt.rgba(Style.accent.r, Style.accent.g, Style.accent.b, 0.22)
                    QQC2.Label {
                        anchors.centerIn: parent
                        text: (page.realName || Desktop.userName).charAt(0).toUpperCase()
                        color: Style.accent
                        font.pixelSize: parent.height * 0.42
                        font.weight: Font.DemiBold
                    }
                }
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Kirigami.Heading {
                    text: page.realName || Desktop.userName
                    level: 2
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: Desktop.userName
                    color: Style.subText
                }
                QQC2.Label {
                    text: page.admin ? i18n("Administrator") : i18n("Standard user")
                    color: Style.subText
                }
            }
        }
    }

    SectionLabel { text: i18n("Account settings") }
    SettingCard {
        iconName: "im-user"
        title: i18n("Name, picture and password")
        subtitle: i18n("Also other users of this PC")
        onClicked: page.moduleClicked("kcm_users")
    }
    SettingCard {
        visible: !!Catalog.module("kcm_kaccounts").id
        iconName: "cloud-upload"
        title: Catalog.module("kcm_kaccounts").name || ""
        subtitle: Catalog.module("kcm_kaccounts").description || ""
        onClicked: page.moduleClicked("kcm_kaccounts")
    }
    SettingCard {
        visible: !!Catalog.module("kcm_kwallet5").id
        iconName: "wallet-open"
        title: Catalog.module("kcm_kwallet5").name || ""
        subtitle: Catalog.module("kcm_kwallet5").description || ""
        onClicked: page.moduleClicked("kcm_kwallet5")
    }
    SettingCard {
        iconName: "system-lock-screen"
        title: i18n("Lock screen")
        subtitle: i18n("When the screen locks")
        onClicked: page.moduleClicked("@lockscreen")
    }
}
