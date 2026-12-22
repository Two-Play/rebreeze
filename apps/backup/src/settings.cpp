// SPDX-License-Identifier: GPL-2.0-or-later
#include "settings.h"
#include "common.h"

#include <KConfigGroup>
#include <KLocalizedString>

#include <QDir>
#include <QStandardPaths>
#include <QUuid>

using namespace Qt::StringLiterals;

namespace
{
struct Preset {
    const char *id;
    QStringList patterns;
};

QList<Preset> presetDefs()
{
    const QString downloads = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    return {
        {"caches", {u"~/.cache"_s, u"~/.var/app/*/cache"_s, u"~/.local/share/baloo"_s, u"~/.thumbnails"_s}},
        {"trash", {u"~/.local/share/Trash"_s}},
        {"flatpak", {u"~/.var/app"_s, u"~/.local/share/flatpak"_s}},
        {"downloads", {downloads.isEmpty() ? u"~/Downloads"_s : Backup::prettyPath(downloads)}},
        {"build", {u"node_modules"_s, u"__pycache__"_s, u".venv"_s, u"CMakeFiles"_s, u".gradle"_s, u"*-build"_s}},
    };
}
}

#define SETTING_IMPL(type, name, setter, key, def, conv)                                                                           \
    type Settings::name() const                                                                                                     \
    {                                                                                                                               \
        return group().readEntry(key, QVariant::fromValue<type>(def)).conv;                                                       \
    }                                                                                                                               \
    void Settings::setter(const type &v)                                                                                            \
    {                                                                                                                               \
        if (name() == v) return;                                                                                                    \
        write(key, QVariant::fromValue<type>(v));                                                                                   \
    }

SETTING_IMPL(bool, backupHome, setBackupHome, "BackupHome", true, toBool())
SETTING_IMPL(QStringList, sources, setSources, "Sources", QStringList(), toStringList())
SETTING_IMPL(QStringList, excludes, setExcludes, "Excludes", QStringList(), toStringList())
SETTING_IMPL(QStringList, presets, setPresets, "Presets", (QStringList{u"caches"_s, u"trash"_s, u"flatpak"_s}), toStringList())
SETTING_IMPL(QString, targetKind, setTargetKind, "TargetKind", QString(), toString())
SETTING_IMPL(QString, targetPath, setTargetPath, "TargetPath", QString(), toString())
SETTING_IMPL(QString, targetDrive, setTargetDrive, "TargetDrive", QString(), toString())
SETTING_IMPL(QString, targetName, setTargetName, "TargetName", QString(), toString())
SETTING_IMPL(QString, engine, setEngine, "Engine", u"auto"_s, toString())
SETTING_IMPL(bool, encrypted, setEncrypted, "Encrypted", false, toBool())
SETTING_IMPL(QString, repoId, setRepoId, "RepoId", QString(), toString())
SETTING_IMPL(QString, schedule, setSchedule, "Schedule", u"daily"_s, toString())
SETTING_IMPL(bool, pauseOnBattery, setPauseOnBattery, "PauseOnBattery", true, toBool())
SETTING_IMPL(bool, pauseOnMetered, setPauseOnMetered, "PauseOnMetered", true, toBool())
SETTING_IMPL(int, keepHourly, setKeepHourly, "KeepHourly", 24, toInt())
SETTING_IMPL(int, keepDaily, setKeepDaily, "KeepDaily", 7, toInt())
SETTING_IMPL(int, keepWeekly, setKeepWeekly, "KeepWeekly", 4, toInt())
SETTING_IMPL(int, keepMonthly, setKeepMonthly, "KeepMonthly", 12, toInt())
SETTING_IMPL(int, warnDays, setWarnDays, "WarnDays", 7, toInt())
SETTING_IMPL(QString, theme, setTheme, "Theme", u"system"_s, toString())
SETTING_IMPL(QString, page, setPage, "Page", u"overview"_s, toString())

Settings::Settings(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-backuprc"_s, KConfig::SimpleConfig))
{
    m_watcher = KConfigWatcher::create(m_config);
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this] { Q_EMIT changed(); });
}

