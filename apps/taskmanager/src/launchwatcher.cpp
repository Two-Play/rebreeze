/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "launchwatcher.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KService>
#include <KSharedConfig>

#include <QApplication>
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDialog>
#include <QDialogButtonBox>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QHBoxLayout>
#include <QIcon>
#include <QLabel>
#include <QPlainTextEdit>
#include <QProcess>
#include <QProcessEnvironment>
#include <QPushButton>
#include <QStyle>
#include <QTimer>
#include <QVBoxLayout>

using namespace Qt::StringLiterals;
using LaunchFailure::Reason;

namespace
{
const QString kSystemd = u"org.freedesktop.systemd1"_s;
const QString kManagerPath = u"/org/freedesktop/systemd1"_s;
const QString kUnitPrefix = u"/org/freedesktop/systemd1/unit/app_2d"_s;
const QString kServiceSuffix = u"_2eservice"_s;
const QString kProperties = u"org.freedesktop.DBus.Properties"_s;
const QString kUnitIface = u"org.freedesktop.systemd1.Unit"_s;
const QString kServiceIface = u"org.freedesktop.systemd1.Service"_s;

const QString kNotifications = u"org.freedesktop.Notifications"_s;
const QString kNotificationsPath = u"/org/freedesktop/Notifications"_s;

LaunchFailure::Exit readExit(const QVariantMap &props, LaunchFailure::Exit exit = {})
{
    if (props.contains(u"Result"_s)) exit.result = props.value(u"Result"_s).toString();
    if (props.contains(u"ExecMainCode"_s)) exit.code = props.value(u"ExecMainCode"_s).toInt();
    if (props.contains(u"ExecMainStatus"_s)) exit.status = props.value(u"ExecMainStatus"_s).toInt();
    if (props.contains(u"ExecMainStartTimestampMonotonic"_s)) exit.startUs = props.value(u"ExecMainStartTimestampMonotonic"_s).toULongLong();
    if (props.contains(u"ExecMainExitTimestampMonotonic"_s)) exit.exitUs = props.value(u"ExecMainExitTimestampMonotonic"_s).toULongLong();
    if (props.contains(u"ExecMainStartTimestamp"_s)) exit.startRealUs = props.value(u"ExecMainStartTimestamp"_s).toULongLong();
    if (props.contains(u"ExecMainExitTimestamp"_s)) exit.exitRealUs = props.value(u"ExecMainExitTimestamp"_s).toULongLong();
    return exit;
}

bool enabled()
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"rebreeze-taskmanagerrc"_s);
    config->reparseConfiguration();
    return config->group(u"General"_s).readEntry("LaunchWatchEnabled", true);
}
}

LaunchWatcher::LaunchWatcher(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    // all units' PropertiesChanged; the slot keeps only app-*.service
    bus.connect(kSystemd, QString(), kProperties, u"PropertiesChanged"_s, this,
                SLOT(propertiesChanged(QString, QVariantMap, QStringList, QDBusMessage)));
    // systemd only sends unit signals while someone is subscribed (ends
    // by itself when this process goes away)
    bus.asyncCall(QDBusMessage::createMethodCall(kSystemd, kManagerPath, u"org.freedesktop.systemd1.Manager"_s, u"Subscribe"_s));

    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"ActionInvoked"_s, this, SLOT(actionInvoked(uint, QString)));
    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"ActivationToken"_s, this, SLOT(activationToken(uint, QString)));
    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"NotificationClosed"_s, this, SLOT(notificationClosed(uint, uint)));
}

