// SPDX-License-Identifier: GPL-2.0-or-later
#include "system.h"
#include "common.h"
#include "testhooks.h"

#include <KColorSchemeManager>
#include <KColorSchemeModel>
#include <KLocalizedString>

#include <Solid/Device>
#include <Solid/DeviceNotifier>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>
#include <Solid/StorageVolume>

#include <QAbstractItemModel>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDesktopServices>
#include <QDir>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QFileInfo>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTimer>
#include <QUrl>

using namespace Qt::StringLiterals;

namespace
{
System *s_instance = nullptr;
const QString kNotifications = u"org.freedesktop.Notifications"_s;
const QString kNotificationsPath = u"/org/freedesktop/Notifications"_s;

QVariant systemProperty(const QString &service, const QString &path, const QString &iface, const QString &name)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    msg << iface << name;
    const QDBusReply<QVariant> reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 2000);
    return reply.isValid() ? reply.value() : QVariant();
}
}

System::System(QObject *parent)
    : QObject(parent)
{
    s_instance = this;
}

System *System::instance()
{
    return s_instance;
}

bool System::test() const
{
    return Backup::testMode();
}

bool System::onBattery() const
{
    if (Backup::testMode()) return m_fakeBattery;
    return systemProperty(u"org.freedesktop.UPower"_s, u"/org/freedesktop/UPower"_s, u"org.freedesktop.UPower"_s, u"OnBattery"_s).toBool();
}

void System::setOnBattery(bool v)
{
    if (!Backup::testMode() || v == m_fakeBattery) return;
    m_fakeBattery = v;
    Q_EMIT powerChanged();
}

bool System::metered() const
{
    if (Backup::testMode()) return m_fakeMetered;
    // NMMetered: 1 yes, 3 guessed yes
    const uint m = systemProperty(u"org.freedesktop.NetworkManager"_s, u"/org/freedesktop/NetworkManager"_s,
                                  u"org.freedesktop.NetworkManager"_s, u"Metered"_s)
                       .toUInt();
    return m == 1 || m == 3;
}

void System::setMetered(bool v)
{
    if (!Backup::testMode() || v == m_fakeMetered) return;
    m_fakeMetered = v;
    Q_EMIT powerChanged();
}

bool System::backgroundInstalled() const
{
    const QString units = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/systemd/user/"_s;
    return QFileInfo::exists(units + u"rebreeze-backup.timer"_s);
}

void System::notify(const QString &summary, const QString &body, const QString &icon, int urgency)
{
    m_sent << QVariantMap{{u"summary"_s, summary}, {u"body"_s, body}, {u"urgency"_s, urgency}, {u"time"_s, Backup::now()}};
    Q_EMIT sentChanged();
    QVariantMap hints{{u"urgency"_s, QVariant::fromValue(uchar(std::clamp(urgency, 0, 2)))},
                      {u"desktop-entry"_s, u"org.kde.rebreeze.backup"_s}};
    QDBusMessage msg = QDBusMessage::createMethodCall(kNotifications, kNotificationsPath, kNotifications, u"Notify"_s);
    msg << i18n("Backup") << uint(0) << icon << summary << body << QStringList() << hints << -1;
    // never start a server (a test bus would wait for Plasma)
    msg.setAutoStartService(false);
    QDBusConnection::sessionBus().call(msg, QDBus::Block, 2000);
}

void System::applyTheme(const QString &theme)
{
    KColorSchemeManager *manager = KColorSchemeManager::instance();
    manager->setAutosaveChanges(false);
    if (theme != u"light" && theme != u"dark") {
        manager->activateSchemeId(QString());
        return;
    }
    const QStringList wanted = theme == u"light" ? QStringList{u"ReBreezeEisblauLight"_s, u"BreezeLight"_s, u"BreezeClassic"_s}
                                                 : QStringList{u"ReBreezeEisblau"_s, u"BreezeDark"_s};
    const QAbstractItemModel *model = manager->model();
    QStringList ids;
    for (int i = 0; i < model->rowCount(); ++i) ids << model->index(i, 0).data(KColorSchemeModel::IdRole).toString();
    for (const QString &w : wanted) {
        if (ids.contains(w)) {
            manager->activateSchemeId(w);
            return;
        }
    }
}

void System::activate(QWindow *window)
{
    if (!window) return;
    window->show();
    window->raise();
    window->requestActivate();
}