KConfigGroup Settings::group() const
{
    return m_config->group(u"Backup"_s);
}

void Settings::write(const char *key, const QVariant &value)
{
    KConfigGroup g = group();
    g.writeEntry(key, value, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

void Settings::reload()
{
    m_config->reparseConfiguration();
    Q_EMIT changed();
}

bool Settings::configured() const
{
    const QString kind = targetKind();
    if (kind == u"drive") return !targetDrive().isEmpty();
    return !kind.isEmpty() && !targetPath().isEmpty();
}

QString Settings::engineInUse() const
{
    const QString e = engine();
    if (e == u"restic" || e == u"rsync") return e;
    return Backup::Engine::resticPath().isEmpty() ? u"rsync"_s : u"restic"_s;
}

QVariantList Settings::presetList() const
{
    QVariantList out;
    const QMap<QString, QString> names{
        {u"caches"_s, i18n("Caches and thumbnails")},
        {u"trash"_s, i18n("Trash")},
        {u"flatpak"_s, i18n("Flatpak apps and their data")},
        {u"downloads"_s, i18n("Downloads")},
        {u"build"_s, i18n("Build folders (node_modules, __pycache__, …)")},
    };
    for (const Preset &p : presetDefs()) {
        const QString id = QString::fromLatin1(p.id);
        out << QVariantMap{{u"id"_s, id}, {u"name"_s, names.value(id)}, {u"patterns"_s, p.patterns}};
    }
    return out;
}

QStringList Settings::effectiveSources() const
{
    if (backupHome()) return {QDir::homePath()};
    QStringList out;
    for (const QString &s : sources()) out << Backup::expandPath(s);
    return out;
}

QStringList Settings::effectiveExcludes() const
{
    QStringList out;
    const QStringList on = presets();
    for (const Preset &p : presetDefs())
        if (on.contains(QString::fromLatin1(p.id))) out << p.patterns;
    out << excludes();
    return Backup::normalizedExcludes(out);
}

Backup::Policy Settings::policy() const
{
    return {keepHourly(), keepDaily(), keepWeekly(), keepMonthly()};
}

Backup::Repo Settings::repoAt(const QString &targetFolder) const
{
    Backup::Repo r;
    r.engine = engineInUse();
    r.encrypted = encrypted() && r.engine == u"restic";
    r.secretId = repoId();
    r.host = Backup::hostName();
    QString base = targetFolder;
    while (base.size() > 1 && base.endsWith(u'/')) base.chop(1);
    // restic's own: a folder in the target; rsync adds its own below
    r.location = r.engine == u"restic" ? (base.startsWith(u"sftp:"_s) ? base + u"/rebreeze-backup"_s : base + u"/rebreeze-backup"_s) : base;
    return r;
}

qint64 Settings::interval() const
{
    const QString s = schedule();
    if (s == u"hourly") return 3600;
    if (s == u"daily") return 86400;
    if (s == u"weekly") return 7 * 86400;
    return 0;
}

void Settings::addSource(const QString &path)
{
    QStringList s = sources();
    const QString p = Backup::prettyPath(QDir::cleanPath(Backup::expandPath(path)));
    if (p.isEmpty() || s.contains(p)) return;
    s << p;
    setSources(s);
}

void Settings::removeSource(const QString &path)
{
    QStringList s = sources();
    s.removeAll(path);
    setSources(s);
}

void Settings::addExclude(const QString &pattern)
{
    QStringList e = excludes();
    const QString p = pattern.trimmed();
    if (p.isEmpty() || e.contains(p)) return;
    e << p;
    setExcludes(e);
}

void Settings::removeExclude(const QString &pattern)
{
    QStringList e = excludes();
    e.removeAll(pattern);
    setExcludes(e);
}

void Settings::setPreset(const QString &id, bool on)
{
    QStringList p = presets();
    if (on == p.contains(id)) return;
    if (on) p << id;
    else p.removeAll(id);
    setPresets(p);
}

QString Settings::newRepoId()
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}
