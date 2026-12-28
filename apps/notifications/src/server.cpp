/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "server.h"

#include <KConfigGroup>
#include <KConfigWatcher>
#include <KService>
#include <KSharedConfig>
#include <KWaylandExtras>
#include <KWindowSystem>

#include <QDBusArgument>
#include <memory>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDesktopServices>
#include <QRegularExpression>
#include <QTimer>
#include <QUrl>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.freedesktop.Notifications"_s;
const QString kPath = u"/org/freedesktop/Notifications"_s;
// how long a popup stays when the app leaves it to the server
constexpr int kDefaultTimeout = 6500;
constexpr int kLowTimeout = 4500;
// the history keeps this many; older ones are closed
constexpr int kHistoryMax = 50;
constexpr int kQueueMax = 8; // popups waiting for a place; more go to the history
// popups of one app at once: the rest waits, counted on its newest popup
// ("+3 more"); critical ones are not held back
constexpr int kPerApp = 2;

KSharedConfig::Ptr notifyConfig()
{
    static KSharedConfig::Ptr config = KSharedConfig::openConfig(u"plasmanotifyrc"_s, KConfig::SimpleConfig);
    return config;
}
// what Plasma has no setting for: the quiet hours and the muted apps
KSharedConfig::Ptr ownConfig()
{
    static KSharedConfig::Ptr config = KSharedConfig::openConfig(u"rebreezenotificationsrc"_s, KConfig::SimpleConfig);
    return config;
}
}

Server::Server(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(&m_history, &NotificationList::countChanged, this, &Server::unreadChanged);
    // Plasma's do not disturb: changed by the quick settings or Plasma, and
    // its end passes without a change of the file
    m_watcher = KConfigWatcher::create(notifyConfig());
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this] { readDoNotDisturb(); });
    auto *tick = new QTimer(this);
    tick->setInterval(30000);
    connect(tick, &QTimer::timeout, this, &Server::readDoNotDisturb);
    connect(tick, &QTimer::timeout, this, &Server::updateSchedule);
    tick->start();
    readDoNotDisturb();
    readOwnSettings();
}

void Server::readOwnSettings()
{
    const KConfigGroup hours = ownConfig()->group(u"QuietHours"_s);
    m_scheduleEnabled = hours.readEntry("Enabled", false);
    m_scheduleFrom = qBound(0, hours.readEntry("From", 22 * 60), 24 * 60 - 1);
    m_scheduleTo = qBound(0, hours.readEntry("To", 7 * 60), 24 * 60 - 1);
    m_muted = ownConfig()->group(u"Apps"_s).readEntry("Muted", QStringList());
    updateSchedule();
}

void Server::updateSchedule()
{
    const QTime t = QTime::currentTime();
    const int now = t.hour() * 60 + t.minute();
    bool on = false;
    if (m_scheduleEnabled && m_scheduleFrom != m_scheduleTo) {
        on = m_scheduleFrom < m_scheduleTo ? now >= m_scheduleFrom && now < m_scheduleTo // within one day
                                           : now >= m_scheduleFrom || now < m_scheduleTo; // over midnight
    }
    if (on == m_scheduled) return;
    m_scheduled = on;
    Q_EMIT quietChanged();
}

void Server::setScheduleEnabled(bool on)
{
    if (on == m_scheduleEnabled) return;
    m_scheduleEnabled = on;
    ownConfig()->group(u"QuietHours"_s).writeEntry("Enabled", on);
    ownConfig()->sync();
    Q_EMIT scheduleChanged();
    updateSchedule();
}

void Server::setScheduleFrom(int minutes)
{
    minutes = qBound(0, minutes, 24 * 60 - 1);
    if (minutes == m_scheduleFrom) return;
    m_scheduleFrom = minutes;
    ownConfig()->group(u"QuietHours"_s).writeEntry("From", minutes);
    ownConfig()->sync();
    Q_EMIT scheduleChanged();
    updateSchedule();
}

