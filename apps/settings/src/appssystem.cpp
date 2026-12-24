/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appssystem.h"
#include "registry.h"

#include <KFormat>

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QDataStream>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QProcessEnvironment>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsSystem)

namespace
{
QString readText(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
}
}

AppsSystem::AppsSystem(QObject *parent)
    : QObject(parent)
{
}

QString AppsSystem::run(const QString &program, const QStringList &args, bool english) const
{
    QProcess p;
    if (english) {
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        env.insert(u"LANGUAGE"_s, u"en"_s);
        env.insert(u"LC_ALL"_s, u"C.UTF-8"_s);
        p.setProcessEnvironment(env);
    }
    p.start(program, args);
    if (!p.waitForFinished(5000)) {
        p.kill();
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}

QVariantList AppsSystem::kinfo(bool english) const
{
    QVariantList out;
    for (const QString &line : run(u"kinfo"_s, {}, english).split(u'\n', Qt::SkipEmptyParts)) {
        const int i = line.indexOf(u':');
        if (i > 0) out << QVariantMap{{u"key"_s, line.left(i).trimmed()}, {u"value"_s, line.mid(i + 1).trimmed()}};
    }
    return out;
}

QVariantMap AppsSystem::osRelease() const
{
    QVariantMap out;
    QString text = readText(u"/etc/os-release"_s);
    if (text.isEmpty()) text = readText(u"/usr/lib/os-release"_s);
    for (const QString &line : text.split(u'\n', Qt::SkipEmptyParts)) {
        const int i = line.indexOf(u'=');
        if (i <= 0 || line.startsWith(u'#')) continue;
        QString v = line.mid(i + 1);
        if (v.size() >= 2 && (v.startsWith(u'"') || v.startsWith(u'\''))) v = v.mid(1, v.size() - 2);
        out.insert(line.left(i), v);
    }
    return out;
}

QVariantMap AppsSystem::dmi() const
{
    QVariantMap out;
    // the serial numbers are readable by root only, like in KDE's module
    // (it asks for a password to show them)
    for (const QString &key : {u"sys_vendor"_s, u"product_name"_s, u"product_version"_s, u"product_family"_s, u"board_vendor"_s,
                               u"board_name"_s, u"board_version"_s, u"bios_vendor"_s, u"bios_version"_s, u"bios_date"_s, u"chassis_type"_s}) {
        const QString v = readText(u"/sys/class/dmi/id/"_s + key);
        if (!v.isEmpty() && v != u"To Be Filled By O.E.M." && v != u"Default string" && v != u"System Product Name") out.insert(key, v);
    }
    return out;
}

QVariantMap AppsSystem::memInfo() const
{
    QVariantMap out;
    for (const QString &line : readText(u"/proc/meminfo"_s).split(u'\n', Qt::SkipEmptyParts)) {
        const int i = line.indexOf(u':');
        if (i > 0) out.insert(line.left(i), line.mid(i + 1).trimmed().section(u' ', 0, 0).toDouble());
    }
    return out;
}

QVariantList AppsSystem::gpus() const
{
    QVariantList out;
    const QDir drm(u"/sys/class/drm"_s);
    for (const QString &card : drm.entryList({u"card[0-9]"_s, u"card[0-9][0-9]"_s}, QDir::Dirs | QDir::System, QDir::Name)) {
        const QString dev = drm.absoluteFilePath(card) + u"/device"_s;
        QStringList connectors;
        for (const QString &c : drm.entryList({card + u"-*"_s}, QDir::Dirs | QDir::System, QDir::Name)) {
            const QString status = readText(drm.absoluteFilePath(c) + u"/status"_s);
            connectors << c.mid(card.size() + 1) + (status == u"connected" ? u" ●"_s : QString());
        }
        out << QVariantMap{{u"card"_s, card},
                           {u"driver"_s, QFileInfo(dev + u"/driver"_s).symLinkTarget().section(u'/', -1)},
                           {u"vendor"_s, readText(dev + u"/vendor"_s)},
                           {u"device"_s, readText(dev + u"/device"_s)},
                           {u"pci"_s, QFileInfo(dev).symLinkTarget().section(u'/', -1)},
                           {u"connectors"_s, connectors}};
    }
    return out;
}

QString AppsSystem::size(double bytes) const
{
    return KFormat().formatByteSize(bytes);
}

namespace
{
// moves what is in "from" into "to"; entries that exist there already are
// counted (never overwritten), other failures are told in errors
void moveAll(const QString &from, const QString &to, int *collisions, QStringList *errors)
{
    const QDir source(from);
    if (!source.exists() || QDir(from).canonicalPath() == QDir(to).canonicalPath()) return;
    QDir().mkpath(to);
    for (const QFileInfo &fi : source.entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot)) {
        const QString target = to + u'/' + fi.fileName();
        if (QFileInfo::exists(target)) {
            // never overwrite anything in the new folder
            ++*collisions;
            continue;
        }
        if (QFile::rename(fi.absoluteFilePath(), target)) continue;
        // another file system: mv copies and removes (no time limit: a big folder takes long)
        QProcess mv;
        mv.start(u"mv"_s, {u"-n"_s, u"--"_s, fi.absoluteFilePath(), to + u'/'});
        if (!mv.waitForFinished(-1) || mv.exitCode() != 0) {
            const QString said = QString::fromLocal8Bit(mv.readAllStandardError()).trimmed();
            errors->append(fi.fileName() + (said.isEmpty() ? QString() : u": "_s + said));
        }
    }
}
}

