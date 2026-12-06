/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "privtools.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>
#include <KFormat>

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QDateTime>
#include <QFile>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThread>
#include <QTimer>
#include <QCoreApplication>

#include <algorithm>
#include <memory>

#include <unistd.h>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(PrivTools)

namespace
{
const QString pushService = u"org.unifiedpush.Distributor.kde"_s;
const QString pushPath = u"/Management"_s;
const QString pushIface = u"org.kde.kunifiedpush.Management"_s;

QVariant pushCall(const QString &method, const QVariantList &args = {})
{
    QDBusMessage msg = QDBusMessage::createMethodCall(pushService, pushPath, pushIface, method);
    msg.setArguments(args);
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    return reply.arguments().first();
}

// the distributor keeps its settings with QSettings (~/.config/KDE/…);
// read when it does not run, so the page still shows and keeps them
QSettings &pushSettings()
{
    static QSettings settings(u"KDE"_s, u"kunifiedpush-distributor"_s);
    settings.sync();
    return settings;
}

qint64 folderSize(const QString &path)
{
    qint64 total = 0;
    QDirIterator it(path, QDir::Files | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        const QFileInfo info = it.fileInfo();
        if (!info.isSymLink()) {
            total += info.size();
        }
    }
    return total;
}
}

PrivTools::PrivTools(QObject *parent)
    : QObject(parent)
{
}

void PrivTools::touch()
{
    changedNow();
}

void PrivTools::changedNow()
{
    ++m_revision;
    Q_EMIT changed();
}