void LaunchWatcher::propertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &, const QDBusMessage &msg)
{
    const QString path = msg.path();
    if (!path.startsWith(kUnitPrefix) || !path.endsWith(kServiceSuffix)) return;

    if (interface == kServiceIface) {
        // comes right before the unit's new ActiveState
        m_exits[path] = readExit(changed, m_exits.value(path));
        return;
    }
    if (interface != kUnitIface || !changed.contains(u"ActiveState"_s)) return;

    const QString state = changed.value(u"ActiveState"_s).toString();
    if (state != u"failed"_s) {
        m_exits.remove(path);
        if (state == u"activating"_s) m_handled.remove(path);
        return;
    }
    // systemd repeats "failed" (e.g. when the job ends): once is enough
    if (m_handled.contains(path)) return;
    m_handled.insert(path);

    const QString unit = LaunchFailure::unitFromPath(path);
    if (LaunchFailure::desktopIdFromUnit(unit).isEmpty()) return;
    if (m_exits.contains(path)) {
        failed(unit, m_exits.take(path));
        return;
    }
    // no Service properties seen (we were not listening yet): ask
    QDBusMessage get = QDBusMessage::createMethodCall(kSystemd, path, kProperties, u"GetAll"_s);
    get << kServiceIface;
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(get), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, unit](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QVariantMap> reply = *w;
        if (reply.isValid()) failed(unit, readExit(reply.value()));
    });
}

void LaunchWatcher::failed(const QString &unit, const LaunchFailure::Exit &exit)
{
    const Reason reason = LaunchFailure::classify(exit);
    if (reason == Reason::None || !enabled()) return;
    // the journal for a known cause (journald may still be writing the
    // last lines: wait a moment)
    QTimer::singleShot(700, this, [this, unit, exit, reason] {
        auto *journal = new QProcess(this);
        connect(journal, &QProcess::finished, this, [this, journal, unit, exit, reason] {
            journal->deleteLater();
            const QString lines = QString::fromLocal8Bit(journal->readAllStandardOutput());
            notify(unit, exit, reason, LaunchFailure::hintFromJournal(lines));
        });
        journal->start(u"journalctl"_s, LaunchFailure::journalArgs(unit, exit) << u"--output"_s << u"cat"_s);
    });
}

void LaunchWatcher::notify(const QString &unit, const LaunchFailure::Exit &exit, Reason reason, LaunchFailure::Hint hint)
{
    const QString desktopId = LaunchFailure::desktopIdFromUnit(unit);
    const AppInfo::Entry &app = m_apps.lookup(desktopId, desktopId);
    const QString name = app.name.isEmpty() ? desktopId : app.name;
    const QString title = i18n("%1 could not be started", name);
    const QString message = hint != LaunchFailure::Hint::None ? LaunchFailure::hintMessage(hint) : LaunchFailure::message(reason, exit.status);
    QStringList actions{u"default"_s, i18n("Details")};
    if (hint == LaunchFailure::Hint::DocumentPortal) actions << u"fix"_s << i18n("Restart portal and open app");
    actions << u"details"_s << i18n("Details");

    QDBusMessage msg = QDBusMessage::createMethodCall(kNotifications, kNotificationsPath, kNotifications, u"Notify"_s);
    const QVariantMap hints = {
        {u"urgency"_s, QVariant::fromValue<uchar>(1)},
        {u"desktop-entry"_s, u"org.kde.rebreeze.taskmanager"_s},
    };
    msg << i18n("Task Manager") << uint(0) << (app.known && !app.icon.isEmpty() ? app.icon : u"dialog-error"_s) << title
        << message.toHtmlEscaped() << actions << hints << -1;
    const Shown shown{unit, desktopId, title, message, exit, hint};
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, shown](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<uint> reply = *w;
        if (reply.isValid()) m_shown.insert(reply.value(), shown);
    });
}

void LaunchWatcher::showMessage(const QString &title, const QString &body, const QString &icon)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(kNotifications, kNotificationsPath, kNotifications, u"Notify"_s);
    const QVariantMap hints = {{u"desktop-entry"_s, u"org.kde.rebreeze.taskmanager"_s}};
    msg << i18n("Task Manager") << uint(0) << icon << title << body.toHtmlEscaped() << QStringList() << hints << -1;
    QDBusConnection::sessionBus().asyncCall(msg);
}

