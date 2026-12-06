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
import ReBreeze.Ui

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

    component SplashTile: PreviewTile {
        implicitHeight: Kirigami.Units.gridUnit * 8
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
            delegate: SplashTile {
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
        SplashTile {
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
