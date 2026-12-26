/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "popup.h"

#include "emoji.h"
#include "glass.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KSystemClipboard>
#include <KWindowEffects>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QFileInfo>
#include <QJsonDocument>
#include <QMimeData>
#include <QPainterPath>
#include <QQuickWindow>

using namespace Qt::StringLiterals;

namespace
{
const QString Service = u"org.kde.rebreeze.clipboard"_s;
const QString Klipper = u"org.kde.klipper"_s;

QDBusMessage klipperCall(const QString &method, const QVariantList &arguments = {})
{
    QDBusMessage m = QDBusMessage::createMethodCall(Klipper, u"/klipper"_s, u"org.kde.klipper.klipper"_s, method);
    m.setArguments(arguments);
    return m;
}
}

bool Popup::pasteWanted()
{
    return KSharedConfig::openConfig(u"rebreeze-clipboardrc"_s)->group(u"General"_s).readEntry("Paste", false);
}

void Popup::setPasteWanted(bool on)
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"rebreeze-clipboardrc"_s);
    config->group(u"General"_s).writeEntry("Paste", on);
    config->sync();
}

Popup::Popup(Emoji *emoji, QObject *parent)
    : QObject(parent)
    , m_emoji(emoji)
    , m_config(KSharedConfig::openConfig(u"rebreeze-clipboardrc"_s))
    , m_bridgeWatcher(new QDBusServiceWatcher(this))
{
    m_started.start();
    // off unless the user asked for it: without that, the program does not
    // even ask KWin for the protocol that sends keys
    if (pasteWanted()) m_paster = std::make_unique<Paster>();
    const KConfigGroup group = m_config->group(u"Emoji"_s);
    m_emoji->setRecent(group.readEntry("Recent", QStringList()));
    m_emoji->setTone(group.readEntry("Tone", 0));
    connect(m_emoji, &Emoji::toneChanged, this, [this] {
        m_config->group(u"Emoji"_s).writeEntry("Tone", m_emoji->tone());
        m_config->sync();
    });
    connect(m_emoji, &Emoji::recentChanged, this, [this] {
        m_config->group(u"Emoji"_s).writeEntry("Recent", m_emoji->recent());
        m_config->sync();
    });

    // the bridge went away (plasmashell restarts): Klipper's own interface until it is back
    m_bridgeWatcher->setConnection(QDBusConnection::sessionBus());
    m_bridgeWatcher->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(m_bridgeWatcher, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &name) {
        m_bridgeWatcher->removeWatchedService(name);
        if (name == m_bridge) m_bridge.clear();
    });

    // the chosen entry has reached the clipboard: now the keys may follow
    connect(KSystemClipboard::instance(), &KSystemClipboard::changed, this, [this](QClipboard::Mode mode) {
        if (mode == QClipboard::Clipboard) m_clipboardChanged = true;
    });
    m_pasteTimer.setInterval(30);
    connect(&m_pasteTimer, &QTimer::timeout, this, &Popup::pasteWhenReady);
    m_noticeTimer.setSingleShot(true);
    m_noticeTimer.setInterval(1300);
    connect(&m_noticeTimer, &QTimer::timeout, this, [this] { setOpen(false); });
}

bool Popup::registerOn()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerObject(u"/Popup"_s, this, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals)) return false;
    return bus.registerService(Service);
}

// ---- showing ---------------------------------------------------------------

void Popup::showHistory()
{
    show(u"history"_s);
}

void Popup::showEmoji()
{
    show(u"emoji"_s);
}

void Popup::show(const QString &mode)
{
    // the same shortcut again closes it
    if (m_open && m_mode == mode) {
        setOpen(false);
        return;
    }
    const bool wasHistory = m_open && m_mode == "history"_L1;
    if (m_mode != mode) {
        m_mode = mode;
        Q_EMIT modeChanged();
    }
    if (wasHistory) {
        m_history.clear();
        Q_EMIT closed();
    }
    m_noticeTimer.stop();
    if (!m_notice.isEmpty()) {
        m_notice.clear();
        Q_EMIT noticeChanged();
    }
    setOpen(true);
    if (mode == "history"_L1) load();
}

void Popup::hide()
{
    setOpen(false);
}

void Popup::close()
{
    setOpen(false);
}

void Popup::quit()
{
    setOpen(false);
    QCoreApplication::quit();
}

void Popup::setOpen(bool open)
{
    if (m_open == open) return;
    m_open = open;
    m_noticeTimer.stop();
    if (!open) {
        m_wantText.clear();
        if (m_mode == "history"_L1) {
            // nothing of the history stays in this program
            m_history.clear();
            Q_EMIT closed();
        }
        m_hidden.start();
    }
    Q_EMIT openChanged();
}

void Popup::load()
{
    m_history.setFilter(QString());
    if (!m_bridge.isEmpty()) {
        Q_EMIT opened();
        return;
    }
    // just started by the shortcut: the bridge has not said hello yet
    if (m_started.elapsed() < 1500) {
        QTimer::singleShot(450, this, [this] {
            if (m_open && m_mode == "history"_L1 && m_bridge.isEmpty()) loadFromKlipper();
        });
        return;
    }
    loadFromKlipper();
}

