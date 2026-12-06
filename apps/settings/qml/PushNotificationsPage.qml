/*
    Own page "Push notifications": everything of the KDE module "Push
    Notifications" (kcm_push_notifications, KUnifiedPush). Whether the
    push service runs and is connected, which push server it uses (Ntfy,
    Gotify, NextPush, Mozilla WebPush) with its address and sign-in, and
    the apps registered for push messages, the self test and the
    Nextcloud sign-in for NextPush (PrivPush). Talks to the KDE push service
    over D-Bus like the module; while the service does not run, its
    settings file is read and written directly.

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
    area: "privacy"
    title: i18n("Push notifications")

    // "" = the page; "server" = the push server and its sign-in
    property string level: ""
    trail: level !== "" ? [i18n("Push server")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: { contentItem.contentY = 0; if (level === "server") form.load(); }

    readonly property bool hasDistributor: { PrivTools.revision; return PrivTools.pushHasDistributor(); }
    readonly property bool hasKde: { PrivTools.revision; return PrivTools.pushHasKdeDistributor(); }
    readonly property int status: { PrivTools.revision; return PrivTools.pushStatus(); }
    readonly property string error: { PrivTools.revision; return PrivTools.pushError(); }
    readonly property string providerId: { PrivTools.revision; return PrivTools.pushProviderId() || "Ntfy"; }
    readonly property var clients: { PrivTools.revision; return PrivTools.pushClients(); }
    readonly property var providers: [
        { value: "Ntfy", text: "Ntfy" },
        { value: "Gotify", text: "Gotify" },
        { value: "NextPush", text: i18n("NextPush (Nextcloud)") },
        { value: "Autopush", text: i18n("Mozilla WebPush") }
    ]
    function providerName(id) {
        const p = providers.find(p => p.value === id);
        return p ? p.text : id;
    }
    // the state in words: [title, explanation, type of notice]
    readonly property var stateText: {
        if (!hasDistributor) return [i18n("Not running"), i18n("The push service does not run, so apps get no push messages. Settings made here apply when it starts."), "warning"];
        if (!hasKde) return [i18n("Another push service"), i18n("A push service of another provider runs. Push messages work, but it is set up in its own app."), "info"];
        switch (status) {
        case 1: return [i18n("Idle"), i18n("No app uses push messages at the moment."), "info"];
        case 2: return [i18n("Online"), i18n("Connected to the push server and working."), "positive"];
        case 3: return [i18n("Offline"), error !== "" ? i18n("The push server cannot be reached (%1).", error) : i18n("The push server cannot be reached."), "error"];
        case 4: return [i18n("Offline"), error !== "" ? i18n("Signing in at the push server failed (%1).", error) : i18n("Signing in at the push server failed."), "error"];
        case 5: return [i18n("Not set up"), i18n("Choose a push server to receive push messages."), "warning"];
        }
        return [i18n("Starting"), "", "info"];
    }
    Timer { interval: 3000; repeat: true; running: page.visible && page.hasKde; onTriggered: PrivTools.touch() }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Some apps, like chat apps, get messages from their servers through a push service, so they need not stay open or check on their own.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Notice {
            objectName: "pushState"
            type: page.stateText[2]
            text: page.stateText[1] !== "" ? page.stateText[0] + " – " + page.stateText[1] : page.stateText[0]
            actionText: !page.hasDistributor && Sys.hasProgram("kunifiedpush-distributor") ? i18n("Start") : ""
            onAction: { Sys.start("kunifiedpush-distributor"); startLater.restart(); }
            Timer { id: startLater; interval: 2000; onTriggered: PrivTools.touch() }
        }
        SettingCard {
            enabled: page.hasKde || !page.hasDistributor
            iconName: "network-server"
            title: i18n("Push server")
            subtitle: page.providerName(page.providerId)
            onClicked: page.level = "server"
        }

        SettingCard {
            visible: page.hasKde
            iconName: "dialog-messages"
            title: i18n("Test push messages")
            subtitle: [i18n("Sends a message to this computer through the push server"), i18n("Registering with the push service…"),
                       i18n("Sending a push message…"), i18n("Waiting for the push message…"), i18n("Push messages work."),
                       PrivPush.testError !== "" ? i18n("The test failed: %1", PrivPush.testError) : i18n("The test failed.")][PrivPush.testState]
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    visible: PrivPush.testState === 4 || PrivPush.testState === 5
                    source: PrivPush.testState === 4 ? "dialog-positive-symbolic" : "dialog-error-symbolic"
                    color: PrivPush.testState === 4 ? Style.positive : Style.negative
                    isMask: true
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.BusyIndicator {
                    visible: PrivPush.testState >= 1 && PrivPush.testState <= 3
                    running: visible
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                }
                QQC2.Button {
                    objectName: "pushTest"
                    text: i18n("Test")
                    enabled: PrivPush.testState === 0 || PrivPush.testState >= 4
                    onClicked: PrivPush.startTest()
                }
            }
        }

        SectionLabel { text: i18n("Apps") }
        QQC2.Label {
            visible: page.clients.length === 0
            text: i18n("No app has asked for push messages.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.clients
            delegate: SettingCard {
                id: clientRow
                required property var modelData
                readonly property var info: Sys.appInfo(modelData.service)
                iconName: info && info.icon ? info.icon : "application-x-executable"
                maskIcon: false
                title: info && info.name ? info.name : modelData.service
                subtitle: modelData.description
                chevron: false
                QQC2.Button {
                    visible: page.hasKde
                    text: i18n("Remove")
                    icon.name: "list-remove"
                    onClicked: { removeDialog.client = modelData; removeDialog.appName = clientRow.title; removeDialog.open(); }
                }
            }
        }
    }

    // ---- Level: push server ---------------------------------------------
    ColumnLayout {
        id: form
        visible: page.level === "server"
        spacing: 4
        Layout.fillWidth: true

        property string provider: "Ntfy"
        property var config: ({})
        function load() {
            provider = page.providerId;
            config = PrivTools.pushProviderConfig(provider);
        }
        function value(key) { return config[key] === undefined ? "" : String(config[key]); }
        function setValue(key, v) {
            const c = Object.assign({}, config);
            c[key] = v;
            config = c;
        }
        // a different server type starts from what is stored for it
        function choose(id) {
            provider = id;
            config = PrivTools.pushProviderConfig(id);
        }

        ComboCard {
            iconName: "network-server"
            title: i18n("Server type")
            model: page.providers
            value: form.provider
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => form.choose(v)
        }
        TextCard {
            iconName: "link"
            title: i18n("Server address")
            placeholder: "https://"
            text: form.value("Url")
            fieldWidth: Kirigami.Units.gridUnit * 16
            onAccepted: t => form.setValue("Url", t.trim())
        }
        Notice {
            visible: form.provider === "Ntfy" && form.value("Url").startsWith("https://ntfy.sh")
            type: "warning"
            text: i18n("ntfy.sh limits how many messages an app may get. Apps with many users, like public Matrix or Mastodon servers, will not work with it.")
        }
        // Gotify
        TextCard {
            visible: form.provider === "Gotify"
            iconName: "dialog-password"
            title: i18n("Client token")
            text: form.value("ClientToken")
            password: true
            onAccepted: t => form.setValue("ClientToken", t)
        }
        // NextPush: sign in in the browser (Nextcloud login flow), which
        // gives a user name and an app password; both can also be typed
        SettingCard {
            visible: form.provider === "NextPush"
            iconName: "internet-services"
            title: i18n("Sign in to Nextcloud")
            subtitle: PrivPush.signingIn ? i18n("Waiting for the sign-in in the browser…")
                    : PrivPush.signInError !== "" ? PrivPush.signInError
                    : form.value("Username") !== "" ? i18n("Signed in as %1", form.value("Username"))
                    : i18n("Opens the browser to allow the access")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.BusyIndicator {
                    visible: PrivPush.signingIn
                    running: visible
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                }
                QQC2.Button {
                    objectName: "nextcloudSignIn"
                    text: PrivPush.signingIn ? i18n("Cancel") : i18n("Sign in…")
                    enabled: PrivPush.signingIn || form.value("Url") !== ""
                    onClicked: PrivPush.signingIn ? PrivPush.cancelSignIn() : PrivPush.nextcloudSignIn(form.value("Url"))
                }
            }
            Connections {
                target: PrivPush
                function onNextcloudAuthenticated(loginName, appPassword) {
                    form.setValue("Username", loginName);
                    form.setValue("AppPassword", appPassword);
                }
            }
        }
        TextCard {
            visible: form.provider === "NextPush"
            iconName: "user"
            title: i18n("User name")
            text: form.value("Username")
            onAccepted: t => form.setValue("Username", t.trim())
        }
        TextCard {
            visible: form.provider === "NextPush"
            iconName: "dialog-password"
            title: i18n("App password")
            subtitle: i18n("Made in Nextcloud under Security")
            text: form.value("AppPassword")
            password: true
            onAccepted: t => form.setValue("AppPassword", t)
        }
        // Ntfy
        ComboCard {
            visible: form.provider === "Ntfy"
            iconName: "dialog-password"
            title: i18n("Sign in with")
            model: [
                { value: "None", text: i18n("Nothing") },
                { value: "Basic", text: i18n("User name and password") },
                { value: "Bearer", text: i18n("Access token") }
            ]
            value: form.value("AuthMethod") || "None"
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => form.setValue("AuthMethod", v)
        }
        TextCard {
            visible: form.provider === "Ntfy" && form.value("AuthMethod") === "Basic"
            iconName: "user"
            title: i18n("User name")
            text: form.value("Username")
            onAccepted: t => form.setValue("Username", t.trim())
        }
        TextCard {
            visible: form.provider === "Ntfy" && (form.value("AuthMethod") === "Basic" || form.value("AuthMethod") === "Bearer")
            iconName: "dialog-password"
            title: form.value("AuthMethod") === "Bearer" ? i18n("Access token") : i18n("Password")
            text: form.value("Secret")
            password: true
            onAccepted: t => form.setValue("Secret", t)
        }
        RowLayout {
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.alignment: Qt.AlignRight
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                text: i18n("Cancel")
                onClicked: page.level = ""
            }
            AccentButton {
                objectName: "pushApply"
                text: i18n("Use this server")
                icon.name: "dialog-ok-apply"
                enabled: form.value("Url") !== ""
                onClicked: {
                    PrivTools.setPushProvider(form.provider, form.config);
                    page.level = "";
                }
            }
        }
    }

    FormDialog {
        id: removeDialog
        property var client: ({})
        property string appName: ""
        title: i18n("Remove app?")
        acceptText: i18n("Remove")
        destructive: true
        onAccepted: PrivTools.pushUnregister(client.token)
        QQC2.Label {
            text: i18n("%1 gets no more push messages until it registers again.", removeDialog.appName)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
