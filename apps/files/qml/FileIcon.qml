/*
    The picture of a file: its icon, or – for pictures, videos, documents –
    a preview that fades in over the icon once it is ready. Links get a
    small arrow, cut and hidden items are shown faded.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

Item {
    id: icon

    property string iconName
    property url url
    property var modified
    property bool canPreview: false
    property bool isLink: false
    property bool faded: false
    property int size: Kirigami.Units.iconSizes.small

    implicitWidth: size
    implicitHeight: size
    opacity: faded ? 0.5 : 1

    // small icons stay icons, like in the Explorer's details view
    readonly property bool wantPreview: canPreview && size >= 40 && url.toString() !== ""
    readonly property bool previewShown: preview.status === Image.Ready && preview.implicitWidth > 1

    Kirigami.Icon {
        anchors.centerIn: parent
        width: icon.size
        height: icon.size
        source: icon.iconName || "unknown"
        opacity: icon.previewShown ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Style.fast } }
    }

    Image {
        id: preview
        anchors.centerIn: parent
        width: icon.size
        height: icon.size
        visible: icon.wantPreview
        source: icon.wantPreview ? Look.thumb(icon.url, icon.modified) : ""
        sourceSize.width: icon.size * Screen.devicePixelRatio
        sourceSize.height: icon.size * Screen.devicePixelRatio
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        opacity: icon.previewShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
    }

    Kirigami.Icon {
        visible: icon.isLink
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: Math.max(10, Math.round(icon.size * 0.4))
        height: width
        source: "emblem-symbolic-link"
    }
}
