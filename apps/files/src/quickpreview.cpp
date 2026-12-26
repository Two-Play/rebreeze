/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "quickpreview.h"

#include "testhooks.h"

#include <KWaylandExtras>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFileInfo>
#include <QFuture>
#include <QGuiApplication>
#include <QProcess>
#include <QProcessEnvironment>
#include <QStandardPaths>
#include <QTimer>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.quicklook"_s;
const QString kPath = u"/QuickLook"_s;
const QString kInterface = u"org.kde.rebreeze.QuickLook"_s;
}

QuickPreview::QuickPreview(QObject *parent)
    : QObject(parent)
{
    // the file manager's test (test build only), without REBREEZE_QUICKLOOK: only remembers
    m_fake = !TEST_ENV("REBREEZE_FILES_TEST").isEmpty() && TEST_ENV("REBREEZE_QUICKLOOK").isEmpty();
    if (m_fake) return;
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kInterface, u"shownChanged"_s, this, SLOT(onShownChanged(bool)));
    bus.connect(kService, kPath, kInterface, u"fileChanged"_s, this, SLOT(onFileChanged(QString)));
    // it quit (or crashed): nothing is shown any more
    auto *watcher = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForUnregistration, this);
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] { setOpen(false); });
}

QString QuickPreview::program() const
{
    // the test build runs the program the test names (never a normal build)
    const QString env = TEST_ENV("REBREEZE_QUICKLOOK");
    if (!env.isEmpty()) return env;
    // installed next to the file manager (~/.local/bin is often not in PATH)
    const QString beside = QCoreApplication::applicationDirPath() + u"/rebreeze-quicklook"_s;
    if (QFileInfo(beside).isExecutable()) return beside;
    const QString found = QStandardPaths::findExecutable(u"rebreeze-quicklook"_s);
    if (!found.isEmpty()) return found;
    const QString local = QDir::homePath() + u"/.local/bin/rebreeze-quicklook"_s;
    return QFileInfo(local).isExecutable() ? local : QString();
}

bool QuickPreview::available() const
{
    return m_fake || !program().isEmpty();
}

void QuickPreview::setOpen(bool open)
{
    if (m_open == open) return;
    m_open = open;
    Q_EMIT openChanged();
}

void QuickPreview::toggle(const QList<QUrl> &urls, int index, QWindow *window)
{
    if (urls.isEmpty() && !m_open) return;
    QStringList files;
    for (const QUrl &u : urls) files.append(u.toString());
    index = qBound(0, index, qMax(0, int(files.size()) - 1));
    m_lastRequest = {{u"mode"_s, m_open ? u"hide"_s : u"show"_s}, {u"urls"_s, files}, {u"index"_s, index}};
    Q_EMIT requested();
    if (m_open) {
        setOpen(false);
        if (!m_fake) {
            QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(kService, kPath, kInterface, u"hide"_s));
        }
        return;
    }
    setOpen(true);
    if (m_fake) return;
    // a token, so that KWin lets the preview come to the front
    if (window && QGuiApplication::platformName() == u"wayland"_s) {
        auto done = std::make_shared<bool>(false);
        auto finish = [this, files, index, done](const QString &token) {
            if (*done) return;
            *done = true;
            show(files, index, token);
        };
        KWaylandExtras::xdgActivationToken(window, u"org.kde.rebreeze.quicklook"_s).then(this, finish);
        QTimer::singleShot(500, this, [finish] { finish({}); });
        return;
    }
    show(files, index, QString());
}

void QuickPreview::show(const QStringList &files, int index, const QString &token)
{
    auto bus = QDBusConnection::sessionBus();
    if (bus.interface() && bus.interface()->isServiceRegistered(kService)) {
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, kInterface, u"show"_s);
        msg << files << index << token;
        bus.asyncCall(msg);
        return;
    }
    const QString exe = program();
    if (exe.isEmpty()) {
        setOpen(false);
        return;
    }
    // <file> --list <all>; the command line has a limit, so a very large
    // folder hands over only the files around the current one
    constexpr int kMaxList = 2000;
    QStringList list = files;
    int at = index;
    if (list.size() > kMaxList) {
        const int from = qBound(0, index - kMaxList / 2, int(list.size()) - kMaxList);
        list = list.mid(from, kMaxList);
        at = index - from;
    }
    QProcess process;
    process.setProgram(exe);
    process.setArguments(QStringList{list.at(at), u"--list"_s} + list);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    if (!token.isEmpty()) env.insert(u"XDG_ACTIVATION_TOKEN"_s, token);
    process.setProcessEnvironment(env);
    if (!process.startDetached()) setOpen(false);
}

void QuickPreview::update(const QList<QUrl> &urls, int index)
{
    if (!m_open || urls.isEmpty()) return;
    QStringList files;
    for (const QUrl &u : urls) files.append(u.toString());
    m_lastRequest = {{u"mode"_s, u"update"_s}, {u"urls"_s, files}, {u"index"_s, index}};
    Q_EMIT requested();
    if (m_fake) return;
    QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, kInterface, u"update"_s);
    msg << files << index;
    QDBusConnection::sessionBus().asyncCall(msg);
}

void QuickPreview::onShownChanged(bool shown)
{
    setOpen(shown);
}

void QuickPreview::onFileChanged(const QString &url)
{
    Q_EMIT fileChanged(QUrl(url));
}