void Popup::loadFromKlipper()
{
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(klipperCall(u"getClipboardHistoryMenu"_s), 3000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        if (!m_open || m_mode != "history"_L1 || !m_bridge.isEmpty()) return;
        const QDBusPendingReply<QStringList> reply = *w;
        if (reply.isError()) m_history.setNone();
        else m_history.setTexts(reply.value());
    });
}

// ---- the bridge --------------------------------------------------------------

bool Popup::fromBridge()
{
    if (!calledFromDBus()) return false;
    const QString sender = message().service();
    if (sender == m_bridge) return true;
    const uint pid = connection().interface()->servicePid(sender);
    const QString program = QFileInfo(QFileInfo(u"/proc/%1/exe"_s.arg(pid)).canonicalFilePath()).fileName();
    if (program != "plasmashell"_L1 && program != "plasmawindowed"_L1) return false;
    m_bridge = sender;
    m_bridgeWatcher->addWatchedService(sender);
    return true;
}

void Popup::bridgeReady()
{
    if (!fromBridge()) return;
    if (m_open && m_mode == "history"_L1) Q_EMIT opened();
}

void Popup::setEntries(const QString &json)
{
    if (!fromBridge() || !m_open || m_mode != "history"_L1) return;
    m_history.setEntries(QJsonDocument::fromJson(json.toUtf8()).array());
}

void Popup::setText(const QString &uuid, const QString &text)
{
    if (!fromBridge() || uuid != m_wantText) return;
    m_wantText.clear();
    copyText(text);
    finish(false);
}

// ---- choosing ----------------------------------------------------------------

void Popup::copyText(const QString &text)
{
    auto *data = new QMimeData;
    data->setText(text);
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
}

void Popup::choose(const QString &uuid, bool plainText)
{
    if (uuid.isEmpty() || !m_open) return;
    m_clipboardChanged = false;
    if (m_history.source() == "bridge"_L1) {
        if (plainText) {
            // the whole text comes back with setText()
            m_wantText = uuid;
            Q_EMIT command(u"text"_s, uuid);
        } else {
            // Klipper puts the entry on the clipboard itself, with all its formats
            Q_EMIT command(u"select"_s, uuid);
            finish(true);
        }
        return;
    }
    // Klipper's interface: by position
    bool ok = false;
    const int position = uuid.mid(1).toInt(&ok);
    if (!ok) return;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(klipperCall(u"getClipboardHistoryItem"_s, {position}), 3000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QString> reply = *w;
        if (reply.isError() || !m_open) return;
        QDBusConnection::sessionBus().asyncCall(klipperCall(u"setClipboardContents"_s, {reply.value()}));
        finish(true);
    });
}

void Popup::remove(const QString &uuid)
{
    if (!m_history.limited()) Q_EMIT command(u"remove"_s, uuid);
}

void Popup::star(const QString &uuid, bool on)
{
    if (!m_history.limited()) Q_EMIT command(on ? u"star"_s : u"unstar"_s, uuid);
}

void Popup::clearAll()
{
    if (m_history.source() == "bridge"_L1) {
        Q_EMIT command(u"clear"_s, QString());
    } else if (m_history.source() == "klipper"_L1) {
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(klipperCall(u"clearClipboardHistory"_s), 3000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
            w->deleteLater();
            if (m_open && m_mode == "history"_L1) loadFromKlipper();
        });
    }
}

void Popup::pickEmoji(int row)
{
    const QString emoji = m_emoji->emojiAt(row);
    if (emoji.isEmpty() || !m_open) return;
    m_emoji->used(row);
    m_clipboardChanged = false;
    copyText(emoji);
    finish(false);
}

void Popup::finish(bool waitForClipboard)
{
    if (pastes()) {
        setOpen(false);
        m_waitForClipboard = waitForClipboard;
        m_pastePending = true;
        m_pasteTimer.start();
        return;
    }
    // no permission to send keys: say what happened, then close
    m_notice = i18n("Copied. Paste it with Ctrl+V.");
    Q_EMIT noticeChanged();
    m_noticeTimer.start();
}

void Popup::pasteWhenReady()
{
    if (!m_pastePending || m_open) {
        m_pastePending = false;
        m_pasteTimer.stop();
        return;
    }
    const qint64 gone = m_hidden.elapsed();
    // the window that had the focus has it back after the popup is gone;
    // an entry from Klipper is on the clipboard a moment later
    if (gone < 160) return;
    if (m_waitForClipboard && !m_clipboardChanged && gone < 700) return;
    m_pastePending = false;
    m_pasteTimer.stop();
    const QString keys = m_config->group(u"General"_s).readEntry("PasteKeys", u"shift-insert"_s);
    if (m_paster && m_paster->paste(keys == "ctrl-v"_L1 ? Paster::CtrlV : Paster::ShiftInsert)) {
        ++m_pasted;
        Q_EMIT pastedChanged();
    }
}

void Popup::place(QQuickWindow *window, qreal x, qreal y, qreal width, qreal height, qreal radius)
{
    if (!window) return;
    QPainterPath path;
    path.addRoundedRect(QRectF(x, y, width, height), radius, radius);
    KWindowEffects::enableBlurBehind(window, Glass::self()->blurActive() && width > 0, QRegion(path.toFillPolygon().toPolygon()));
}
