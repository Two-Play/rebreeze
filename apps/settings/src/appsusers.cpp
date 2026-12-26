/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appsusers.h"
#include "registry.h"

#include <QColor>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QCryptographicHash>
#include <QFont>
#include <QImage>
#include <QLibrary>
#include <QPainter>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTemporaryFile>

#include <unistd.h>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsUsers)

namespace
{
const QString accounts = u"org.freedesktop.Accounts"_s;
const QString fprint = u"net.reactivated.Fprint"_s;

QDBusMessage blockingCall(const QString &service, const QString &path, const QString &iface, const QString &method, const QVariantList &args = {})
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, iface, method);
    msg.setArguments(args);
    msg.setInteractiveAuthorizationAllowed(true);
    return QDBusConnection::systemBus().call(msg, QDBus::Block, 30000);
}

QVariantMap allProps(const QString &service, const QString &path, const QString &iface)
{
    const QDBusMessage reply = blockingCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"GetAll"_s, {iface});
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    return qdbus_cast<QVariantMap>(reply.arguments().first());
}

// a SHA-512 crypt() hash, as AccountsService's SetPassword expects it;
// libcrypt is opened at run time
QString hashPassword(const QString &password)
{
    using CryptFn = char *(*)(const char *, const char *);
    static CryptFn fn = nullptr;
    if (!fn) {
        QLibrary lib(u"crypt"_s, 2);
        fn = reinterpret_cast<CryptFn>(lib.resolve("crypt"));
        if (!fn) {
            QLibrary lib1(u"crypt"_s, 1);
            fn = reinterpret_cast<CryptFn>(lib1.resolve("crypt"));
        }
    }
    if (!fn) return {};
    static const char chars[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789./";
    QByteArray salt = "$6$";
    for (int i = 0; i < 16; ++i) salt += chars[QRandomGenerator::system()->bounded(64)];
    salt += '$';
    const char *hash = fn(password.toUtf8().constData(), salt.constData());
    return hash && hash[0] == '$' ? QString::fromLatin1(hash) : QString();
}

QStringList loggedInUids()
{
    QStringList out;
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.login1"_s, u"/org/freedesktop/login1"_s, u"org.freedesktop.login1.Manager"_s, u"ListUsers"_s);
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return out;
    // a(uso)
    const QDBusArgument arg = reply.arguments().first().value<QDBusArgument>();
    arg.beginArray();
    while (!arg.atEnd()) {
        uint uid;
        QString name;
        QDBusObjectPath path;
        arg.beginStructure();
        arg >> uid >> name >> path;
        arg.endStructure();
        out << QString::number(uid);
    }
    arg.endArray();
    return out;
}
}

AppsUsers::AppsUsers(QObject *parent)
    : QObject(parent)
{
    const QDBusMessage reply = QDBusConnection::systemBus().call(
        QDBusMessage::createMethodCall(fprint, u"/net/reactivated/Fprint/Manager"_s, u"net.reactivated.Fprint.Manager"_s, u"GetDefaultDevice"_s), QDBus::Block, 3000);
    if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
        m_device = qdbus_cast<QDBusObjectPath>(reply.arguments().first()).path();
        QDBusConnection::systemBus().connect(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"EnrollStatus"_s, this, SLOT(onEnrollStatus(QString, bool)));
    }
}

