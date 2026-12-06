/*
    A "Get new …" card: opens KDE's download window (the app
    knewstuff-dialog6, not a settings module) for one kind of add-on,
    given by its .knsrc file. When the window is closed, LookThemes'
    revision goes up and finished() is sent, so lists can read again.

    LookGetNew { knsrc: "icons.knsrc"; title: i18n("Get new icon themes"); onFinished: … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Settings
import ReBreeze.Ui

SettingCard {
    id: root

    property string knsrc
    signal finished()

    objectName: "getNew_" + knsrc
    visible: LookThemes.canGetNew()
    iconName: "get-hot-new-stuff"
    title: i18n("Get new …")
    subtitle: i18n("Download more from the KDE Store")
    onClicked: LookThemes.getNew(knsrc)

    Connections {
        target: LookThemes
        function onGetNewFinished(file) {
            if (file === root.knsrc) {
                Sys.touch();
                root.finished();
            }
        }
    }
}
