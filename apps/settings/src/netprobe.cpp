// SPDX-License-Identifier: GPL-2.0-or-later
#include "netprobe.h"
#include "registry.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QLibrary>
#include <QPointer>

#include <fcntl.h>
#include <thread>
#include <unistd.h>

REBREEZE_SINGLETON(NetProbe)

namespace
{
QLibrary *loadFirst(const QString &name, const QList<int> &versions)
{
    for (int v : versions) {
        auto *lib = new QLibrary(name, v);
        if (lib->load())
            return lib;
        delete lib;
    }
    auto *lib = new QLibrary(name);
    if (lib->load())
        return lib;
    delete lib;
    return nullptr;
}

// a VA-API device with an H.264 encoder (Main or Constrained Baseline,
// full or low-power slice encoding), like KPipeWire's VaapiUtils
bool vaapiEncodesH264()
{
    using GetDisplayDRM = void *(*)(int);
    using Initialize = int (*)(void *, int *, int *);
    using Terminate = int (*)(void *);
    using MaxEntrypoints = int (*)(void *);
    using QueryEntrypoints = int (*)(void *, int, int *, int *);
    QLibrary *va = loadFirst(QStringLiteral("va"), {2});
    QLibrary *drm = loadFirst(QStringLiteral("va-drm"), {2});
    bool found = false;
    if (va && drm) {
        auto getDisplay = reinterpret_cast<GetDisplayDRM>(drm->resolve("vaGetDisplayDRM"));
        auto init = reinterpret_cast<Initialize>(va->resolve("vaInitialize"));
        auto term = reinterpret_cast<Terminate>(va->resolve("vaTerminate"));
        auto maxEntry = reinterpret_cast<MaxEntrypoints>(va->resolve("vaMaxNumEntrypoints"));
        auto query = reinterpret_cast<QueryEntrypoints>(va->resolve("vaQueryConfigEntrypoints"));
        const auto nodes = QDir(QStringLiteral("/dev/dri")).entryList({QStringLiteral("renderD*")}, QDir::System);
        for (const QString &node : nodes) {
            if (found || !getDisplay || !init || !term || !maxEntry || !query)
                break;
            const int fd = ::open(QByteArray("/dev/dri/" + node.toLatin1()).constData(), O_RDWR | O_CLOEXEC);
            if (fd < 0)
                continue;
            if (void *dpy = getDisplay(fd)) {
                int major = 0, minor = 0;
                if (init(dpy, &major, &minor) == 0) {
                    const int n = maxEntry(dpy);
                    QList<int> entries(qMax(n, 1));
                    // VAProfileH264Main = 6, VAProfileH264ConstrainedBaseline = 13
                    for (int profile : {6, 13}) {
                        int count = 0;
                        if (query(dpy, profile, entries.data(), &count) != 0)
                            continue;
                        for (int i = 0; i < count; ++i)
                            // VAEntrypointEncSlice = 6, VAEntrypointEncSliceLP = 8
                            if (entries[i] == 6 || entries[i] == 8)
                                found = true;
                    }
                    term(dpy);
                }
            }
            ::close(fd);
        }
    }
    delete va;
    delete drm;
    return found;
}
}

NetProbe::NetProbe(QObject *parent)
    : QObject(parent)
{
    probeH264();
}

void NetProbe::probeH264()
{
    if (m_running)
        return;
    m_running = true;
    QPointer<NetProbe> self(this);
    std::thread([self] {
        QStringList encoders;
        using FindEncoder = const void *(*)(const char *);
        if (QLibrary *av = loadFirst(QStringLiteral("avcodec"), {63, 62, 61, 60, 59})) {
            if (auto find = reinterpret_cast<FindEncoder>(av->resolve("avcodec_find_encoder_by_name"))) {
                for (const char *name : {"libx264", "libopenh264"})
                    if (find(name))
                        encoders << QString::fromLatin1(name);
                if (find("h264_vaapi") && vaapiEncodesH264())
                    encoders << QStringLiteral("h264_vaapi");
            }
            // stays loaded: unloading FFmpeg from a thread is not worth the risk
        }
        QMetaObject::invokeMethod(qApp, [self, encoders] {
            if (!self)
                return;
            self->m_running = false;
            self->m_encoders = encoders;
            self->m_h264 = encoders.isEmpty() ? Unsupported : Supported;
            Q_EMIT self->h264Changed();
        });
    }).detach();
}