void Server::setScheduleTo(int minutes)
{
    minutes = qBound(0, minutes, 24 * 60 - 1);
    if (minutes == m_scheduleTo) return;
    m_scheduleTo = minutes;
    ownConfig()->group(u"QuietHours"_s).writeEntry("To", minutes);
    ownConfig()->sync();
    Q_EMIT scheduleChanged();
    updateSchedule();
}

void Server::setMuted(const QString &appName, bool muted)
{
    if (muted == m_muted.contains(appName)) return;
    if (muted) m_muted.append(appName);
    else m_muted.removeAll(appName);
    ownConfig()->group(u"Apps"_s).writeEntry("Muted", m_muted);
    ownConfig()->sync();
    Q_EMIT mutedAppsChanged();
}

void Server::readDoNotDisturb()
{
    notifyConfig()->reparseConfiguration();
    const QDateTime until = notifyConfig()->group(u"DoNotDisturb"_s).readEntry("Until", QDateTime());
    const QDateTime now = QDateTime::currentDateTime();
    const bool on = until.isValid() && until > now;
    // "until turned off" is written as a year ahead: no end to show
    const QDateTime end = on && until < now.addMonths(6) ? until : QDateTime();
    if (on == m_dnd && end == m_dndUntil) return;
    m_dnd = on;
    m_dndUntil = end;
    Q_EMIT quietChanged();
}

void Server::setDoNotDisturbFor(int minutes)
{
    const QDateTime now = QDateTime::currentDateTime();
    notifyConfig()->group(u"DoNotDisturb"_s).writeEntry("Until", minutes > 0 ? now.addSecs(qint64(minutes) * 60) : now.addYears(1), KConfig::Notify);
    notifyConfig()->sync();
    readDoNotDisturb();
}

void Server::setDoNotDisturb(bool on)
{
    KConfigGroup group = notifyConfig()->group(u"DoNotDisturb"_s);
    // "until turned off", as Plasma writes it: a year ahead
    if (on) group.writeEntry("Until", QDateTime::currentDateTime().addYears(1), KConfig::Notify);
    else group.deleteEntry("Until", KConfig::Notify);
    notifyConfig()->sync();
    readDoNotDisturb();
}

uint Server::Inhibit(const QString &desktopEntry, const QString &reason, const QVariantMap &hints)
{
    Q_UNUSED(reason)
    Q_UNUSED(hints)
    const uint cookie = m_nextCookie++;
    const bool was = quiet();
    m_inhibitions.insert(cookie, desktopEntry);
    // the inhibition ends with the app that asked for it
    if (calledFromDBus()) {
        const QString sender = message().service();
        auto *watcher = new QDBusServiceWatcher(sender, connection(), QDBusServiceWatcher::WatchForUnregistration, this);
        connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this, cookie, watcher] {
            watcher->deleteLater();
            UnInhibit(cookie);
        });
    }
    if (was != quiet()) Q_EMIT quietChanged();
    return cookie;
}

void Server::UnInhibit(uint cookie)
{
    const bool was = quiet();
    if (!m_inhibitions.remove(cookie)) return;
    if (was != quiet()) Q_EMIT quietChanged();
}

// ---- the history --------------------------------------------------------------

QVariant NotificationList::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_items.size()) return {};
    const Notification &n = m_items.at(index.row());
    if (role == Server::GroupIndexRole) {
        int before = 0;
        for (int i = index.row() - 1; i >= 0 && m_items.at(i).appName == n.appName; --i) ++before;
        return before;
    }
    if (role == Server::GroupSizeRole) return groupSize(n.appName);
    return notificationData(n, role);
}

int NotificationList::groupSize(const QString &appName) const
{
    return std::count_if(m_items.cbegin(), m_items.cend(), [&appName](const Notification &n) { return n.appName == appName; });
}

QStringList NotificationList::apps() const
{
    QStringList out;
    for (const Notification &n : m_items)
        if (!out.contains(n.appName)) out << n.appName;
    return out;
}

