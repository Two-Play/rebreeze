/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "devicescolord.h"
#include "registry.h"

#include <KLocalizedString>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QTimer>
#include <QtEndian>

#include <cmath>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DevicesColord)

namespace
{
const QString service = u"org.freedesktop.ColorManager"_s;
const QString root = u"/org/freedesktop/ColorManager"_s;
const QString deviceIface = u"org.freedesktop.ColorManager.Device"_s;
const QString profileIface = u"org.freedesktop.ColorManager.Profile"_s;

QString userIcc()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/icc"_s;
}

QVariantMap allProps(const QString &path, const QString &iface)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"GetAll"_s);
    msg << iface;
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    QVariantMap out;
    reply.arguments().first().value<QDBusArgument>() >> out;
    return out;
}

QList<QDBusObjectPath> paths(const QVariant &v)
{
    QList<QDBusObjectPath> out;
    if (v.canConvert<QDBusArgument>()) v.value<QDBusArgument>() >> out;
    else out = v.value<QList<QDBusObjectPath>>();
    return out;
}

QStringList pathStrings(const QList<QDBusObjectPath> &list)
{
    QStringList out;
    for (const QDBusObjectPath &p : list) out << p.path();
    return out;
}

QList<QDBusObjectPath> listCall(const QString &method)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, root, service, method);
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    return paths(reply.arguments().first());
}

QVariantMap stringMap(const QVariant &v)
{
    QMap<QString, QString> m;
    if (v.canConvert<QDBusArgument>()) v.value<QDBusArgument>() >> m;
    QVariantMap out;
    for (auto it = m.cbegin(); it != m.cend(); ++it) out.insert(it.key(), it.value());
    return out;
}
}

DevicesColord::DevicesColord(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<QMap<QString, QString>>();
    auto bus = QDBusConnection::systemBus();
    for (const char *sig : {"DeviceAdded", "DeviceRemoved", "DeviceChanged", "ProfileAdded", "ProfileRemoved", "ProfileChanged"})
        bus.connect(service, root, service, QString::fromLatin1(sig), this, SLOT(changedLater()));
    refresh();
}

void DevicesColord::changedLater()
{
    if (m_pending) return;
    m_pending = true;
    QTimer::singleShot(200, this, [this] {
        m_pending = false;
        refresh();
    });
}

void DevicesColord::refresh()
{
    m_devices.clear();
    m_profiles.clear();
    QDBusMessage ping = QDBusMessage::createMethodCall(service, root, u"org.freedesktop.DBus.Peer"_s, u"Ping"_s);
    m_available = QDBusConnection::systemBus().call(ping, QDBus::Block, 3000).type() == QDBusMessage::ReplyMessage;
    if (!m_available) {
        Q_EMIT changed();
        return;
    }
    const QString user = QFileInfo(userIcc()).canonicalFilePath();
    for (const QDBusObjectPath &p : listCall(u"GetProfiles"_s)) {
        const QVariantMap d = allProps(p.path(), profileIface);
        if (d.isEmpty()) continue;
        const QString file = d.value(u"Filename"_s).toString();
        const QString dir = QFileInfo(file).absoluteDir().canonicalPath();
        m_profiles << QVariantMap{{u"object"_s, p.path()},
                                  {u"id"_s, d.value(u"ProfileId"_s)},
                                  {u"title"_s, d.value(u"Title"_s).toString().isEmpty() ? QFileInfo(file).completeBaseName() : d.value(u"Title"_s)},
                                  {u"filename"_s, file},
                                  {u"kind"_s, d.value(u"Kind"_s)},
                                  {u"colorspace"_s, d.value(u"Colorspace"_s)},
                                  {u"created"_s, d.value(u"Created"_s).toLongLong() * 1000},
                                  {u"systemWide"_s, d.value(u"IsSystemWide"_s).toBool()},
                                  {u"removable"_s, !user.isEmpty() && dir == user},
                                  {u"hasVcgt"_s, d.value(u"HasVcgt"_s).toBool()},
                                  {u"qualifier"_s, d.value(u"Qualifier"_s)},
                                  {u"scope"_s, d.value(u"Scope"_s)},
                                  {u"warnings"_s, d.value(u"Warnings"_s).toStringList()},
                                  {u"metadata"_s, stringMap(d.value(u"Metadata"_s))}};
    }
    for (const QDBusObjectPath &p : listCall(u"GetDevices"_s)) {
        const QVariantMap d = allProps(p.path(), deviceIface);
        if (d.isEmpty()) continue;
        const QString vendor = d.value(u"Vendor"_s).toString();
        QString model = d.value(u"Model"_s).toString();
        QString title = model.startsWith(vendor) || vendor.isEmpty() ? model : vendor + u' ' + model;
        if (title.trimmed().isEmpty()) title = d.value(u"DeviceId"_s).toString();
        m_devices << QVariantMap{{u"object"_s, p.path()},
                                 {u"id"_s, d.value(u"DeviceId"_s)},
                                 {u"kind"_s, d.value(u"Kind"_s)},
                                 {u"title"_s, title},
                                 {u"model"_s, model},
                                 {u"vendor"_s, vendor},
                                 {u"serial"_s, d.value(u"Serial"_s)},
                                 {u"enabled"_s, d.value(u"Enabled"_s).toBool()},
                                 {u"colorspace"_s, d.value(u"Colorspace"_s)},
                                 {u"mode"_s, d.value(u"Mode"_s)},
                                 {u"scope"_s, d.value(u"Scope"_s)},
                                 {u"profiles"_s, pathStrings(paths(d.value(u"Profiles"_s)))}};
    }
    Q_EMIT changed();
}