QString PrivTools::runC(const QString &program, const QStringList &args, int timeout) const
{
    QProcess p;
    // English output, so it can be read here whatever the language is
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C"_s);
    env.insert(u"LANGUAGE"_s, u"C"_s);
    p.setProcessEnvironment(env);
    p.start(program, args);
    if (!p.waitForFinished(timeout)) {
        p.kill();
        p.waitForFinished(500);
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}

// ---- File search --------------------------------------------------------

QVariantMap PrivTools::balooStatus() const
{
    const QString out = runC(u"balooctl6"_s, {u"status"_s});
    QVariantMap status;
    status[u"running"_s] = out.contains(u"is running"_s);
    const auto number = [&out](const QString &label) -> double {
        const QRegularExpression re(QRegularExpression::escape(label) + u":\\s*([0-9,.]+)"_s);
        const auto m = re.match(out);
        return m.hasMatch() ? m.captured(1).remove(u',').toDouble() : -1;
    };
    status[u"indexed"_s] = number(u"Total files indexed"_s);
    status[u"waiting"_s] = number(u"Files waiting for content indexing"_s);
    status[u"failed"_s] = number(u"Files failed to index"_s);
    const auto size = QRegularExpression(u"size of index is (.+)"_s).match(out);
    status[u"size"_s] = size.hasMatch() ? size.captured(1).trimmed() : QString();
    return status;
}

QStringList PrivTools::balooList(const QString &option) const
{
    QStringList list;
    const QStringList lines = runC(u"balooctl6"_s, {u"config"_s, u"list"_s, option}).split(u'\n');
    // the first line repeats the option name, the values are indented
    for (const QString &line : lines) {
        if (line.startsWith(u' ') || line.startsWith(u'\t')) {
            const QString value = line.trimmed();
            if (!value.isEmpty()) {
                list << value;
            }
        }
    }
    return list;
}

void PrivTools::balooListChange(const QString &option, const QString &value, bool add)
{
    runC(u"balooctl6"_s, {u"config"_s, add ? u"add"_s : u"rm"_s, option, value});
    balooUpdateConfig();
    changedNow();
}

void PrivTools::balooSet(const QString &option, bool on)
{
    runC(u"balooctl6"_s, {u"config"_s, u"set"_s, option, on ? u"yes"_s : u"no"_s});
    balooUpdateConfig();
    changedNow();
}

double PrivTools::balooIndexFileSize() const
{
    return QFileInfo(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/baloo/index"_s).size();
}

void PrivTools::balooUpdateConfig()
{
    // like the KDE module: the running indexer re-reads baloofilerc
    if (QDBusConnection::sessionBus().interface()->isServiceRegistered(u"org.kde.baloo"_s)) {
        QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.baloo"_s, u"/"_s, u"org.kde.baloo.main"_s, u"updateConfig"_s);
        QDBusConnection::sessionBus().asyncCall(msg);
    }
}

// ---- Activity history ---------------------------------------------------

QStringList PrivTools::historyApps() const
{
    // the same query the KDE module runs, read-only
    const QString db = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/kactivitymanagerd/resources/database"_s;
    if (!QFileInfo::exists(db)) {
        return {};
    }
    const QString out = runC(u"sqlite3"_s, {u"-readonly"_s, db, u"SELECT DISTINCT(initiatingAgent) FROM ResourceScoreCache ORDER BY initiatingAgent"_s});
    QStringList apps;
    for (const QString &line : out.split(u'\n')) {
        const QString app = line.trimmed();
        if (!app.isEmpty() && app != u":global"_s && app != u":any"_s && app != u":current"_s) {
            apps << app;
        }
    }
    return apps;
}

// ---- Feedback -----------------------------------------------------------

namespace
{
// the telemetry modes of KUserFeedback, as the feedback level counts them
const QHash<QString, int> &feedbackModes()
{
    static const QHash<QString, int> modes{{u"BasicSystemInformation"_s, 0x10},
                                           {u"BasicUsageStatistics"_s, 0x20},
                                           {u"DetailedSystemInformation"_s, 0x30},
                                           {u"DetailedUsageStatistics"_s, 0x40}};
    return modes;
}

// a value of a report as one readable line ("renderer: …, version: 3.2")
QString feedbackValue(const QJsonValue &v)
{
    if (v.isObject()) {
        const QJsonObject o = v.toObject();
        if (o.size() == 1 && o.contains(u"value"_s)) {
            return feedbackValue(o.value(u"value"_s));
        }
        QStringList parts;
        for (auto it = o.begin(); it != o.end(); ++it) {
            parts << it.key() + u": "_s + feedbackValue(it.value());
        }
        return parts.join(u", "_s);
    }
    if (v.isArray()) {
        QStringList parts;
        for (const QJsonValue &item : v.toArray()) {
            parts << feedbackValue(item);
        }
        return parts.join(u"; "_s);
    }
    if (v.isDouble()) {
        const double d = v.toDouble();
        return d == qint64(d) ? QString::number(qint64(d)) : QString::number(d);
    }
    if (v.isBool()) {
        return v.toBool() ? u"true"_s : u"false"_s;
    }
    return v.toString();
}
}

void PrivTools::loadFeedbackSources()
{
    loadFeedbackAudits();
    if (m_sourcesLoading) {
        Q_EMIT feedbackChanged();
        return;
    }
    m_sourcesLoading = true;
    m_sources.clear();
    Q_EMIT feedbackChanged();
    // the programs the KDE module asks; each one describes what it would send
    const QStringList programs{u"plasmashell"_s, u"plasma-discover"_s};
    auto pending = std::make_shared<int>(0);
    for (const QString &program : programs) {
        if (QStandardPaths::findExecutable(program).isEmpty()) {
            continue;
        }
        ++*pending;
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p, program, pending]() {
            const QStringList lines = QString::fromUtf8(p->readAllStandardOutput()).split(u'\n');
            const auto &modes = feedbackModes();
            for (const QString &line : lines) {
                const int colon = line.indexOf(u':');
                if (colon <= 0 || !modes.contains(line.left(colon))) {
                    continue;
                }
                m_sources << QVariantMap{{u"program"_s, program}, {u"mode"_s, modes.value(line.left(colon))}, {u"description"_s, line.mid(colon + 1).trimmed()}};
            }
            p->deleteLater();
            if (--*pending == 0) {
                m_sourcesLoading = false;
            }
            Q_EMIT feedbackChanged();
        });
        connect(p, &QProcess::errorOccurred, this, [this, p, pending](QProcess::ProcessError) {
            p->deleteLater();
            if (--*pending == 0) {
                m_sourcesLoading = false;
            }
            Q_EMIT feedbackChanged();
        });
        p->start(program, {u"--feedback"_s});
        // a program that does not know --feedback must not stay
        QTimer::singleShot(8000, p, [p]() {
            p->kill();
        });
    }
    if (*pending == 0) {
        m_sourcesLoading = false;
        Q_EMIT feedbackChanged();
    }
}