void NotificationList::groupsChanged()
{
    if (!m_items.isEmpty()) Q_EMIT dataChanged(index(0), index(m_items.size() - 1), {Server::GroupIndexRole, Server::GroupSizeRole});
}

int NotificationList::rowOf(uint id) const
{
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items.at(i).id == id) return i;
    return -1;
}

void NotificationList::add(const Notification &n)
{
    // newest on top, the app's group with it
    // (a new row at the top, then the rest of its group moves up behind it)
    beginInsertRows({}, 0, 0);
    m_items.prepend(n);
    endInsertRows();
    int sameEnd = 1; // the rows of the group, from the top
    while (sameEnd < m_items.size() && m_items.at(sameEnd).appName == n.appName) ++sameEnd;
    for (int i = sameEnd; i < m_items.size(); ++i) {
        if (m_items.at(i).appName != n.appName) continue;
        beginMoveRows({}, i, i, {}, sameEnd);
        m_items.move(i, sameEnd);
        endMoveRows();
        ++sameEnd;
    }
    groupsChanged();
    Q_EMIT countChanged();
}

void NotificationList::replace(int row, const Notification &n)
{
    m_items[row] = n;
    Q_EMIT dataChanged(index(row), index(row));
}

Notification NotificationList::take(int row)
{
    beginRemoveRows({}, row, row);
    const Notification n = m_items.takeAt(row);
    endRemoveRows();
    groupsChanged();
    Q_EMIT countChanged();
    return n;
}

void NotificationList::markRead()
{
    for (Notification &n : m_items) n.read = true;
    Q_EMIT countChanged();
}

int Server::unread() const
{
    return std::count_if(m_history.items().cbegin(), m_history.items().cend(), [](const Notification &n) { return !n.read; });
}

void Server::markRead()
{
    m_history.markRead();
}

void Server::clearHistory(const QString &appName)
{
    QList<uint> ids;
    for (const Notification &n : m_history.items())
        if (n.appName == appName) ids << n.id;
    for (uint id : std::as_const(ids)) close(id, Dismissed);
}

void Server::clearAll()
{
    QList<uint> ids;
    for (const Notification &n : m_history.items()) ids << n.id;
    for (uint id : std::as_const(ids)) close(id, Dismissed);
}

void Server::toHistory(const Notification &n)
{
    m_history.add(n);
    while (m_history.rowCount() > kHistoryMax) close(m_history.items().last().id, Expired);
}

bool Server::registerOn(bool replace)
{
    auto bus = QDBusConnection::sessionBus();
    if (bus.objectRegisteredAt(kPath) != this
        && !bus.registerObject(kPath, this,
                               QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals
                                   | QDBusConnection::ExportScriptableProperties)) {
        return false;
    }
    if (!m_watching) {
        m_watching = true;
        // the name came (from the queue), or another service took it over
        connect(bus.interface(), &QDBusConnectionInterface::serviceRegistered, this, [this](const QString &name) {
            if (name == kService && !m_registered) {
                m_registered = true;
                m_waiting = false;
                Q_EMIT registeredChanged();
            }
        });
        connect(bus.interface(), &QDBusConnectionInterface::serviceUnregistered, this, [this](const QString &name) {
            if (name == kService && m_registered) {
                m_registered = false;
                Q_EMIT registeredChanged();
            }
        });
    }
    // Plasma holds the name without allowing a takeover: with replace, this
    // one waits in the bus's queue and gets the name when plasmashell
    // quits or restarts (notifications.sh run does that)
    // (Qt's ReplaceExistingService never queues: RequestName directly)
    // flags: 1 allow replacement, 2 replace existing, 4 do not queue.
    // Never 1: plasmashell asks for the name with "replace existing" at every
    // start (Plasma 6.8) and would take it from a service that allows that;
    // it shows no popups then (its bell is out of the tray), and nobody does.
    const QDBusReply<uint> reply = bus.interface()->call(u"RequestName"_s, kService, replace ? 2u : 4u);
    // 1 primary owner, 2 in the queue, 4 already the owner
    m_registered = reply.isValid() && (reply.value() == 1 || reply.value() == 4);
    m_waiting = reply.isValid() && reply.value() == 2;
    Q_EMIT registeredChanged();
    return m_registered || m_waiting;
}