void DevicesColord::call(const QString &action, const QString &path, const QString &iface, const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, iface, method);
    msg.setArguments(args);
    msg.setInteractiveAuthorizationAllowed(true);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, action] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        refresh();
        Q_EMIT done(action, reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage() : QString());
    });
}

void DevicesColord::assign(const QString &device, const QString &profile)
{
    // "hard": chosen by the user (not guessed by colord)
    call(u"assign"_s, device, deviceIface, u"AddProfile"_s, {u"hard"_s, QVariant::fromValue(QDBusObjectPath(profile))});
}

void DevicesColord::makeDefault(const QString &device, const QString &profile)
{
    call(u"default"_s, device, deviceIface, u"MakeProfileDefault"_s, {QVariant::fromValue(QDBusObjectPath(profile))});
}

void DevicesColord::unassign(const QString &device, const QString &profile)
{
    call(u"unassign"_s, device, deviceIface, u"RemoveProfile"_s, {QVariant::fromValue(QDBusObjectPath(profile))});
}

void DevicesColord::setEnabled(const QString &device, bool enabled)
{
    call(u"enabled"_s, device, deviceIface, u"SetEnabled"_s, {enabled});
}

QString DevicesColord::importFile(const QString &path)
{
    QFile in(path);
    if (!in.open(QIODevice::ReadOnly)) return i18n("The file cannot be read.");
    const QByteArray data = in.readAll();
    // an ICC profile has "acsp" at byte 36
    if (data.size() < 128 || data.mid(36, 4) != "acsp") return i18n("This is not an ICC colour profile.");
    QDir().mkpath(userIcc());
    const QString dest = userIcc() + u'/' + QFileInfo(path).fileName();
    if (QFileInfo(dest).canonicalFilePath() != QFileInfo(path).canonicalFilePath()) {
        if (QFile::exists(dest)) return i18n("A profile with this file name is already imported.");
        if (!QFile::copy(path, dest)) return i18n("The file could not be copied.");
    }
    // like colord-kde: given to colord by an open file (colord cannot read
    // the home folder), id from the file's checksum
    QFile file(dest);
    if (!file.open(QIODevice::ReadOnly)) return i18n("The file cannot be read.");
    const QString id = u"icc-"_s + QString::fromLatin1(QCryptographicHash::hash(data, QCryptographicHash::Md5).toHex());
    QMap<QString, QString> props{{u"Filename"_s, dest}, {u"FILE_checksum"_s, id.mid(4)}};
    QDBusMessage msg = QDBusMessage::createMethodCall(service, root, service, u"CreateProfileWithFd"_s);
    msg << id << u"temp"_s << QVariant::fromValue(QDBusUnixFileDescriptor(file.handle())) << QVariant::fromValue(props);
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 10000);
    refresh();
    // colord-kde's watcher may have been quicker: then it exists already
    if (reply.type() == QDBusMessage::ErrorMessage && !reply.errorName().contains(u"AlreadyExists"_s)) return reply.errorMessage();
    return {};
}

void DevicesColord::removeProfile(const QString &profile)
{
    for (const QVariant &p : std::as_const(m_profiles)) {
        const QVariantMap m = p.toMap();
        if (m.value(u"object"_s).toString() != profile || !m.value(u"removable"_s).toBool()) continue;
        QFile::remove(m.value(u"filename"_s).toString());
        call(u"remove"_s, root, service, u"DeleteProfile"_s, {QVariant::fromValue(QDBusObjectPath(profile))});
        return;
    }
}