void PrivTools::loadFeedbackAudits()
{
    m_audits.clear();
    // KUserFeedback keeps every report it sent in the data folder of the
    // program (~/.local/share/plasmashell/kuserfeedback/audit, Discover
    // under "discover"); older versions used one shared folder
    const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QList<std::pair<QString, QStringList>> programs{
        {u"plasmashell"_s, {u"plasmashell"_s, u"kuserfeedback/audit/plasmashell"_s}},
        {u"plasma-discover"_s, {u"discover"_s, u"plasma-discover"_s, u"kuserfeedback/audit/plasma-discover"_s}}};
    for (const auto &[program, folders] : programs) {
        for (const QString &folder : folders) {
            const QString path = data + u'/' + folder + (folder.startsWith(u"kuserfeedback/"_s) ? QString() : u"/kuserfeedback/audit"_s);
            const QDir dir(path);
            const QFileInfoList logs = dir.entryInfoList({u"*.log"_s}, QDir::Files, QDir::Name);
            if (logs.isEmpty()) {
                continue;
            }
            const QFileInfo newest = logs.last();
            QVariantList report;
            QFile file(newest.filePath());
            if (file.open(QIODevice::ReadOnly)) {
                const QJsonObject o = QJsonDocument::fromJson(file.readAll()).object();
                for (auto it = o.begin(); it != o.end(); ++it) {
                    const QJsonObject source = it.value().toObject();
                    report << QVariantMap{{u"id"_s, it.key()},
                                          {u"description"_s, source.value(u"description"_s).toString()},
                                          {u"mode"_s, feedbackModes().value(source.value(u"telemetryMode"_s).toString(), 0)},
                                          {u"value"_s, feedbackValue(source.value(u"data"_s))}};
                }
                std::stable_sort(report.begin(), report.end(), [](const QVariant &a, const QVariant &b) {
                    return a.toMap().value(u"mode"_s).toInt() < b.toMap().value(u"mode"_s).toInt();
                });
            }
            // the time in the file name, as KUserFeedback writes it
            QDateTime when = QDateTime::fromString(newest.completeBaseName(), u"yyyyMMdd-hhmmss"_s);
            if (!when.isValid()) {
                when = newest.lastModified();
            }
            m_audits << QVariantMap{{u"program"_s, program},
                                    {u"path"_s, path},
                                    {u"count"_s, logs.size()},
                                    {u"latest"_s, when.toMSecsSinceEpoch()},
                                    {u"report"_s, report}};
            break;
        }
    }
}

// ---- Push notifications -------------------------------------------------

bool PrivTools::pushHasDistributor() const
{
    const QStringList names = QDBusConnection::sessionBus().interface()->registeredServiceNames().value();
    for (const QString &name : names) {
        if (name.startsWith(u"org.unifiedpush.Distributor."_s)) {
            return true;
        }
    }
    return false;
}

bool PrivTools::pushHasKdeDistributor() const
{
    return QDBusConnection::sessionBus().interface()->isServiceRegistered(pushService);
}

int PrivTools::pushStatus() const
{
    return pushHasKdeDistributor() ? pushCall(u"status"_s).toInt() : 0;
}

QString PrivTools::pushError() const
{
    return pushHasKdeDistributor() ? pushCall(u"errorMessage"_s).toString() : QString();
}

QString PrivTools::pushProviderId() const
{
    if (pushHasKdeDistributor()) {
        return pushCall(u"pushProviderId"_s).toString();
    }
    return pushSettings().value(u"PushProvider/Type"_s).toString();
}

QVariantMap PrivTools::pushProviderConfig(const QString &id) const
{
    if (pushHasKdeDistributor()) {
        const QVariant v = pushCall(u"pushProviderConfiguration"_s, {id});
        if (v.canConvert<QDBusArgument>()) {
            QVariantMap map;
            v.value<QDBusArgument>() >> map;
            return map;
        }
        return v.toMap();
    }
    QSettings &s = pushSettings();
    QVariantMap map;
    s.beginGroup(id);
    for (const QString &key : s.childKeys()) {
        map[key] = s.value(key);
    }
    s.endGroup();
    return map;
}

void PrivTools::setPushProvider(const QString &id, const QVariantMap &config)
{
    if (pushHasKdeDistributor()) {
        // the service stores it and connects to the new server
        QDBusMessage msg = QDBusMessage::createMethodCall(pushService, pushPath, pushIface, u"setPushProvider"_s);
        msg.setArguments({id, config});
        QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
    } else {
        // not running: keep it where the service reads it at its next start
        QSettings &s = pushSettings();
        s.setValue(u"PushProvider/Type"_s, id);
        s.beginGroup(id);
        for (auto it = config.cbegin(); it != config.cend(); ++it) {
            s.setValue(it.key(), it.value());
        }
        s.endGroup();
        s.sync();
    }
    changedNow();
    // the running service answers its new state a moment later
    QTimer::singleShot(1500, this, &PrivTools::changedNow);
}

QVariantList PrivTools::pushClients() const
{
    QVariantList list;
    if (pushHasKdeDistributor()) {
        const QVariant v = pushCall(u"registeredClients"_s);
        if (!v.canConvert<QDBusArgument>()) {
            return list;
        }
        const QDBusArgument arg = v.value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            QString token, service, description;
            arg.beginStructure();
            arg >> token >> service >> description;
            arg.endStructure();
            list << QVariantMap{{u"token"_s, token}, {u"service"_s, service}, {u"description"_s, description}};
        }
        arg.endArray();
        return list;
    }
    QSettings &s = pushSettings();
    const QStringList tokens = s.value(u"Clients/Tokens"_s).toStringList();
    for (const QString &token : tokens) {
        s.beginGroup(token);
        list << QVariantMap{{u"token"_s, token}, {u"service"_s, s.value(u"ServiceName"_s).toString()}, {u"description"_s, s.value(u"Description"_s).toString()}};
        s.endGroup();
    }
    return list;
}