void Server::releaseName()
{
    QDBusConnection::sessionBus().interface()->unregisterService(kService);
    m_registered = false;
    m_waiting = false;
    Q_EMIT registeredChanged();
}

// ---- the list model ---------------------------------------------------------

int Server::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_shown.size();
}

QVariant Server::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_shown.size()) return {};
    const Notification &n = m_shown.at(index.row());
    if (role == MoreRole) {
        // on the app's newest popup only
        for (int i = index.row() + 1; i < m_shown.size(); ++i)
            if (m_shown.at(i).appName == n.appName) return 0;
        return waitingOf(n.appName);
    }
    return notificationData(n, role);
}

int Server::waitingOf(const QString &appName) const
{
    return std::count_if(m_queue.cbegin(), m_queue.cend(), [&appName](const Notification &q) { return q.appName == appName; });
}

void Server::moreChanged()
{
    if (!m_shown.isEmpty()) Q_EMIT dataChanged(index(0), index(m_shown.size() - 1), {MoreRole});
}

QVariant notificationData(const Notification &n, int role)
{
    switch (role) {
    case Server::IdRole: return n.id;
    case Server::AppNameRole: return n.appName;
    case Server::AppIconRole: return n.appIcon;
    case Server::SummaryRole: return n.summary;
    case Server::BodyRole: return n.body;
    case Server::ActionsRole: return n.actions;
    case Server::HasDefaultRole: return n.hasDefault;
    case Server::ImageRole: return n.image;
    case Server::UrgencyRole: return n.urgency;
    case Server::TimeoutRole: return n.timeout;
    case Server::ProgressRole: return n.progress;
    case Server::TimeRole: return n.time;
    case Server::SerialRole: return n.serial;
    case Server::ResidentRole: return n.resident;
    case Server::ReadRole: return n.read;
    case Server::CanReplyRole: return n.canReply;
    case Server::ReplyLabelRole: return n.replyLabel;
    case Server::ReplyPlaceholderRole: return n.replyPlaceholder;
    case Server::MoreRole: return 0;
    case Server::GroupIndexRole: return 0;
    case Server::GroupSizeRole: return 1;
    }
    return {};
}

QHash<int, QByteArray> Server::roleNames() const
{
    return notificationRoles();
}

QHash<int, QByteArray> notificationRoles()
{
    return {{Server::IdRole, "notificationId"}, {Server::AppNameRole, "appName"}, {Server::AppIconRole, "appIcon"},
            {Server::SummaryRole, "summary"}, {Server::BodyRole, "body"}, {Server::ActionsRole, "actions"},
            {Server::HasDefaultRole, "hasDefault"}, {Server::ImageRole, "image"}, {Server::UrgencyRole, "urgency"},
            {Server::TimeoutRole, "timeout"}, {Server::ProgressRole, "progress"}, {Server::TimeRole, "time"},
            {Server::SerialRole, "serial"}, {Server::ResidentRole, "resident"}, {Server::ReadRole, "read"},
            {Server::CanReplyRole, "canReply"}, {Server::ReplyLabelRole, "replyLabel"},
            {Server::ReplyPlaceholderRole, "replyPlaceholder"}, {Server::MoreRole, "more"},
            {Server::GroupIndexRole, "groupIndex"}, {Server::GroupSizeRole, "groupSize"}};
}

int Server::rowOf(uint id) const
{
    for (int i = 0; i < m_shown.size(); ++i)
        if (m_shown.at(i).id == id) return i;
    return -1;
}

// ---- the specification ------------------------------------------------------