void DevicesColord::installSystemWide(const QString &profile)
{
    call(u"install"_s, profile, profileIface, u"InstallSystemWide"_s, {});
}

namespace
{
// big-endian numbers of an ICC file, 0 outside of it
quint32 be32(const QByteArray &d, qsizetype at)
{
    return at >= 0 && at + 4 <= d.size() ? qFromBigEndian<quint32>(d.constData() + at) : 0;
}
quint16 be16(const QByteArray &d, qsizetype at)
{
    return at >= 0 && at + 2 <= d.size() ? qFromBigEndian<quint16>(d.constData() + at) : 0;
}
double s15f16(const QByteArray &d, qsizetype at)
{
    return qint32(be32(d, at)) / 65536.0;
}
QString latin(const QByteArray &d, qsizetype at, qsizetype max)
{
    if (at < 0 || at >= d.size()) return {};
    const QByteArray part = d.mid(at, max);
    const qsizetype end = part.indexOf('\0');
    return QString::fromLatin1(end < 0 ? part : part.left(end)).trimmed();
}

// the text of a 'desc' (ICC 2), 'mluc' (ICC 4) or 'text' tag; English
// or the first language
QString tagText(const QByteArray &d, qsizetype at, qsizetype size)
{
    const QByteArray type = d.mid(at, 4);
    if (type == "desc") return latin(d, at + 12, qMin<qsizetype>(be32(d, at + 8), size - 12));
    if (type == "text") return latin(d, at + 8, size - 8);
    if (type == "mluc") {
        const quint32 count = be32(d, at + 8), recSize = be32(d, at + 12);
        QString first;
        for (quint32 i = 0; i < count && i < 100; ++i) {
            const qsizetype rec = at + 16 + qsizetype(i) * recSize;
            const quint32 len = be32(d, rec + 4), off = be32(d, rec + 8);
            if (off + len > quint64(size) || at + off + len > quint64(d.size())) continue;
            QString t;
            for (quint32 k = 0; k + 1 < len; k += 2) t += QChar(be16(d, at + off + k));
            if (d.mid(rec, 2) == "en") return t.trimmed();
            if (first.isEmpty()) first = t.trimmed();
        }
        return first;
    }
    return {};
}

// CIE Lab (D50) → sRGB, the way colour pickers show a named colour
QString labToHex(double L, double a, double b)
{
    auto f = [](double t) { return t > 6.0 / 29 ? t * t * t : 3 * (6.0 / 29) * (6.0 / 29) * (t - 4.0 / 29); };
    const double fy = (L + 16) / 116;
    const double X = 0.9642 * f(fy + a / 500), Y = f(fy), Z = 0.8249 * f(fy - b / 200);
    // XYZ (D50) → linear sRGB (Bradford-adapted, Lindbloom)
    const double rgb[3] = {3.1338561 * X - 1.6168667 * Y - 0.4906146 * Z,
                           -0.9787684 * X + 1.9161415 * Y + 0.0334540 * Z,
                           0.0719453 * X - 0.2289914 * Y + 1.4052427 * Z};
    QString out = u"#"_s;
    for (double c : rgb) {
        c = qBound(0.0, c, 1.0);
        c = c <= 0.0031308 ? 12.92 * c : 1.055 * std::pow(c, 1 / 2.4) - 0.055;
        out += QString::number(qRound(c * 255), 16).rightJustified(2, u'0');
    }
    return out;
}
}

