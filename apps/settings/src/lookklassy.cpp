// SPDX-License-Identifier: GPL-2.0-or-later
#include "lookklassy.h"
#include "lookthemes.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>
#include <QCollator>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QUrl>

using namespace Qt::Literals::StringLiterals;

REBREEZE_SINGLETON(LookKlassy)

namespace
{
const QString presetsFile = u"klassy/windecopresetsrc"_s;
const QString mainFile = u"klassy/klassyrc"_s;
const QString fileGroup = u"Klassy Window Decoration Preset File"_s;
const QStringList kwinKeys = {u"KwinBorderSize"_s, u"KwinButtonsOnLeft"_s, u"KwinButtonsOnRight"_s};

// a config file, read anew (the page writes them too)
KSharedConfig::Ptr open(const QString &file)
{
    KSharedConfig::Ptr c = KSharedConfig::openConfig(file, KConfig::SimpleConfig);
    c->reparseConfiguration();
    return c;
}

QString groupName(const QString &name)
{
    return u"Windeco Preset "_s + name;
}

// the options a preset holds: every frame option but Exceptions and Global
QList<QVariantMap> options()
{
    QList<QVariantMap> out;
    LookThemes themes;
    for (const QVariant &v : themes.kcfgEntries(u"klassy-decoration"_s)) {
        const QVariantMap e = v.toMap();
        const QString g = e.value(u"group"_s).toString();
        if (g == u"Exceptions"_s || g == u"Global"_s) continue;
        out.append(e);
    }
    return out;
}

QStringList bundledFiles()
{
    QStringList out;
    QStringList dirs = QCoreApplication::libraryPaths();
    dirs << u"/usr/lib64/qt6/plugins"_s << u"/usr/lib/qt6/plugins"_s << u"/usr/lib/x86_64-linux-gnu/qt6/plugins"_s;
    dirs.removeDuplicates();
    for (const QString &d : std::as_const(dirs)) {
        QDir dir(d + u"/org.kde.kdecoration3.kcm/klassydecoration/presets"_s);
        for (const QString &f : dir.entryList({u"*.klpw"_s}, QDir::Files)) out << dir.filePath(f);
        if (!out.isEmpty()) break;
    }
    return out;
}

// the preset group of a .klpw file (name from "Windeco Preset <name>")
QString presetIn(const KConfig &file)
{
    for (const QString &g : file.groupList()) {
        if (g.startsWith(u"Windeco Preset "_s)) return g.mid(15);
    }
    return {};
}

// a choice as its name (KDE's modules may keep the number)
QString choiceName(const QVariantMap &e, const QString &value)
{
    const QStringList choices = e.value(u"choices"_s).toStringList();
    bool isNumber = false;
    const int i = value.toInt(&isNumber);
    if (isNumber && !choices.isEmpty() && i >= 0 && i < choices.size()) return choices.at(i);
    return value;
}
}

LookKlassy::LookKlassy(QObject *parent)
    : QObject(parent)
{
}

void LookKlassy::bump()
{
    ++m_revision;
    Q_EMIT changed();
}

QString LookKlassy::version() const
{
    for (const QString &f : bundledFiles()) {
        KConfig c(f, KConfig::SimpleConfig);
        const QString v = c.group(fileGroup).readEntry("version");
        if (!v.isEmpty()) return v;
    }
    return {};
}

QVariantList LookKlassy::presets() const
{
    QMap<QString, QVariantMap> found;
    KSharedConfig::Ptr rc = open(presetsFile);
    for (const QString &g : rc->groupList()) {
        if (!g.startsWith(u"Windeco Preset "_s)) continue;
        const QString name = g.mid(15);
        found[name] = {{u"name"_s, name}, {u"saved"_s, true},
                       {u"bundled"_s, rc->group(g).readEntry("BundledPreset", false)}};
    }
    for (const QString &f : bundledFiles()) {
        KConfig c(f, KConfig::SimpleConfig);
        const QString name = presetIn(c);
        if (name.isEmpty() || found.contains(name)) continue;
        found[name] = {{u"name"_s, name}, {u"saved"_s, false}, {u"bundled"_s, true}, {u"file"_s, f}};
    }
    QStringList names = found.keys();
    QCollator coll;
    coll.setNumericMode(true);
    std::sort(names.begin(), names.end(), coll);
    QVariantList out;
    for (const QString &n : std::as_const(names)) out << found.value(n);
    return out;
}