QStringList Server::GetCapabilities() const
{
    return {u"body"_s, u"body-markup"_s, u"body-hyperlinks"_s, u"icon-static"_s, u"actions"_s, u"persistence"_s, u"inline-reply"_s};
}

QString Server::GetServerInformation(QString &vendor, QString &version, QString &specVersion) const
{
    vendor = u"ReBreeze"_s;
    version = u"0.1"_s;
    specVersion = u"1.2"_s;
    return u"ReBreeze Notifications"_s;
}

// Rich text the popups can show safely: the tags of the specification
// (b, i, u, a href, br) stay, everything else is shown as text. The real
// tags of the sender are told apart first and the text between them is
// escaped on its own: a "&lt;b&gt;" the sender escaped is text, it is never
// turned into a tag. Links lead to http, https and mailto only.
QString Server::safeBody(const QString &body)
{
    static const QRegularExpression looseAmp(u"&(?!(amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);)"_s);
    static const QRegularExpression tag(
        u"<(?:(/?)(b|i|u)|br\\s*/?|a\\s+href\\s*=\\s*(?:\"([^\"<>]*)\"|'([^'<>]*)')\\s*|(/)a|img\\b[^<>]*?\\balt\\s*=\\s*(?:\"([^\"<>]*)\"|'([^'<>]*)')[^<>]*)\\s*/?>"_s,
        QRegularExpression::CaseInsensitiveOption);
    auto text = [](QString t) {
        t.replace(looseAmp, u"&amp;"_s);
        return t.replace(u'<', u"&lt;"_s).replace(u'>', u"&gt;"_s);
    };
    const QString in = body.trimmed();
    QString out;
    int pos = 0;
    bool linkOpen = false;
    QRegularExpressionMatchIterator it = tag.globalMatch(in);
    while (it.hasNext()) {
        const QRegularExpressionMatch m = it.next();
        out += text(in.mid(pos, m.capturedStart() - pos));
        pos = m.capturedEnd();
        const QString all = m.captured(0).toLower();
        if (!m.captured(2).isEmpty()) {
            out += u"<"_s + m.captured(1) + m.captured(2).toLower() + u">"_s;
        } else if (all.startsWith(u"<br")) {
            out += u"<br>"_s;
        } else if (all.startsWith(u"</a")) {
            if (linkOpen) out += u"</a>"_s;
            linkOpen = false;
        } else if (all.startsWith(u"<a")) {
            const QString href = m.captured(3).isEmpty() ? m.captured(4) : m.captured(3);
            const QString scheme = QUrl(QString(href).replace(u"&amp;"_s, u"&"_s)).scheme().toLower();
            if (!linkOpen && (scheme == u"http" || scheme == u"https" || scheme == u"mailto")) {
                out += u"<a href=\""_s + text(href).replace(u'"', u"&quot;"_s) + u"\">"_s;
                linkOpen = true;
            }
        } else {
            // <img> is not shown inline: its alt text, if any
            out += text(m.captured(6).isEmpty() ? m.captured(7) : m.captured(6));
        }
    }
    out += text(in.mid(pos));
    if (linkOpen) out += u"</a>"_s;
    out.replace(u'\n', u"<br>"_s);
    return out;
}

// an icon or picture an app names: a file (as file://) or a plain icon name;
// any other scheme (http:, qrc:, image://…) is not loaded
QString Server::safeIcon(const QString &icon)
{
    if (icon.startsWith(u"file://"_s)) return icon;
    if (icon.startsWith(u'/')) return QUrl::fromLocalFile(icon).toString();
    if (icon.contains(u':')) return {};
    return icon; // an icon name
}