void PrivTools::pushUnregister(const QString &token)
{
    // only the running service can tell the app; it then forgets the token
    if (!pushHasKdeDistributor()) {
        return;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(pushService, pushPath, pushIface, u"forceUnregisterClient"_s);
    msg.setArguments({token});
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
    QTimer::singleShot(1000, this, &PrivTools::changedNow);
}

// ---- Trash --------------------------------------------------------------

void PrivTools::loadTrashes()
{
    // the trash of the home folder, then the ones on other drives
    // (.Trash-<uid> or .Trash/<uid> at their top, as the trash spec says)
    QVariantList list;
    const QString home = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/Trash"_s;
    const QStorageInfo homeVolume(QDir::homePath());
    list << QVariantMap{{u"path"_s, home}, {u"name"_s, QString()}, {u"icon"_s, u"user-home"_s}, {u"size"_s, -1.0},
                        {u"total"_s, double(homeVolume.bytesTotal())}, {u"mount"_s, homeVolume.rootPath()}};
    const QString uid = QString::number(getuid());
    for (const QStorageInfo &volume : QStorageInfo::mountedVolumes()) {
        if (!volume.isValid() || !volume.isReady() || volume.rootPath() == homeVolume.rootPath()) {
            continue;
        }
        for (const QString &candidate : {volume.rootPath() + u"/.Trash-"_s + uid, volume.rootPath() + u"/.Trash/"_s + uid}) {
            if (QFileInfo(candidate + u"/info"_s).isDir()) {
                const QString label = volume.displayName();
                list << QVariantMap{{u"path"_s, QDir::cleanPath(candidate)}, {u"name"_s, label}, {u"icon"_s, u"drive-harddisk"_s}, {u"size"_s, -1.0},
                                    {u"total"_s, double(volume.bytesTotal())}, {u"mount"_s, volume.rootPath()}};
            }
        }
    }
    m_trashes = list;
    Q_EMIT trashChanged();

    // the sizes can take a while on a full trash: counted in the background
    for (int i = 0; i < list.size(); ++i) {
        const QString files = list[i].toMap().value(u"path"_s).toString() + u"/files"_s;
        QPointer<PrivTools> self(this);
        QThread *thread = QThread::create([self, files, i]() {
            const double size = folderSize(files);
            QMetaObject::invokeMethod(qApp, [self, files, i, size]() {
                if (!self || i >= self->m_trashes.size()) {
                    return;
                }
                QVariantMap entry = self->m_trashes[i].toMap();
                if (entry.value(u"path"_s).toString() + u"/files"_s != files) {
                    return;
                }
                entry[u"size"_s] = size;
                self->m_trashes[i] = entry;
                Q_EMIT self->trashChanged();
            });
        });
        connect(thread, &QThread::finished, thread, &QObject::deleteLater);
        thread->start();
    }
}

QVariant PrivTools::trashRead(const QString &trashPath, const QString &key, const QVariant &fallback) const
{
    // one group per trash folder, named by its path (not nested like Sys)
    KConfig config(u"ktrashrc"_s, KConfig::SimpleConfig);
    const KConfigGroup g = config.group(trashPath);
    if (!g.hasKey(key)) {
        return fallback;
    }
    switch (fallback.typeId()) {
    case QMetaType::Bool:
        return g.readEntry(key, fallback.toBool());
    case QMetaType::Int:
        return g.readEntry(key, fallback.toInt());
    case QMetaType::Double:
        return g.readEntry(key, fallback.toDouble());
    default:
        return g.readEntry(key, fallback.toString());
    }
}

void PrivTools::trashWrite(const QString &trashPath, const QString &key, const QVariant &value)
{
    KConfig config(u"ktrashrc"_s, KConfig::SimpleConfig);
    KConfigGroup g = config.group(trashPath);
    if (value.typeId() == QMetaType::Double && key != u"Percent"_s) {
        g.writeEntry(key, qRound(value.toDouble()), KConfig::Notify);
    } else {
        g.writeEntry(key, value, KConfig::Notify);
    }
    config.sync();
    changedNow();
}

QString PrivTools::formatSize(double bytes) const
{
    return KFormat().formatByteSize(bytes, 1);
}