QString LookKlassy::applyPreset(const QString &name)
{
    // the preset's values: from windecopresetsrc, else from Klassy's file
    QMap<QString, QString> values;
    KSharedConfig::Ptr rc = open(presetsFile);
    if (rc->hasGroup(groupName(name))) {
        values = rc->group(groupName(name)).entryMap();
    } else {
        for (const QString &f : bundledFiles()) {
            KConfig c(f, KConfig::SimpleConfig);
            if (presetIn(c) == name) {
                values = c.group(groupName(name)).entryMap();
                break;
            }
        }
    }
    if (values.isEmpty()) return i18n("The preset “%1” was not found.", name);

    // every option: the preset's value, or the default (the key goes)
    KSharedConfig::Ptr main = open(mainFile);
    for (const QVariantMap &e : options()) {
        const QString key = e.value(u"key"_s).toString();
        KConfigGroup g = main->group(e.value(u"group"_s).toString());
        const QString def = e.value(u"default"_s).toString();
        if (!values.contains(key) || values.value(key) == def) {
            g.deleteEntry(key);
        } else {
            g.writeEntry(key, values.value(key));
        }
    }
    main->sync();

    // border size and button places go to KWin, like klassy-settings does
    KSharedConfig::Ptr kwin = open(u"kwinrc"_s);
    KConfigGroup deco = kwin->group(u"org.kde.kdecoration2"_s);
    if (values.contains(u"KwinBorderSize"_s)) {
        deco.writeEntry("BorderSizeAuto", false);
        deco.writeEntry("BorderSize", values.value(u"KwinBorderSize"_s));
    }
    if (values.contains(u"KwinButtonsOnLeft"_s) && values.contains(u"KwinButtonsOnRight"_s)) {
        deco.writeEntry("ButtonsOnLeft", values.value(u"KwinButtonsOnLeft"_s));
        deco.writeEntry("ButtonsOnRight", values.value(u"KwinButtonsOnRight"_s));
    }
    kwin->sync();
    bump();
    return {};
}

QString LookKlassy::savePreset(const QString &name)
{
    if (name.trimmed().isEmpty()) return i18n("The preset needs a name.");
    KSharedConfig::Ptr rc = open(presetsFile);
    rc->deleteGroup(groupName(name));
    KConfigGroup out = rc->group(groupName(name));
    KSharedConfig::Ptr main = open(mainFile);
    for (const QVariantMap &e : options()) {
        const QString key = e.value(u"key"_s).toString();
        const QString value = main->group(e.value(u"group"_s).toString()).readEntry(key, e.value(u"default"_s).toString());
        out.writeEntry(key, e.value(u"type"_s).toString().compare(u"Enum"_s, Qt::CaseInsensitive) == 0 ? choiceName(e, value) : value);
    }
    KSharedConfig::Ptr kwin = open(u"kwinrc"_s);
    const KConfigGroup deco = kwin->group(u"org.kde.kdecoration2"_s);
    out.writeEntry("KwinBorderSize", deco.readEntry("BorderSize", u"Normal"_s));
    out.writeEntry("KwinButtonsOnLeft", deco.readEntry("ButtonsOnLeft", u"MS"_s));
    out.writeEntry("KwinButtonsOnRight", deco.readEntry("ButtonsOnRight", u"HIAX"_s));
    rc->sync();
    bump();
    return {};
}

bool LookKlassy::removePreset(const QString &name)
{
    KSharedConfig::Ptr rc = open(presetsFile);
    if (!rc->hasGroup(groupName(name))) return false;
    rc->deleteGroup(groupName(name));
    rc->sync();
    bump();
    return true;
}

QVariantMap LookKlassy::importPreset(const QString &fileUrl)
{
    const QString path = QUrl(fileUrl).isLocalFile() ? QUrl(fileUrl).toLocalFile() : fileUrl;
    QVariantMap result;
    KConfig in(path, KConfig::SimpleConfig);
    const QString name = presetIn(in);
    if (!QFile::exists(path) || !in.hasGroup(fileGroup) || name.isEmpty()) {
        result[u"error"_s] = i18n("This file is not a Klassy preset.");
        return result;
    }
    QSet<QString> known(kwinKeys.cbegin(), kwinKeys.cend());
    for (const QVariantMap &e : options()) known.insert(e.value(u"key"_s).toString());
    const QMap<QString, QString> values = in.group(groupName(name)).entryMap();
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        if (!known.contains(it.key())) {
            result[u"error"_s] = i18n("The preset has an option this Klassy does not know: %1", it.key());
            return result;
        }
    }
    const QString made = in.group(fileGroup).readEntry("version");
    const QString ours = version();
    if (!ours.isEmpty() && made != ours) {
        result[u"warning"_s] = i18n("The preset was made with Klassy %1; this is Klassy %2. Some options may look different.", made, ours);
    }
    KSharedConfig::Ptr rc = open(presetsFile);
    rc->deleteGroup(groupName(name));
    KConfigGroup out = rc->group(groupName(name));
    for (auto it = values.cbegin(); it != values.cend(); ++it) out.writeEntry(it.key(), it.value());
    rc->sync();
    result[u"name"_s] = name;
    bump();
    return result;
}

QString LookKlassy::exportPreset(const QString &name, const QString &fileUrl)
{
    const QString path = QUrl(fileUrl).isLocalFile() ? QUrl(fileUrl).toLocalFile() : fileUrl;
    QMap<QString, QString> values;
    KSharedConfig::Ptr rc = open(presetsFile);
    if (rc->hasGroup(groupName(name))) values = rc->group(groupName(name)).entryMap();
    if (values.isEmpty()) return i18n("The preset “%1” was not found.", name);
    QFile::remove(path);
    KConfig out(path, KConfig::SimpleConfig);
    out.group(fileGroup).writeEntry("version", version());
    KConfigGroup g = out.group(groupName(name));
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        if (it.key() != u"BundledPreset"_s) g.writeEntry(it.key(), it.value());
    }
    return out.sync() ? QString() : i18n("The file could not be written.");
}
