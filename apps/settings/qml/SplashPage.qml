/*
    Own page "Start screen": the screen shown while Plasma starts after
    signing in, as a grid of previews, or none. Kept in ksplashrc like in
    the KDE module; a test shows it in a window for a few seconds.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Start screen")

    readonly property var themes: Sys.lookAndFeels().filter(t => t.hasSplash)
    readonly property string current: {
        Sys.revision;
        const engine = String(Sys.read("ksplashrc", "KSplash", "Engine", "KSplashQML"));
        return engine === "none" ? "None" : String(Sys.read("ksplashrc", "KSplash", "Theme", "org.kde.breeze.desktop"));
    }
    function choose(id) {
        Sys.write("ksplashrc", "KSplash", "Theme", id);
        Sys.write("ksplashrc", "KSplash", "Engine", id === "None" ? "none" : "KSplashQML");
    }

    component Tile: QQC2.AbstractButton {
        id: tile
        property string name
        property bool current
        default property alias preview: previewHost.data
        hoverEnabled: true
        activeFocusOnTab: true
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: Kirigami.Units.gridUnit * 8
        Accessible.name: name
        background: Rectangle {
            radius: Style.radius
            color: tile.hovered && !tile.current ? Style.cardHover : Style.card
            border.width: tile.current || tile.visualFocus ? 2 : 1
            border.color: tile.current || tile.visualFocus ? Style.accent : Style.cardBorder
        }
        contentItem: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Item {
                id: previewHost
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: Kirigami.Units.smallSpacing * 2
                Layout.bottomMargin: 0
            }
            QQC2.Label {
                text: tile.name
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                color: tile.current ? Style.accent : Style.text
                Layout.fillWidth: true
                Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
            }
        }
    }

    QQC2.Label {
        text: i18n("Shown while the desktop starts after you sign in.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    GridLayout {
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: page.themes
            delegate: Tile {
                required property var modelData
                name: modelData.name
                current: modelData.id === page.current
                onClicked: page.choose(modelData.id)
                Image {
                    anchors.fill: parent
                    source: modelData.splashPreview ? "file://" + modelData.splashPreview : (modelData.preview ? "file://" + modelData.preview : "")
                    sourceSize.width: 360
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
            }
        }
        Tile {
            name: i18n("None")
            current: page.current === "None"
            onClicked: page.choose("None")
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.large
                height: width
                source: "edit-none"
                color: Style.subText
                isMask: true
            }
        }
    }
    SettingCard {
        Layout.topMargin: Kirigami.Units.largeSpacing
        enabled: page.current !== "None"
        iconName: "media-playback-start"
        title: i18n("Try the start screen")
        subtitle: i18n("Shows it in a window for a few seconds")
        onClicked: Sys.start("ksplashqml", ["--test", "--window", page.current])
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Download new start screens in the complete KDE module")
        onClicked: page.moduleClicked("kcm_splashscreen")
    }
}