// the picture of a notification: image-data (raw pixels), image-path (a
// file or an icon name), or the deprecated forms of both
QString Server::imageFrom(uint id, const QVariantMap &hints)
{
    // a replaced notification: its older pictures are no longer needed
    const QString oldKeys = QString::number(id) + u'-';
    for (auto it = m_images.begin(); it != m_images.end();)
        it = it.key().startsWith(oldKeys) ? m_images.erase(it) : std::next(it);
    for (const char *key : {"image-data", "image_data", "icon_data"}) {
        const QVariant v = hints.value(QString::fromLatin1(key));
        if (!v.isValid() || !v.canConvert<QDBusArgument>()) continue;
        const QDBusArgument arg = v.value<QDBusArgument>();
        int width = 0, height = 0, stride = 0, bits = 0, channels = 0;
        bool alpha = false;
        QByteArray pixels;
        arg.beginStructure();
        arg >> width >> height >> stride >> alpha >> bits >> channels >> pixels;
        arg.endStructure();
        // the sender controls every number: the picture must lie inside the
        // buffer (the stride at least one row, sizes without overflow)
        constexpr int kMaxSide = 4096;
        if (width <= 0 || height <= 0 || width > kMaxSide || height > kMaxSide || bits != 8 || (channels != 3 && channels != 4)
            || stride < width * channels || qsizetype(stride) * (height - 1) + qsizetype(width) * channels > pixels.size()) {
            continue;
        }
        const QImage view(reinterpret_cast<const uchar *>(pixels.constData()), width, height, stride,
                          channels == 4 ? (alpha ? QImage::Format_RGBA8888 : QImage::Format_RGBX8888) : QImage::Format_RGB888);
        const QString imageKey = u"%1-%2"_s.arg(id).arg(++m_serial);
        m_images.insert(imageKey, view.copy());
        return u"image://notification/"_s + imageKey;
    }
    for (const char *key : {"image-path", "image_path"}) {
        const QString path = hints.value(QString::fromLatin1(key)).toString();
        if (path.isEmpty()) continue;
        return safeIcon(path);
    }
    return {};
}

uint Server::Notify(const QString &appName, uint replacesId, const QString &appIcon, const QString &summary, const QString &body,
                    const QStringList &actions, const QVariantMap &hints, int expireTimeout)
{
    Notification n;
    const bool replacing = replacesId > 0
        && (rowOf(replacesId) >= 0 || m_history.rowOf(replacesId) >= 0
            || std::any_of(m_queue.cbegin(), m_queue.cend(), [replacesId](const Notification &q) { return q.id == replacesId; }));
    bool replaced = false; // taken out of the history, to be shown again
    n.id = replacing ? replacesId : m_nextId++;
    n.appName = appName;
    n.appIcon = appIcon;
    n.desktopEntry = hints.value(u"desktop-entry"_s).toString();
    // the app's own name and icon from its .desktop file
    if (!n.desktopEntry.isEmpty()) {
        if (const KService::Ptr service = KService::serviceByDesktopName(n.desktopEntry)) {
            if (n.appName.isEmpty()) n.appName = service->name();
            if (n.appIcon.isEmpty()) n.appIcon = service->icon();
        }
    }
    n.appIcon = safeIcon(n.appIcon);
    n.summary = summary.toHtmlEscaped();
    n.body = safeBody(body);
    for (int i = 0; i + 1 < actions.size(); i += 2) {
        if (actions.at(i) == u"default"_s) {
            n.hasDefault = true;
            continue;
        }
        // KDE's inline reply: a text field in the popup instead of a button
        if (actions.at(i) == u"inline-reply"_s) {
            n.canReply = true;
            n.replyLabel = actions.at(i + 1);
            n.replyPlaceholder = hints.value(u"x-kde-reply-placeholder-text"_s).toString();
            continue;
        }
        n.actions << QVariantMap{{u"id"_s, actions.at(i)}, {u"text"_s, actions.at(i + 1)}};
    }
    n.image = imageFrom(n.id, hints);
    n.urgency = hints.contains(u"urgency"_s) ? qBound(0, hints.value(u"urgency"_s).toInt(), 2) : 1;
    n.resident = hints.value(u"resident"_s).toBool();
    n.transient = hints.value(u"transient"_s).toBool();
    n.progress = hints.contains(u"value"_s) ? qBound(0, hints.value(u"value"_s).toInt(), 100) : -1;
    if (expireTimeout > 0) {
        n.timeout = qMax(expireTimeout, 2000);
        n.explicitTimeout = true;
    } else if (expireTimeout == 0 || n.urgency == 2 || n.resident) {
        n.timeout = 0; // stays until closed
    } else {
        n.timeout = n.urgency == 0 ? kLowTimeout : kDefaultTimeout;
    }
    n.time = QDateTime::currentDateTime();
    n.serial = ++m_serial;

    if (replacing) {
        const int row = rowOf(n.id);
        const int past = m_history.rowOf(n.id);
        if (row >= 0) {
            m_shown[row] = n;
            Q_EMIT dataChanged(index(row), index(row));
        } else if (past >= 0 && n.progress >= 0) {
            // already in the history, a progress update (e.g. of a copy):
            // updated there, without popping up again
            n.read = m_history.items().at(past).read;
            m_history.replace(past, n);
        } else if (past >= 0) {
            // a real update of one in the history: it pops up again
            m_history.take(past);
            replaced = true;
        } else {
            for (Notification &q : m_queue)
                if (q.id == n.id) q = n;
        }
        if (!replaced) return n.id;
    }
    // a muted app never pops up: into the history, as seen
    if (isMuted(n.appName)) {
        n.read = true;
        if (!n.transient) toHistory(n);
        else Q_EMIT NotificationClosed(n.id, Expired);
        return n.id;
    }
    // quiet: straight into the history, only critical ones pop up
    if (quiet() && n.urgency != 2) {
        if (!n.transient) toHistory(n);
        else Q_EMIT NotificationClosed(n.id, Expired);
        return n.id;
    }
    m_queue.append(n);
    // too many waiting: the oldest non-critical ones go to the history
    // instead of waiting out of sight
    while (m_queue.size() > kQueueMax) {
        const auto old = std::find_if(m_queue.begin(), m_queue.end(), [](const Notification &q) { return q.urgency != 2; });
        if (old == m_queue.end()) break;
        const Notification q = *old;
        m_queue.erase(old);
        if (!q.transient) toHistory(q);
        else Q_EMIT NotificationClosed(q.id, Expired);
    }
    fillQueue();
    return n.id;
}

