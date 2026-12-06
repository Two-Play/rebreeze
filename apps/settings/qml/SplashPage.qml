/*
    Own page "Start screen": the screen shown while Plasma starts after
    signing in, as a grid of previews, or none. Kept in ksplashrc like in
    the KDE module; a test shows it in a window for a few seconds. Start
    screens come with global themes: one can be installed from a file and
    the ones installed for this user removed (with kpackagetool6).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Start screen")

    readonly property var themes: { Sys.revision; return Sys.lookAndFeels().filter(t => t.hasSplash); }
    readonly property string userDir: Sys.homePath() + "/.local/share/plasma/look-and-feel/"
    function isLocal(id) { Sys.revision; return Sys.exists(userDir + id + "/metadata.json"); }
    property string message: ""
    function install(file) {
        const before = Sys.lookAndFeels().length;
        let out = Sys.run("kpackagetool6", ["--type", "Plasma/LookAndFeel", "--install", file]);
        // nothing new: the theme is already there, upgrade it instead
        if (Sys.lookAndFeels().length === before)
            out = Sys.run("kpackagetool6", ["--type", "Plasma/LookAndFeel", "--upgrade", file]);
        page.message = out.trim() !== "" ? out.trim() : i18n("Done.");
        Sys.touch();
    }
    function remove(id) {
        if (page.current === id) choose("org.kde.breeze.desktop");
        page.message = Sys.run("kpackagetool6", ["--type", "Plasma/LookAndFeel", "--remove", id]).trim();
        Sys.touch();
    }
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
                QQC2.ToolButton {
                    z: 2
                    anchors.top: parent.top
                    anchors.right: parent.right
                    visible: page.isLocal(modelData.id)
                    icon.name: "edit-delete"
                    onClicked: { removeDialog.theme = modelData; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: i18n("Remove %1", modelData.name)
                }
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

    LookGetNew {
        knsrc: "ksplash.knsrc"
        title: i18n("Get new start screens")
    }
    SettingCard {
        iconName: "document-import"
        title: i18n("Install from a file")
        subtitle: i18n("A global theme with a start screen (.tar.gz, .zip …)")
        chevron: false
        QQC2.Button {
            text: i18n("Browse…")
            onClicked: picker.open()
        }
    }
    Notice {
        visible: page.message !== ""
        Layout.fillWidth: true
        text: page.message
    }
    FileDialog {
        id: picker
        title: i18n("Install from a file")
        currentFolder: "file://" + Sys.homePath()
        nameFilters: [i18n("Theme packages (*.tar.gz *.tar.xz *.tar.bz2 *.tgz *.zip *.plasmoid)")]
        onAccepted: page.install(String(selectedFile).replace(/^file:\/\//, ""))
    }
    FormDialog {
        id: removeDialog
        property var theme: null
        title: theme ? i18n("Remove “%1”?", theme.name) : ""
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: page.remove(theme.id)
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18n("The start screen comes with a global theme of the same name. The whole theme is removed, with its colours, layout and lock screen.")
        }
    }
}
