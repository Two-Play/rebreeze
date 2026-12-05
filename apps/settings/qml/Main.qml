/*
    Main window: navigation on the left, the page on the right on a
    slightly darker, rounded surface (like the Windows 11 settings).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 40
    minimumHeight: Kirigami.Units.gridUnit * 25
    visible: true
    title: moduleId !== "" ? (Catalog.module(moduleId).name + " – " + i18n("Settings")) : i18n("Settings")
    color: Style.window

    property string category: "appearance"
    property string moduleId: ""
    property string query: ""
    // own page that replaces KDE modules ("" = none)
    property string ownPage: ""
    property string ownArg: ""
    // KDE modules with an own page: module → [page, argument]
    readonly property var ownPages: ({
        "kcm_mouse": ["mouse", "mouse"],
        "kcm_touchpad": ["mouse", "touchpad"],
        "kcm_pulseaudio": ["sound", ""],
        "kcm_gamecontroller": ["controller", ""]
    })
    // navigation that waits for the "unsaved changes" question
    property var pending: null

    readonly property string pageKey: query !== "" ? "search"
        : ownPage !== "" ? "own:" + ownPage + ":" + ownArg
        : moduleId !== "" ? "module:" + moduleId : "category:" + category

    function navigate(fn) {
        const item = pageLoader.item;
        if (item && item.dirty) {
            pending = fn;
            unsaved.open();
            return;
        }
        fn();
    }
    function openCategory(id) {
        navigate(() => {
            sidebar.searchField.text = "";
            query = "";
            moduleId = "";
            ownPage = "";
            category = id;
            Desktop.refresh();
        });
    }
    // full: always the KDE module, even if there is an own page
    function openModule(id, full) {
        const m = Catalog.module(id);
        if (!m.id) return;
        const own = full ? undefined : ownPages[id];
        if (own) {
            navigate(() => {
                sidebar.searchField.text = "";
                query = "";
                moduleId = "";
                category = m.category;
                ownArg = own[1];
                ownPage = own[0];
            });
            return;
        }
        if (!m.qml) {
            ModuleHost.openExternal(id);
            return;
        }
        navigate(() => {
            sidebar.searchField.text = "";
            query = "";
            category = m.category;
            ownPage = "";
            moduleId = id;
        });
    }

    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: sidebar.searchField.forceActiveFocus()
    }
    Shortcut {
        sequences: [StandardKey.Back]
        enabled: win.moduleId !== "" || win.ownPage !== ""
        onActivated: win.openCategory(win.category)
    }

    Component.onCompleted: {
        // a module (kcm_mouse) or a category (network) can be given at start
        if (startModule === "") return;
        if (Catalog.module(startModule).id) openModule(startModule);
        else if (Catalog.category(startModule).id) openCategory(startModule);
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            current: win.query === "" ? win.category : ""
            Layout.preferredWidth: Kirigami.Units.gridUnit * 15
            Layout.maximumWidth: Kirigami.Units.gridUnit * 15
            Layout.fillWidth: false
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            onCategoryClicked: id => win.openCategory(id)
            onSearchChanged: text => win.navigate(() => { win.query = text.trim(); })
        }

        // content surface, rounded towards the window like Windows 11
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            color: Style.content
            radius: Style.radius * 2
            border.color: Style.cardBorder
            // only the top-left corner shows rounded: extend past the edges
            Layout.rightMargin: -radius
            Layout.bottomMargin: -radius

            Loader {
                id: pageLoader
                anchors.fill: parent
                anchors.rightMargin: parent.radius
                anchors.bottomMargin: parent.radius
                clip: true

                property string key: win.pageKey
                onKeyChanged: Qt.callLater(reload)
                Component.onCompleted: reload()

                property string loadedKey: ""
                function reload() {
                    if (loadedKey === key) return;
                    loadedKey = key;
                    sourceComponent = undefined;
                    if (win.query !== "") sourceComponent = searchPage;
                    else if (win.ownPage === "mouse") sourceComponent = mousePage;
                    else if (win.ownPage === "sound") sourceComponent = soundPage;
                    else if (win.ownPage === "controller") sourceComponent = controllerPage;
                    else if (win.moduleId !== "") sourceComponent = modulePage;
                    else if (win.category === "appearance") sourceComponent = personalizationPage;
                    else sourceComponent = categoryPage;
                }
            }
        }
    }

    Component {
        id: categoryPage
        CategoryPage {
            categoryId: win.category
            onModuleClicked: id => win.openModule(id)
        }
    }
    Component {
        id: personalizationPage
        PersonalizationPage {
            onModuleClicked: id => win.openModule(id)
        }
    }
    Component {
        id: searchPage
        SearchPage {
            query: win.query
            onModuleClicked: id => win.openModule(id)
        }
    }
    Component {
        id: mousePage
        MousePage {
            kind: win.ownArg
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: soundPage
        SoundPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: controllerPage
        ControllerPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: modulePage
        ModulePage {
            moduleId: win.moduleId
            onCategoryClicked: id => win.openCategory(id)
        }
    }

    // ---- Leaving a page with unsaved changes ----------------------------
    QQC2.Dialog {
        id: unsaved
        anchors.centerIn: parent
        modal: true
        title: i18n("Apply the changes?")
        QQC2.Label {
            text: i18n("The settings on this page were changed but not applied yet.")
            wrapMode: Text.WordWrap
            width: Kirigami.Units.gridUnit * 20
        }
        footer: QQC2.DialogButtonBox {
            QQC2.Button {
                text: i18n("Apply")
                icon.name: "dialog-ok-apply"
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole
            }
            QQC2.Button {
                text: i18n("Discard")
                icon.name: "edit-delete-remove"
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.DestructiveRole
                onClicked: unsaved.finish(false)
            }
            QQC2.Button {
                text: i18n("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
        }
        onAccepted: finish(true)
        onRejected: {
            // search text that triggered this goes back
            win.pending = null;
            sidebar.searchField.text = win.query;
        }
        function finish(apply) {
            if (apply) ModuleHost.save();
            else ModuleHost.reload();
            const fn = win.pending;
            win.pending = null;
            close();
            if (fn) fn();
        }
    }
}
