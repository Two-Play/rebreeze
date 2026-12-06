/*
    Own page "Language & region" (replaces KDE's "Region & Language" and
    "Spell Check" modules): the languages of Plasma and the apps in order
    of preference, the region and every format on its own (numbers, time,
    currency, units, paper size, addresses, names, phone numbers) with
    examples, the units for data sizes, and spell checking. Kept in
    plasma-localerc, kdeglobals and KDE/Sonnet.conf like in the KDE
    modules; languages and formats apply after logging in again.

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
    area: "time"
    title: i18n("Language & region")

    // "" = the page; a key of formats (LANG, LC_TIME, …) = choosing it;
    // "spelling" = spell checking
    property string level: ""
    trail: level === "" ? [] : level === "spelling" ? [i18n("Spell checking")] : [formatTitle(level)]
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property string rc: "plasma-localerc"
    readonly property var languages: Sys.languages()
    readonly property var regions: Sys.regions()
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read(rc, group, key, fallback);
    }
    // the region: plasma-localerc, else the system locale
    readonly property string region: {
        const v = String(get("Formats", "LANG", ""));
        return v !== "" ? v : (Qt.locale().name + ".UTF-8");
    }
    // the chosen languages in order
    readonly property var chosen: {
        const v = String(get("Translations", "LANGUAGE", ""));
        return v !== "" ? v.split(":").filter(l => l !== "") : [region.split(".")[0]];
    }
    property bool changed: false

    // [key, title, icon]
    readonly property var formats: [
        ["LC_NUMERIC", i18n("Numbers"), "format-number-percent"],
        ["LC_TIME", i18n("Date and time"), "clock"],
        ["LC_MONETARY", i18n("Currency"), "wallet-open"],
        ["LC_MEASUREMENT", i18n("Units of measurement"), "measure"],
        ["LC_PAPER", i18n("Paper size"), "document-print"],
        ["LC_ADDRESS", i18n("Addresses"), "mail-message"],
        ["LC_NAME", i18n("Names"), "im-user"],
        ["LC_TELEPHONE", i18n("Phone numbers"), "call-start"]
    ]
    function formatTitle(key) {
        if (key === "LANG") return i18n("Region");
        const f = formats.find(f => f[0] === key);
        return f ? f[1] : key;
    }
    // one format: its own locale, or "" for "like the region"
    function format(key) {
        return String(get("Formats", key, ""));
    }
    function setFormat(key, value) {
        if (value === "") Sys.reset(rc, "Formats", key);
        else Sys.write(rc, "Formats", key, value);
        page.changed = true;
    }
    function effective(key) {
        return key === "LANG" ? region : (format(key) || region);
    }
    function regionText(value) {
        const r = regions.find(r => r.value === value);
        return r ? r.text : value;
    }
    readonly property date sample: new Date(2026, 2, 14, 15, 30)
    // a short example of a format for a locale
    function example(key, locale) {
        const l = Qt.locale(locale.split(".")[0]);
        switch (key) {
        case "LANG": return l.toString(sample, Locale.ShortFormat) + "  ·  " + l.toString(1234567.89, "f", 2) + "  ·  " + Number(1234.5).toLocaleCurrencyString(l);
        case "LC_NUMERIC": return l.toString(1234567.89, "f", 2);
        case "LC_TIME": return l.toString(sample, Locale.LongFormat);
        case "LC_MONETARY": return Number(1234.5).toLocaleCurrencyString(l);
        case "LC_MEASUREMENT": return AppsLocale.examples(locale).measurement === "imperial" ? i18n("Imperial (feet, pounds)") : i18n("Metric (metres, kilograms)");
        case "LC_PAPER": return AppsLocale.examples(locale).paper;
        case "LC_ADDRESS": return AppsLocale.examples(locale).address.replace(/\n/g, ", ");
        case "LC_NAME": return AppsLocale.examples(locale).name;
        case "LC_TELEPHONE": return AppsLocale.examples(locale).phone;
        }
        return "";
    }
    function setLanguages(list) {
        // English stays as the last fallback for texts not translated yet
        Sys.write(rc, "Translations", "LANGUAGE", list.join(":"));
        page.changed = true;
    }
    function languageText(code) {
        const l = languages.find(l => l.value === code) || languages.find(l => l.value === code.split("_")[0]);
        return l ? l.text : code;
    }

    // ---- Language support ---------------------------------------------------
    // like KDE's module where the distribution has language packs: the
    // packages a chosen language or format needs are looked up through
    // PackageKit (a query only) and can be installed from here
    readonly property var supportLocales: {
        Sys.revision;
        const list = chosen.concat([region]);
        formats.forEach(f => { const v = format(f[0]); if (v !== "") list.push(v); });
        return list.filter((l, i) => list.indexOf(l) === i);
    }
    property var missingPacks: []
    property string packError: ""
    property bool packsInstalled: false
    readonly property var missingLocales: { AppsLocale.revision; return supportLocales.filter(l => l.indexOf("_") > 0 && !AppsLocale.localeInstalled(l)); }
    function checkPacks() {
        if (AppsLocale.packageKit) AppsLocale.findPacks(supportLocales);
    }
    onSupportLocalesChanged: packTimer.restart()
    Timer { id: packTimer; interval: 400; running: true; onTriggered: page.checkPacks() }
    Connections {
        target: AppsLocale
        function onPacksFound(locales, missing, error) {
            if (String(locales) !== String(page.supportLocales)) return;
            // a failed query (no network, no repositories) offers nothing
            page.missingPacks = missing;
        }
        function onInstallFinished(ok, error) {
            page.packError = ok ? "" : error;
            page.packsInstalled = ok;
            page.checkPacks();
        }
    }

    Notice {
        visible: page.changed
        text: i18n("Sign out and in again to see the change everywhere.")
    }
    Notice {
        objectName: "languagePacks"
        visible: page.missingPacks.length > 0 && !AppsLocale.installing
        type: "warning"
        text: i18n("Language support is not complete. Missing: %1", page.missingPacks.map(p => p.name).join(", "))
        actionText: i18n("Install")
        onAction: AppsLocale.installPacks(page.missingPacks.map(p => p.id))
    }
    Notice {
        visible: AppsLocale.installing
        text: i18n("Installing language support…")
    }
    Notice {
        visible: page.packsInstalled && !AppsLocale.installing && page.missingPacks.length === 0
        type: "positive"
        text: i18n("Language support installed. Sign out and in again to use it everywhere.")
    }
    Notice {
        visible: page.packError !== "" && !AppsLocale.installing
        type: "error"
        text: i18n("Language support could not be installed: %1", page.packError)
    }
    Notice {
        visible: !AppsLocale.packageKit && page.missingLocales.length > 0
        type: "warning"
        text: i18n("These formats are not installed on this system: %1", page.missingLocales.join(", "))
    }

    // ---- The page ----------------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        RowLayout {
            Layout.fillWidth: true
            SectionLabel { first: true; text: i18n("Languages"); Layout.fillWidth: true }
            QQC2.Button {
                text: i18n("Add languages…")
                icon.name: "list-add"
                flat: true
                onClicked: addLanguages.open()
            }
        }
        QQC2.Label {
            text: i18n("Apps use the first language they are translated into.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        AppsOrderList {
            objectName: "languages"
            items: page.chosen.map(c => ({ id: c, name: page.languageText(c), icon: "" }))
            firstLabel: i18n("Menus, windows and messages")
            removable: page.chosen.length > 1
            maskIcons: true
            onChanged: ids => page.setLanguages(ids)
        }
        Notice {
            readonly property int english: page.chosen.findIndex(c => c === "en" || c.startsWith("en_"))
            visible: english >= 0 && english < page.chosen.length - 1
            type: "warning"
            text: i18n("Languages below English are not used by some apps. To use English, remove the other languages.")
        }

        SectionLabel { text: i18n("Region and formats") }
        SettingCard {
            iconName: "flag"
            title: i18n("Region")
            subtitle: page.regionText(page.region) + "  ·  " + page.example("LANG", page.region)
            onClicked: page.level = "LANG"
        }
        Repeater {
            model: page.formats
            delegate: SettingCard {
                required property var modelData
                iconName: modelData[2]
                title: modelData[1]
                subtitle: { Sys.revision; return (page.format(modelData[0]) === "" ? i18n("Like the region") : page.regionText(page.format(modelData[0]))) + "  ·  " + page.example(modelData[0], page.effective(modelData[0])); }
                onClicked: page.level = modelData[0]
            }
        }
        ComboCard {
            iconName: "drive-harddisk"
            title: i18n("Data sizes")
            subtitle: i18n("How file and storage sizes are written")
            model: [
                { value: 0, text: i18n("1.5 KiB (1024 bytes)") },
                { value: 1, text: i18n("1.5 KB (1024 bytes)") },
                { value: 2, text: i18n("1.5 kB (1000 bytes)") }
            ]
            value: { Sys.revision; return Number(Sys.read("kdeglobals", "Locale", "BinaryUnitDialect", 0)); }
            comboWidth: Kirigami.Units.gridUnit * 12
            onActivated: v => { if (v === 0) Sys.reset("kdeglobals", "Locale", "BinaryUnitDialect"); else Sys.write("kdeglobals", "Locale", "BinaryUnitDialect", v); }
        }

        SectionLabel { text: i18n("Spell checking") }
        SettingCard {
            iconName: "tools-check-spelling"
            title: i18n("Spell checking")
            subtitle: i18n("Dictionary, checking while typing, ignored words")
            onClicked: page.level = "spelling"
        }
    }

    // ---- Choosing a format -----------------------------------------------
    ColumnLayout {
        visible: page.level !== "" && page.level !== "spelling"
        spacing: 4
        Layout.fillWidth: true
        Card {
            visible: page.level !== "" && page.level !== "spelling"
            QQC2.Label { text: i18n("Example"); color: Style.subText }
            QQC2.Label {
                text: page.level !== "" && page.level !== "spelling" ? page.example(page.level, page.effective(page.level)) : ""
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
        QQC2.TextField {
            id: regionSearch
            Layout.fillWidth: true
            placeholderText: i18n("Search for a country or language")
            Accessible.name: placeholderText
        }
        SettingCard {
            visible: page.level !== "LANG"
            iconName: page.format(page.level) === "" ? "checkmark" : ""
            title: i18n("Like the region")
            subtitle: page.regionText(page.region)
            chevron: false
            onClicked: page.setFormat(page.level, "")
        }
        Repeater {
            model: {
                if (page.level === "" || page.level === "spelling") return [];
                const q = regionSearch.text.trim().toLowerCase();
                return page.regions.filter(r => q === "" || r.text.toLowerCase().indexOf(q) >= 0 || r.value.toLowerCase().indexOf(q) >= 0);
            }
            delegate: SettingCard {
                required property var modelData
                readonly property bool isCurrent: page.level === "LANG" ? page.region === modelData.value : page.format(page.level) === modelData.value
                iconName: isCurrent ? "checkmark" : ""
                title: modelData.text
                subtitle: modelData.value.split(".")[0]
                chevron: false
                onClicked: {
                    if (page.level === "LANG") { Sys.write(page.rc, "Formats", "LANG", modelData.value); page.changed = true; }
                    else page.setFormat(page.level, modelData.value);
                }
            }
        }
    }

    // ---- Spell checking ----------------------------------------------------
    AppsSpelling {
        visible: page.level === "spelling"
        region: page.region
        language: page.chosen[0] || ""
    }

    FormDialog {
        id: addLanguages
        title: i18n("Add languages")
        acceptText: i18n("Add")
        property var picked: []
        acceptEnabled: picked.length > 0
        onAboutToShow: { picked = []; langSearch.text = ""; }
        onAccepted: page.setLanguages(page.chosen.concat(picked))
        QQC2.TextField {
            id: langSearch
            Layout.fillWidth: true
            placeholderText: i18n("Search")
            Accessible.name: placeholderText
        }
        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 16
            ListView {
                clip: true
                model: {
                    const q = langSearch.text.trim().toLowerCase();
                    return page.languages.filter(l => page.chosen.indexOf(l.value) < 0 && (q === "" || l.text.toLowerCase().indexOf(q) >= 0 || l.value.toLowerCase().indexOf(q) >= 0));
                }
                delegate: QQC2.CheckDelegate {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.text
                    checked: addLanguages.picked.indexOf(modelData.value) >= 0
                    onToggled: addLanguages.picked = checked ? addLanguages.picked.concat([modelData.value]) : addLanguages.picked.filter(p => p !== modelData.value)
                }
            }
        }
    }
}
