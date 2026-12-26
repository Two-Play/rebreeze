/*
    A warning when other users are signed in on this computer. Uses a
    private module of Plasma: loaded with a Loader, simply missing if it
    does not load.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.plasma.private.sessions

Text {
    readonly property int count: others.count
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: "#e3e4e8"
    font.pixelSize: 14
    text: i18ndp("rebreeze-lockscreen",
                 "%1 other user is signed in. If the computer is shut down or restarted, that user may lose work.",
                 "%1 other users are signed in. If the computer is shut down or restarted, they may lose work.", count)
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    SessionsModel {
        id: others
        includeUnusedSessions: false
        includeOwnSession: false
    }
}