AppsSystem::~AppsSystem()
{
    if (m_move) m_move->wait();
}

int AppsSystem::moveContents(const QString &from, const QString &to)
{
    int collisions = 0;
    QStringList errors;
    moveAll(from, to, &collisions, &errors);
    return collisions + int(errors.size());
}

void AppsSystem::moveContentsAsync(const QString &from, const QString &to)
{
    if (moving()) {
        Q_EMIT moveFinished(from, to, 0, {u"another move is still running"_s});
        return;
    }
    auto *collisions = new int(0);
    auto *errors = new QStringList;
    QThread *thread = QThread::create([from, to, collisions, errors] { moveAll(from, to, collisions, errors); });
    connect(thread, &QThread::finished, this, [this, thread, from, to, collisions, errors] {
        const int c = *collisions;
        const QStringList e = *errors;
        delete collisions;
        delete errors;
        thread->deleteLater();
        Q_EMIT moveFinished(from, to, c, e);
    });
    m_move = thread;
    thread->start();
}

// KAuth's D-Bus protocol (KF6, DBusHelperProxy): performAction(action,
// caller id, details, QDataStream of the arguments, file descriptors) on
// "/" of the helper, interface org.kde.kf6auth; the polkit backend's caller
// id is the system bus name of the caller. The reply is a QDataStream of
// ActionReply: data, error code, type (2 = success), error text.
void AppsSystem::readSerial()
{
    using Fds = QMap<QString, QDBusUnixFileDescriptor>;
    static const bool registered = [] {
        qDBusRegisterMetaType<Fds>();
        return true;
    }();
    Q_UNUSED(registered)
    const QString helper = u"org.kde.kinfocenter.dmidecode"_s;
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected() || !bus.interface()->activatableServiceNames().value().contains(helper)) {
        Q_EMIT serialRead({}, u"missing"_s);
        return;
    }
    QByteArray blob;
    {
        QDataStream out(&blob, QIODevice::WriteOnly);
        out << QVariantMap();
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(helper, u"/"_s, u"org.kde.kf6auth"_s, u"performAction"_s);
    msg.setArguments({u"org.kde.kinfocenter.dmidecode.systeminformation"_s, bus.baseService().toUtf8(), QVariantMap(), blob,
                      QVariant::fromValue(Fds())});
    msg.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(msg, 300000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QByteArray> reply = *w;
        if (reply.isError()) {
            Q_EMIT serialRead({}, reply.error().message());
            return;
        }
        QByteArray data = reply.value();
        QDataStream in(&data, QIODevice::ReadOnly);
        QVariantMap facts;
        qint32 code = 0;
        quint32 type = 0;
        QString text;
        in >> facts >> code >> type >> text;
        if (in.status() != QDataStream::Ok) Q_EMIT serialRead({}, u"reply"_s);
        // ActionReply::Type: 0 KAuth error, 1 helper error, 2 success
        else if (type != 2 || code != 0) Q_EMIT serialRead({}, code == 5 ? u"cancelled"_s : code == 4 ? u"denied"_s : text.isEmpty() ? u"error %1"_s.arg(code) : text);
        else Q_EMIT serialRead(facts, {});
    });
}