QVariantList AppsUsers::users() const
{
    QVariantList out;
    m_names.clear();
    m_namesKnown = false;
    const QDBusMessage reply = blockingCall(accounts, u"/org/freedesktop/Accounts"_s, accounts, u"ListCachedUsers"_s);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return out;
    const QList<QDBusObjectPath> paths = qdbus_cast<QList<QDBusObjectPath>>(reply.arguments().first());
    const QStringList logged = loggedInUids();
    const qlonglong me = getuid();
    QList<QDBusObjectPath> all = paths;
    // the current user may not be cached (e.g. never logged in graphically)
    const QDBusMessage mine = blockingCall(accounts, u"/org/freedesktop/Accounts"_s, accounts, u"FindUserById"_s, {me});
    if (mine.type() == QDBusMessage::ReplyMessage && !mine.arguments().isEmpty()) {
        const QDBusObjectPath p = qdbus_cast<QDBusObjectPath>(mine.arguments().first());
        if (!all.contains(p)) all.prepend(p);
    }
    for (const QDBusObjectPath &p : std::as_const(all)) {
        const QVariantMap m = allProps(accounts, p.path(), accounts + u".User"_s);
        if (m.isEmpty() || m.value(u"SystemAccount"_s).toBool()) continue;
        const qlonglong uid = m.value(u"Uid"_s).toLongLong();
        QVariantMap u{{u"path"_s, p.path()},
                      {u"uid"_s, uid},
                      {u"name"_s, m.value(u"UserName"_s)},
                      {u"realName"_s, m.value(u"RealName"_s)},
                      {u"email"_s, m.value(u"Email"_s)},
                      {u"icon"_s, QFile::exists(m.value(u"IconFile"_s).toString()) ? m.value(u"IconFile"_s).toString() : QString()},
                      {u"admin"_s, m.value(u"AccountType"_s).toInt() == 1},
                      {u"current"_s, uid == me},
                      {u"loggedIn"_s, logged.contains(QString::number(uid))},
                      {u"locked"_s, m.value(u"Locked"_s).toBool()},
                      {u"automaticLogin"_s, m.value(u"AutomaticLogin"_s).toBool()}};
        m_names << u.value(u"name"_s).toString();
        if (uid == me) out.prepend(u);
        else out << u;
    }
    m_namesKnown = true;
    return out;
}

void AppsUsers::finish(const QString &error)
{
    m_error = error;
    ++m_revision;
    Q_EMIT changed();
}

void AppsUsers::callUser(const QString &path, const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(accounts, path, accounts + u".User"_s, method);
    msg.setArguments(args);
    msg.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        finish(w->isError() ? w->error().message() : QString());
    });
}

void AppsUsers::setRealName(const QString &path, const QString &name)
{
    callUser(path, u"SetRealName"_s, {name});
}

void AppsUsers::setUserName(const QString &path, const QString &name)
{
    callUser(path, u"SetUserName"_s, {name});
}

void AppsUsers::setEmail(const QString &path, const QString &email)
{
    callUser(path, u"SetEmail"_s, {email});
}

void AppsUsers::setAdmin(const QString &path, bool admin)
{
    callUser(path, u"SetAccountType"_s, {admin ? 1 : 0});
}

void AppsUsers::setIcon(const QString &path, const QString &file)
{
    callUser(path, u"SetIconFile"_s, {file});
}

void AppsUsers::setPassword(const QString &path, const QString &password)
{
    const QString hash = hashPassword(password);
    if (hash.isEmpty()) {
        finish(u"crypt"_s);
        return;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(accounts, path, accounts + u".User"_s, u"SetPassword"_s);
    msg.setArguments({hash, QString()});
    msg.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, path](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        finish(w->isError() ? w->error().message() : QString());
        if (!w->isError()) Q_EMIT passwordSet(path);
    });
}

void AppsUsers::createUser(const QString &name, const QString &realName, bool admin, const QString &password)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(accounts, u"/org/freedesktop/Accounts"_s, accounts, u"CreateUser"_s);
    msg.setArguments({name, realName, admin ? 1 : 0});
    msg.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, password](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QDBusObjectPath> reply = *w;
        if (reply.isError()) {
            finish(reply.error().message());
            return;
        }
        if (!password.isEmpty()) setPassword(reply.value().path(), password);
        else finish({});
    });
}

void AppsUsers::deleteUser(qlonglong uid, bool removeFiles)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(accounts, u"/org/freedesktop/Accounts"_s, accounts, u"DeleteUser"_s);
    msg.setArguments({uid, removeFiles});
    msg.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, uid](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QString error = w->isError() ? (w->error().message().isEmpty() ? w->error().name() : w->error().message()) : QString();
        finish(error);
        Q_EMIT userDeleteFinished(uid, error.isEmpty(), error);
    });
}

QString AppsUsers::suggestName(const QString &realName) const
{
    QString n = realName.normalized(QString::NormalizationForm_KD).toLower();
    n.remove(QRegularExpression(u"[^a-z0-9_-]"_s));
    while (!n.isEmpty() && !n.at(0).isLetter()) n.remove(0, 1);
    return n.left(32);
}

bool AppsUsers::nameValid(const QString &name) const
{
    static const QRegularExpression valid(u"^[a-z_][a-z0-9_-]{0,31}$"_s);
    if (!valid.match(name).hasMatch()) return false;
    // against the list of the last users() call: no blocking calls per key press
    if (!m_namesKnown) users();
    return !m_names.contains(name);
}