void System::openFolder(const QString &path)
{
    if (Backup::testMode()) return;
    QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

// ---- drives -----------------------------------------------------------------------

Drives::Drives(QObject *parent)
    : QObject(parent)
{
    if (Backup::testMode()) {
        // "uuid|name|folder;…": fake drives, folders in the scratch folder
        const QStringList fakes = TEST_ENV("REBREEZE_BACKUP_TEST_DRIVES").split(u';', Qt::SkipEmptyParts);
        for (const QString &f : fakes) {
            const QStringList p = f.split(u'|');
            if (p.size() < 3) continue;
            m_fake << QVariantMap{{u"uuid"_s, p[0]}, {u"name"_s, p[1]}, {u"folder"_s, p[2]}};
        }
    } else {
        auto *n = Solid::DeviceNotifier::instance();
        connect(n, &Solid::DeviceNotifier::deviceAdded, this, [this](const QString &udi) {
            fill();
            const Solid::Device d(udi);
            if (const auto *v = d.as<Solid::StorageVolume>()) Q_EMIT plugged(v->uuid());
        });
        connect(n, &Solid::DeviceNotifier::deviceRemoved, this, [this] { fill(); });
    }
    fill();
}

QVariantList Drives::list() const
{
    return m_list;
}

void Drives::fill()
{
    m_list.clear();
    if (Backup::testMode()) {
        for (const QVariant &v : std::as_const(m_fake)) {
            QVariantMap m = v.toMap();
            if (m_unplugged.contains(m.value(u"uuid"_s).toString())) continue;
            const QStorageInfo info(m.value(u"folder"_s).toString());
            m.insert(u"path"_s, m.value(u"folder"_s));
            // a small drive, whatever the scratch folder's disk is
            m.insert(u"size"_s, qint64(64) * 1024 * 1024 * 1024);
            m.insert(u"free"_s, qint64(41) * 1024 * 1024 * 1024);
            m_list << m;
        }
        Q_EMIT changed();
        return;
    }
    const auto devices = Solid::Device::listFromType(Solid::DeviceInterface::StorageVolume);
    for (const Solid::Device &d : devices) {
        const auto *volume = d.as<Solid::StorageVolume>();
        if (!volume || volume->usage() != Solid::StorageVolume::FileSystem || volume->isIgnored()) continue;
        // only drives that come and go: USB disks, card readers
        Solid::Device parent = d.parent();
        while (parent.isValid() && !parent.is<Solid::StorageDrive>()) parent = parent.parent();
        const auto *drive = parent.as<Solid::StorageDrive>();
        if (!drive || !(drive->isHotpluggable() || drive->isRemovable())) continue;
        const auto *access = d.as<Solid::StorageAccess>();
        QVariantMap m{{u"uuid"_s, volume->uuid()},
                      {u"name"_s, !volume->label().isEmpty() ? volume->label() : d.description()},
                      {u"path"_s, access && access->isAccessible() ? access->filePath() : QString()},
                      {u"size"_s, qint64(volume->size())},
                      {u"udi"_s, d.udi()}};
        if (access && access->isAccessible()) m.insert(u"free"_s, QStorageInfo(access->filePath()).bytesAvailable());
        m_list << m;
    }
    Q_EMIT changed();
}

bool Drives::present(const QString &uuid) const
{
    for (const QVariant &v : m_list)
        if (v.toMap().value(u"uuid"_s).toString() == uuid) return true;
    return false;
}

QString Drives::mountPath(const QString &uuid, bool mount)
{
    for (const QVariant &v : std::as_const(m_list)) {
        const QVariantMap m = v.toMap();
        if (m.value(u"uuid"_s).toString() != uuid) continue;
        if (!m.value(u"path"_s).toString().isEmpty() || Backup::testMode() || !mount) return m.value(u"path"_s).toString();
        // mount it through UDisks2, as the file manager does
        Solid::Device d(m.value(u"udi"_s).toString());
        auto *access = d.as<Solid::StorageAccess>();
        if (!access) return {};
        QEventLoop loop;
        connect(access, &Solid::StorageAccess::setupDone, &loop, &QEventLoop::quit);
        QTimer::singleShot(30000, &loop, &QEventLoop::quit);
        access->setup();
        loop.exec();
        fill();
        return access->isAccessible() ? access->filePath() : QString();
    }
    return {};
}

void Drives::simulate(const QString &uuid, bool plugged)
{
    if (!Backup::testMode()) return;
    if (plugged) m_unplugged.removeAll(uuid);
    else if (!m_unplugged.contains(uuid)) m_unplugged << uuid;
    fill();
    if (plugged) Q_EMIT this->plugged(uuid);
}

// ---- tests (a test build only) ----------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS

bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return false;
    QElapsedTimer waited;
    waited.start();
    while (!quick->isExposed() && waited.elapsed() < 3000) QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    if (!quick->isExposed()) return false;
    return quick->grabWindow().save(path);
}

QString TestTools::home() const
{
    return QDir::homePath();
}

bool TestTools::writeFile(const QString &path, const QString &text)
{
    QDir().mkpath(QFileInfo(path).path());
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    f.write(text.toUtf8());
    return true;
}

QString TestTools::readFile(const QString &path) const
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.readAll());
}

bool TestTools::exists(const QString &path) const
{
    return QFileInfo::exists(path);
}

bool TestTools::remove(const QString &path)
{
    // only inside the test home
    if (!path.startsWith(QDir::homePath() + u'/')) return false;
    const QFileInfo fi(path);
    if (fi.isDir() && !fi.isSymLink()) return QDir(path).removeRecursively();
    return QFile::remove(path);
}

QStringList TestTools::listDir(const QString &path) const
{
    return QDir(path).entryList(QDir::AllEntries | QDir::Hidden | QDir::NoDotAndDotDot, QDir::Name);
}

void TestTools::setNow(const QString &iso)
{
    Backup::setNow(QDateTime::fromString(iso, Qt::ISODate));
}

void TestTools::advance(int seconds)
{
    Backup::advance(seconds);
}

QString TestTools::now() const
{
    return Backup::now().toString(Qt::ISODate);
}
#endif