void Server::fillQueue()
{
    // critical ones first
    std::stable_sort(m_queue.begin(), m_queue.end(), [](const Notification &a, const Notification &b) {
        return a.urgency == 2 && b.urgency != 2;
    });
    for (int i = 0; i < m_queue.size() && m_shown.size() < m_maxShown;) {
        const QString app = m_queue.at(i).appName;
        const int ofApp = std::count_if(m_shown.cbegin(), m_shown.cend(), [&app](const Notification &s) { return s.appName == app; });
        if (m_queue.at(i).urgency != 2 && ofApp >= kPerApp) {
            ++i; // its app has its popups: it waits, others pass
            continue;
        }
        beginInsertRows({}, m_shown.size(), m_shown.size());
        m_shown.append(m_queue.takeAt(i));
        endInsertRows();
    }
    moreChanged();
    Q_EMIT countChanged();
}

void Server::close(uint id, uint reason)
{
    const int row = rowOf(id);
    const int past = m_history.rowOf(id);
    if (row >= 0) {
        beginRemoveRows({}, row, row);
        m_shown.removeAt(row);
        endRemoveRows();
    } else if (past >= 0) {
        m_history.take(past);
    } else {
        const auto it = std::find_if(m_queue.begin(), m_queue.end(), [id](const Notification &q) { return q.id == id; });
        if (it == m_queue.end()) return;
        m_queue.erase(it);
    }
    // pictures of this notification
    const QString prefix = QString::number(id) + u'-';
    for (auto it = m_images.begin(); it != m_images.end();) {
        it = it.key().startsWith(prefix) ? m_images.erase(it) : std::next(it);
    }
    Q_EMIT NotificationClosed(id, reason);
    fillQueue();
}