namespace
{
QVariant systemProp(const QString &service, const QString &path, const QString &iface, const QString &name)
{
    QDBusMessage m = QDBusMessage::createMethodCall(service, path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    m << iface << name;
    const QDBusMessage r = QDBusConnection::systemBus().call(m, QDBus::Block, 2000);
    if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty())
        return {};
    return r.arguments().first().value<QDBusVariant>().variant();
}

QStringList objectPaths(const QVariant &v)
{
    QStringList out;
    if (v.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = v.value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            QDBusObjectPath p;
            arg >> p;
            out << p.path();
        }
        arg.endArray();
    } else {
        for (const QVariant &p : v.toList())
            out << p.value<QDBusObjectPath>().path();
    }
    return out;
}

QVariantMap stringVariantMap(const QVariant &v)
{
    if (!v.canConvert<QDBusArgument>())
        return v.toMap();
    QVariantMap out;
    const QDBusArgument arg = v.value<QDBusArgument>();
    arg >> out;
    return out;
}

qlonglong sysCounter(const QString &iface, const char *name)
{
    if (iface.isEmpty() || iface.contains(u'/'))
        return -1;
    QFile f(QStringLiteral("/sys/class/net/%1/statistics/%2").arg(iface, QLatin1String(name)));
    if (!f.open(QIODevice::ReadOnly))
        return -1;
    bool ok = false;
    const qlonglong n = f.readAll().trimmed().toLongLong(&ok);
    return ok ? n : -1;
}
}

QVariantList NetProbe::mobileDataUsage() const
{
    const QString nm = QStringLiteral("org.freedesktop.NetworkManager");
    const QString mm = QStringLiteral("org.freedesktop.ModemManager1");
    QVariantList out;
    QDBusMessage m = QDBusMessage::createMethodCall(nm, QStringLiteral("/org/freedesktop/NetworkManager"), nm, QStringLiteral("GetDevices"));
    const QDBusMessage r = QDBusConnection::systemBus().call(m, QDBus::Block, 2000);
    if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty())
        return out;
    for (const QString &dev : objectPaths(r.arguments().first())) {
        const QString devIface = nm + QStringLiteral(".Device");
        // NM_DEVICE_TYPE_MODEM
        if (systemProp(nm, dev, devIface, QStringLiteral("DeviceType")).toUInt() != 8)
            continue;
        QString ip = systemProp(nm, dev, devIface, QStringLiteral("IpInterface")).toString();
        const QString modem = systemProp(nm, dev, devIface, QStringLiteral("Udi")).toString();
        qlonglong duration = -1, totalRx = -1, totalTx = -1, totalDuration = -1;
        if (modem.startsWith(QStringLiteral("/org/freedesktop/ModemManager1/"))) {
            const QStringList bearers = objectPaths(systemProp(mm, modem, mm + QStringLiteral(".Modem"), QStringLiteral("Bearers")));
            for (const QString &b : bearers) {
                const QString bIface = mm + QStringLiteral(".Bearer");
                const QVariantMap st = stringVariantMap(systemProp(mm, b, bIface, QStringLiteral("Stats")));
                if (st.isEmpty())
                    continue;
                auto add = [&st](qlonglong &sum, const char *key) {
                    const QVariant v = st.value(QLatin1String(key));
                    if (v.isValid())
                        sum = qMax<qlonglong>(sum, 0) + v.toLongLong();
                };
                add(duration, "duration");
                add(totalRx, "total-rx-bytes");
                add(totalTx, "total-tx-bytes");
                add(totalDuration, "total-duration");
                if (ip.isEmpty() && systemProp(mm, b, bIface, QStringLiteral("Connected")).toBool())
                    ip = systemProp(mm, b, bIface, QStringLiteral("Interface")).toString();
            }
        }
        out << QVariantMap{{QStringLiteral("iface"), ip},
                           {QStringLiteral("modem"), modem},
                           {QStringLiteral("rx"), sysCounter(ip, "rx_bytes")},
                           {QStringLiteral("tx"), sysCounter(ip, "tx_bytes")},
                           {QStringLiteral("duration"), duration},
                           {QStringLiteral("totalRx"), totalRx},
                           {QStringLiteral("totalTx"), totalTx},
                           {QStringLiteral("totalDuration"), totalDuration}};
    }
    return out;
}