QVariantMap DevicesColord::fileInfo(const QString &filename) const
{
    QFile f(filename);
    // profiles are small; named colour lists can be a few MB
    if (!f.open(QIODevice::ReadOnly) || f.size() > 64 * 1024 * 1024) return {};
    const QByteArray d = f.readAll();
    if (d.size() < 132 || d.mid(36, 4) != "acsp") return {};
    QVariantMap out;
    const int major = quint8(d[8]);
    out[u"version"_s] = u"%1.%2"_s.arg(major).arg(quint8(d[9]) >> 4);
    out[u"size"_s] = qint64(d.size());
    const bool labPcs = d.mid(20, 4) == "Lab ";
    const quint32 tags = qMin<quint32>(be32(d, 128), 200);
    for (quint32 i = 0; i < tags; ++i) {
        const qsizetype e = 132 + qsizetype(i) * 12;
        const QByteArray sig = d.mid(e, 4);
        const qsizetype at = be32(d, e + 4), size = be32(d, e + 8);
        if (at + size > d.size()) continue;
        if (sig == "desc") out[u"description"_s] = tagText(d, at, size);
        else if (sig == "dmdd") out[u"model"_s] = tagText(d, at, size);
        else if (sig == "cprt") out[u"copyright"_s] = tagText(d, at, size);
        else if (sig == "wtpt" && d.mid(at, 4) == "XYZ ") {
            // correlated colour temperature (McCamy)
            const double X = s15f16(d, at + 8), Y = s15f16(d, at + 12), Z = s15f16(d, at + 16);
            const double sum = X + Y + Z;
            if (sum > 0) {
                const double x = X / sum, y = Y / sum;
                const double n = (x - 0.3320) / (0.1858 - y);
                out[u"whitePoint"_s] = qRound((449 * n * n * n + 3525 * n * n + 6823.3 * n + 5520.33) / 10) * 10;
            }
        } else if (sig == "ncl2" && d.mid(at, 4) == "ncl2") {
            const quint32 count = qMin<quint32>(be32(d, at + 12), 100000), devCoords = qMin<quint32>(be32(d, at + 16), 15);
            const QString prefix = latin(d, at + 20, 32), suffix = latin(d, at + 52, 32);
            const qsizetype entry = 32 + 6 + 2 * qsizetype(devCoords);
            QVariantList colors;
            for (quint32 k = 0; k < count; ++k) {
                const qsizetype p = at + 84 + qsizetype(k) * entry;
                if (p + entry > at + size) break;
                const quint16 v0 = be16(d, p + 32), v1 = be16(d, p + 34), v2 = be16(d, p + 36);
                double L, a, b;
                if (labPcs) {
                    // ICC 2 profiles use the older 16-bit Lab numbers
                    const double full = major >= 4 ? 65535.0 : 65280.0;
                    L = v0 * 100.0 / full;
                    a = v1 * 255.0 / full - 128;
                    b = v2 * 255.0 / full - 128;
                } else {
                    // XYZ → Lab first
                    auto g = [](double t) { return t > 0.008856 ? std::cbrt(t) : 7.787 * t + 16.0 / 116; };
                    const double fx = g(v0 / 32768.0 / 0.9642), fy = g(v1 / 32768.0), fz = g(v2 / 32768.0 / 0.8249);
                    L = 116 * fy - 16;
                    a = 500 * (fx - fy);
                    b = 200 * (fy - fz);
                }
                colors << QVariantMap{{u"name"_s, (prefix + latin(d, p, 32) + suffix).trimmed()},
                                      {u"color"_s, labToHex(L, a, b)},
                                      {u"values"_s, u"L %1  a %2  b %3"_s.arg(L, 0, 'f', 1).arg(a, 0, 'f', 1).arg(b, 0, 'f', 1)}};
            }
            out[u"namedColors"_s] = colors;
        }
    }
    return out;
}

QVariantMap DevicesColord::calibration(const QString &deviceKind) const
{
    // the same rules and words as colord-kde
    bool anySensor = false, printerSensor = false;
    for (const QDBusObjectPath &p : listCall(u"GetSensors"_s)) {
        anySensor = true;
        const QVariantMap s = allProps(p.path(), u"org.freedesktop.ColorManager.Sensor"_s);
        if (s.value(u"Capabilities"_s).toStringList().contains(u"printer"_s)) printerSensor = true;
    }
    QString tool;
    for (const QString &app : {u"displaycal"_s, u"DisplayCAL"_s, u"displaycal-apply-profiles"_s}) {
        if (!QStandardPaths::findExecutable(app).isEmpty()) {
            tool = app == u"displaycal-apply-profiles"_s ? u"displaycal"_s : app;
            break;
        }
    }
    bool possible = false;
    QString text;
    if (deviceKind != u"display"_s && deviceKind != u"printer"_s) {
        text = i18n("Devices of this kind cannot be calibrated here.");
    } else if (!anySensor) {
        text = i18n("No measuring instrument (colorimeter) found. To calibrate, plug one in and switch it on.");
    } else if (deviceKind == u"printer"_s && !printerSensor) {
        text = i18n("The measuring instrument cannot measure printouts.");
    } else {
        possible = true;
        text = tool.isEmpty() ? i18n("A measuring instrument is ready. Calibrate with DisplayCAL (install it from the Store).")
                              : i18n("A measuring instrument is ready. Calibrate with DisplayCAL; it adds the new profile here.");
    }
    return {{u"possible"_s, possible}, {u"text"_s, text}, {u"tool"_s, tool}};
}