void LaunchWatcher::fix(const Shown &shown)
{
    if (shown.hint != LaunchFailure::Hint::DocumentPortal) return;
    auto *restart = new QProcess(this);
    connect(restart, &QProcess::finished, this, [this, restart, shown](int code, QProcess::ExitStatus status) {
        restart->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            showMessage(i18n("The document portal could not be restarted"),
                        QString::fromLocal8Bit(restart->readAllStandardError()).trimmed(), u"dialog-error"_s);
            return;
        }
        // the app again, the way the start menu does it
        const KService::Ptr service = KService::serviceByDesktopName(shown.desktopId);
        if (service && !service->entryPath().isEmpty()) {
            QProcess::startDetached(u"kioclient"_s, {u"exec"_s, service->entryPath()});
        } else {
            showMessage(i18n("The document portal was restarted"), i18n("Start the app again."), u"dialog-information"_s);
        }
    });
    restart->start(u"systemctl"_s, {u"--user"_s, u"restart"_s, u"xdg-document-portal.service"_s});
}

void LaunchWatcher::activationToken(uint id, const QString &token)
{
    if (m_shown.contains(id)) m_tokens.insert(id, token);
}

void LaunchWatcher::actionInvoked(uint id, const QString &action)
{
    if (!m_shown.contains(id)) return;
    const Shown shown = m_shown.value(id);
    if (action == u"fix"_s) {
        fix(shown);
        return;
    }
    if (action != u"details"_s && action != u"default"_s) return;
    QProcess p;
    p.setProgram(QCoreApplication::applicationFilePath());
    p.setArguments({u"--launch-details"_s, shown.unit, shown.title, shown.message, QString::number(shown.exit.startRealUs),
                    QString::number(shown.exit.exitRealUs)});
    const QString token = m_tokens.take(id);
    if (!token.isEmpty()) {
        // lets the window take the focus
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        env.insert(u"XDG_ACTIVATION_TOKEN"_s, token);
        p.setProcessEnvironment(env);
    }
    p.startDetached();
}

void LaunchWatcher::notificationClosed(uint id, uint)
{
    m_shown.remove(id);
    m_tokens.remove(id);
}

int LaunchWatcher::showDetails(const QString &unit, const QString &title, const QString &message, const LaunchFailure::Exit &exit)
{
    // the window opens at once; the journal text arrives later
    QString lines;

    QDialog dialog;
    dialog.setWindowTitle(title);
    dialog.setWindowIcon(QIcon::fromTheme(u"dialog-error"_s));
    auto *layout = new QVBoxLayout(&dialog);

    auto *head = new QHBoxLayout;
    auto *icon = new QLabel;
    const int size = dialog.style()->pixelMetric(QStyle::PM_MessageBoxIconSize);
    icon->setPixmap(QIcon::fromTheme(u"dialog-error"_s).pixmap(size));
    icon->setAlignment(Qt::AlignTop);
    head->addWidget(icon);
    auto *text = new QLabel(u"<b>%1</b><br>%2"_s.arg(title.toHtmlEscaped(), message.toHtmlEscaped()));
    text->setWordWrap(true);
    text->setTextInteractionFlags(Qt::TextSelectableByMouse);
    head->addWidget(text, 1);
    layout->addLayout(head);

    layout->addWidget(new QLabel(i18n("Last entries in the system journal (%1):", unit)));
    auto *log = new QPlainTextEdit(i18n("Loading the journal …"));
    log->setReadOnly(true);
    log->setLineWrapMode(QPlainTextEdit::NoWrap);
    log->setFont(QFontDatabase::systemFont(QFontDatabase::FixedFont));
    log->setMinimumSize(640, 260);
    layout->addWidget(log, 1);

    auto *buttons = new QDialogButtonBox(QDialogButtonBox::Close);
    QPushButton *copy = buttons->addButton(i18n("Copy"), QDialogButtonBox::ActionRole);
    copy->setIcon(QIcon::fromTheme(u"edit-copy"_s));
    copy->setEnabled(false); // until the journal text is there
    QObject::connect(copy, &QPushButton::clicked, &dialog, [&] {
        QGuiApplication::clipboard()->setText(title + u"\n"_s + message + u"\n\n"_s + lines);
    });
    LaunchFailure::loadJournal(&dialog, unit, exit, [&lines, log, copy, unit](const QString &text) {
        lines = text.isEmpty() ? i18n("The journal has no entries for %1.", unit) : text;
        log->setPlainText(lines);
        copy->setEnabled(true);
    });
    QObject::connect(buttons, &QDialogButtonBox::rejected, &dialog, &QDialog::reject);
    layout->addWidget(buttons);
    dialog.exec();
    return 0;
}