void Server::CloseNotification(uint id)
{
    close(id, ClosedByCall);
}

void Server::openLink(const QString &link)
{
    const QUrl url(link);
    const QString scheme = url.scheme().toLower();
    if (url.isValid() && (scheme == u"http" || scheme == u"https" || scheme == u"mailto")) QDesktopServices::openUrl(url);
}

void Server::expire(uint id)
{
    // the popup's time is over: into the history, unless the app chose the
    // time or wants no trace (transient)
    const int row = rowOf(id);
    if (row < 0) return;
    const Notification n = m_shown.at(row);
    if (n.transient || n.explicitTimeout) {
        close(id, Expired);
        return;
    }
    beginRemoveRows({}, row, row);
    m_shown.removeAt(row);
    endRemoveRows();
    toHistory(n);
    fillQueue();
}

void Server::dismiss(uint id)
{
    close(id, Dismissed);
}

void Server::hidePopups(const QString &appName, bool all)
{
    // the waiting ones first, so none of them takes a freed place
    QList<Notification> waiting;
    for (int i = m_queue.size() - 1; i >= 0; --i)
        if (all || m_queue.at(i).appName == appName) waiting.prepend(m_queue.takeAt(i));
    QList<uint> shown;
    for (const Notification &n : std::as_const(m_shown))
        if (all || n.appName == appName) shown << n.id;
    for (uint id : std::as_const(shown)) expire(id);
    for (const Notification &n : std::as_const(waiting)) {
        if (n.transient || n.explicitTimeout) Q_EMIT NotificationClosed(n.id, Expired);
        else toHistory(n);
    }
    fillQueue();
}

void Server::reply(uint id, const QString &text)
{
    const int row = rowOf(id);
    const int past = m_history.rowOf(id);
    if (row < 0 && past < 0) return;
    const Notification &n = row >= 0 ? m_shown.at(row) : m_history.items().at(past);
    if (!n.canReply || text.trimmed().isEmpty()) return;
    const bool resident = n.resident;
    Q_EMIT NotificationReplied(id, text);
    if (!resident) close(id, Dismissed);
}

void Server::invoke(uint id, const QString &action, QWindow *window)
{
    const int row = rowOf(id);
    const int past = m_history.rowOf(id);
    if (row < 0 && past < 0) return;
    const Notification &n = row >= 0 ? m_shown.at(row) : m_history.items().at(past);
    const bool resident = n.resident;
    const QString desktopEntry = n.desktopEntry;
    auto send = [this, id, action, resident](const QString &token) {
        if (!token.isEmpty()) Q_EMIT ActivationToken(id, token);
        Q_EMIT ActionInvoked(id, action);
        if (!resident) close(id, Dismissed);
    };
    // the app may bring its window to the front with this (Wayland)
    if (window && KWindowSystem::isPlatformWayland()) {
        static uint serial = 0;
        const uint mine = ++serial;
        // the token, or without one after a moment (the compositor may
        // refuse it): the action must reach the app either way
        auto done = std::make_shared<bool>(false);
        auto finish = [done, send](const QString &token) {
            if (*done) return;
            *done = true;
            send(token);
        };
        auto *ctx = new QObject(this);
        connect(KWaylandExtras::self(), &KWaylandExtras::xdgActivationTokenArrived, ctx, [ctx, mine, finish](int s, const QString &token) {
            if (uint(s) != mine) return;
            ctx->deleteLater();
            finish(token);
        });
        QTimer::singleShot(600, ctx, [ctx, finish] {
            ctx->deleteLater();
            finish({});
        });
        KWaylandExtras::requestXdgActivationToken(window, mine, desktopEntry);
        return;
    }
    send({});
}

QImage NotificationImages::requestImage(const QString &id, QSize *size, const QSize &requested)
{
    QImage image = m_server->image(id);
    if (size) *size = image.size();
    if (!image.isNull() && requested.isValid() && (requested.width() < image.width() || requested.height() < image.height())) {
        image = image.scaled(requested, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return image;
}
