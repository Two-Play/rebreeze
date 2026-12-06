/*
    Own page "Online accounts" (replaces KDE's "Online Accounts" module):
    accounts of web services (Nextcloud, Google, …) that apps such as the
    file manager or the calendar use. The contents need KDE's online
    accounts library (kaccounts-integration); without it the page says
    so instead of failing.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "accounts"
    title: i18n("Online accounts")

    // the account shown on its own level (see AppsOnlineAccountsView)
    readonly property var account: view.item ? view.item.account : null
    trail: account ? [account.title] : []
    function goToLevel(index) { if (index === 0 && view.item) view.item.account = null; }
    onAccountChanged: contentItem.contentY = 0

    QQC2.Label {
        visible: page.account === null
        text: i18n("Accounts of web services that apps on this computer may use, for example for files, contacts and calendars.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Loader {
        id: view
        objectName: "accountsView"
        Layout.fillWidth: true
        // only when the library is there: a missing import would break the page
        active: Sys.exists("/usr/lib64/qt6/qml/org/kde/kaccounts/qmldir") || Sys.exists("/usr/lib/qt6/qml/org/kde/kaccounts/qmldir")
                || Sys.exists("/usr/lib/x86_64-linux-gnu/qt6/qml/org/kde/kaccounts/qmldir")
        source: "AppsOnlineAccountsView.qml"
        Connections {
            target: view.item
            function onAccountOpened(account) { view.item.account = account; }
        }
    }
    Notice {
        visible: !view.active || view.status === Loader.Error
        type: "warning"
        text: i18n("Online accounts need KDE's online accounts library (kaccounts-integration), which is not installed.")
    }
}