QStringList AppsUsers::avatars() const
{
    QStringList out;
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"plasma/avatars"_s, QStandardPaths::LocateDirectory)) {
        for (const QString &f : QDir(dir).entryList({u"*.png"_s, u"*.jpg"_s, u"*.svg"_s}, QDir::Files, QDir::Name)) out << dir + u'/' + f;
    }
    return out;
}

QString AppsUsers::initialsPicture(const QString &name, const QString &color) const
{
    const QStringList words = name.split(u' ', Qt::SkipEmptyParts);
    QString initials;
    for (const QString &w : words) {
        if (initials.size() < 2) initials += w.at(0).toUpper();
    }
    QImage image(512, 512, QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QPainter p(&image);
    p.setRenderHint(QPainter::Antialiasing);
    const QColor bg(color);
    p.setBrush(bg);
    p.setPen(Qt::NoPen);
    p.drawEllipse(image.rect());
    QFont font;
    font.setPixelSize(200);
    font.setWeight(QFont::DemiBold);
    p.setFont(font);
    p.setPen(bg.lightnessF() > 0.6 ? QColor(0x23, 0x26, 0x29) : QColor(Qt::white));
    p.drawText(image.rect(), Qt::AlignCenter, initials);
    p.end();
    // one file per user, initials and colour (the picture is the same for the
    // same input): clicking again reuses it instead of leaving another file in /tmp
    const QByteArray key = QCryptographicHash::hash((initials + u'|' + bg.name()).toUtf8(), QCryptographicHash::Sha1).toHex().left(12);
    QSaveFile file(QDir::tempPath() + u"/rebreeze-avatar-"_s + QString::number(getuid()) + u'-' + QString::fromLatin1(key) + u".png"_s);
    if (!file.open(QIODevice::WriteOnly)) return {};
    image.save(&file, "PNG");
    if (!file.commit()) return {};
    return file.fileName();
}

QStringList AppsUsers::fingers(const QString &user) const
{
    if (m_device.isEmpty()) return {};
    const QDBusMessage reply = blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"ListEnrolledFingers"_s, {user});
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    return reply.arguments().first().toStringList();
}

void AppsUsers::enroll(const QString &user, const QString &finger)
{
    if (m_device.isEmpty() || m_enrolling) return;
    QDBusMessage claim = blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"Claim"_s, {user});
    if (claim.type() == QDBusMessage::ErrorMessage) {
        m_status = claim.errorMessage();
        Q_EMIT enrollChanged();
        return;
    }
    const QVariantMap props = allProps(fprint, m_device, u"net.reactivated.Fprint.Device"_s);
    m_stages = props.value(u"num-enroll-stages"_s, 5).toInt();
    m_stage = 0;
    m_status = props.value(u"scan-type"_s).toString() == u"swipe" ? u"swipe"_s : u"press"_s;
    const QDBusMessage start = blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"EnrollStart"_s, {finger});
    if (start.type() == QDBusMessage::ErrorMessage) {
        m_status = start.errorMessage();
        blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"Release"_s);
        Q_EMIT enrollChanged();
        return;
    }
    m_enrolling = true;
    Q_EMIT enrollChanged();
}

void AppsUsers::onEnrollStatus(const QString &result, bool done)
{
    if (!m_enrolling) return;
    if (result == u"enroll-stage-passed") ++m_stage;
    m_status = result;
    if (done) {
        if (result == u"enroll-completed") m_stage = m_stages;
        blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"EnrollStop"_s);
        blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"Release"_s);
        m_enrolling = false;
        ++m_revision;
        Q_EMIT changed();
    }
    Q_EMIT enrollChanged();
}

void AppsUsers::stopEnrolling()
{
    if (!m_enrolling) return;
    blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"EnrollStop"_s);
    blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"Release"_s);
    m_enrolling = false;
    m_status.clear();
    Q_EMIT enrollChanged();
}

void AppsUsers::deleteFinger(const QString &user, const QString &finger)
{
    if (m_device.isEmpty()) return;
    blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"Claim"_s, {user});
    const QDBusMessage r = blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"DeleteEnrolledFinger"_s, {finger});
    blockingCall(fprint, m_device, u"net.reactivated.Fprint.Device"_s, u"Release"_s);
    finish(r.type() == QDBusMessage::ErrorMessage ? r.errorMessage() : QString());
}
