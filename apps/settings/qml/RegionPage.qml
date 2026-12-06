/*
    Own page "Language & region": the language of Plasma and the apps,
    the region (how dates, numbers and money are written) with single
    formats that differ from it, and spell checking. Kept in
    plasma-localerc and KDE/Sonnet.conf like in the KDE modules; the
    language and formats apply after signing in again.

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

    readonly property string rc: "plasma-localerc"
    readonly property var languages: Sys.languages()
    readonly property var regions: Sys.regions()
    readonly property var dictionaries: Sys.dictionaries()
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read(rc, group, key, fallback);
    }
    // the region: plasma-localerc, else the system locale
    readonly property string region: {
        const v = String(get("Formats", "LANG", ""));
        return v !== "" ? v : (Qt.locale().name + ".UTF-8");
    }
    readonly property string language: {
        const v = String(get("Translations", "LANGUAGE", ""));
        return v !== "" ? v.split(":")[0] : region.split(".")[0];
    }
    property bool changed: false
    // one format: its own locale, or "" for "like the region"
    function format(key) {
        return String(get("Formats", key, ""));
    }
    function setFormat(key, value) {
        if (value === "") Sys.reset(rc, "Formats", key);
        else Sys.write(rc, "Formats", key, value);
        page.changed = true;
    }
    function localeOf(key) {
        const v = format(key) || region;
        return Qt.locale(v.split(".")[0]);
    }
    readonly property date sample: new Date(2026, 2, 14, 15, 30)

    readonly property var formatModel: [{ value: "", text: i18n("Like the region") }].concat(regions)

    QQC2.Label {
        visible: page.changed
        Layout.fillWidth: true
        text: i18n("Sign out and in again to see the change everywhere.")
        color: Style.accent
        wrapMode: Text.Wrap
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    // ---- Language ------------------------------------------------------
    SectionLabel { first: true; text: i18n("Language") }
    ComboCard {
        iconName: "globe"
        title: i18n("Display language")
        subtitle: i18n("Menus, windows and messages")
        model: page.languages
        value: page.languages.some(l => l.value === page.language) ? page.language : page.language.split("_")[0]
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => {
            // English stays as the fallback for texts not translated yet
            Sys.write(page.rc, "Translations", "LANGUAGE", v.startsWith("en") ? v : v + ":en_US");
            page.changed = true;
        }
    }

    // ---- Region --------------------------------------------------------
    SectionLabel { text: i18n("Region") }
    ComboCard {
        iconName: "flag"
        title: i18n("Region")
        subtitle: Qt.locale(page.region.split(".")[0]).toString(page.sample, Locale.ShortFormat) + "  ·  "
                  + Qt.locale(page.region.split(".")[0]).toString(1234567.89, "f", 2)
        model: page.regions
        value: page.region
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => { Sys.write(page.rc, "Formats", "LANG", v); page.changed = true; }
    }
    ComboCard {
        iconName: "clock"
        title: i18n("Date and time")
        subtitle: page.localeOf("LC_TIME").toString(page.sample, Locale.LongFormat)
        model: page.formatModel
        value: page.format("LC_TIME")
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.setFormat("LC_TIME", v)
    }
    ComboCard {
        iconName: "format-number-percent"
        title: i18n("Numbers")
        subtitle: page.localeOf("LC_NUMERIC").toString(1234567.89, "f", 2)
        model: page.formatModel
        value: page.format("LC_NUMERIC")
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.setFormat("LC_NUMERIC", v)
    }
    ComboCard {
        iconName: "wallet-open"
        title: i18n("Currency")
        subtitle: Number(1234.5).toLocaleCurrencyString(page.localeOf("LC_MONETARY"))
        model: page.formatModel
        value: page.format("LC_MONETARY")
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.setFormat("LC_MONETARY", v)
    }
    ComboCard {
        iconName: "measure"
        title: i18n("Units")
        subtitle: page.localeOf("LC_MEASUREMENT").measurementSystem === Locale.MetricSystem ? i18n("Metric (metres, kilograms)") : i18n("Imperial (feet, pounds)")
        model: page.formatModel
        value: page.format("LC_MEASUREMENT")
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => page.setFormat("LC_MEASUREMENT", v)
    }

    // ---- Spell checking ------------------------------------------------
    SectionLabel { text: i18n("Spell checking") }
    ComboCard {
        iconName: "tools-check-spelling"
        title: i18n("Dictionary")
        subtitle: page.dictionaries.length === 0 ? i18n("No dictionary installed") : i18n("Used when the language is not detected")
        enabled: page.dictionaries.length > 0
        model: page.dictionaries
        value: {
            Sys.revision;
            const set = String(Sys.read("KDE/Sonnet.conf", "General", "defaultLanguage", ""));
            if (set !== "") return set;
            // Sonnet's own choice: the region, else the language
            const region = page.region.split(".")[0];
            const d = page.dictionaries.find(d => d.value === region) || page.dictionaries.find(d => d.value.split("_")[0] === page.language.split("_")[0]);
            return d ? d.value : "";
        }
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => Sys.write("KDE/Sonnet.conf", "General", "defaultLanguage", v)
    }
    SwitchCard {
        iconName: "globe"
        title: i18n("Detect the language")
        subtitle: i18n("Choose the dictionary by the text you type")
        isOn: { Sys.revision; return Sys.read("KDE/Sonnet.conf", "General", "autodetect", true) === true; }
        onSwitched: on => Sys.write("KDE/Sonnet.conf", "General", "autodetect", on)
    }
    SwitchCard {
        iconName: "tools-check-spelling"
        title: i18n("Check spelling while typing")
        subtitle: i18n("Underline unknown words in text fields")
        isOn: { Sys.revision; return Sys.read("KDE/Sonnet.conf", "General", "checkerEnabledByDefault", false) === true; }
        onSwitched: on => Sys.write("KDE/Sonnet.conf", "General", "checkerEnabledByDefault", on)
    }
    SwitchCard {
        iconName: "format-text-uppercase"
        title: i18n("Skip words in capitals")
        isOn: { Sys.revision; return Sys.read("KDE/Sonnet.conf", "General", "skipUppercase", true) === true; }
        onSwitched: on => Sys.write("KDE/Sonnet.conf", "General", "skipUppercase", on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All language settings")
        subtitle: i18n("Several languages in order, paper size, addresses and the complete KDE module")
        onClicked: page.moduleClicked("kcm_regionandlang")
    }
    SettingCard {
        iconName: "tools-check-spelling"
        title: i18n("All spell check settings")
        subtitle: i18n("Own words, ignored words and the complete KDE module")
        onClicked: page.moduleClicked("kcm_spellchecking")
    }
}
