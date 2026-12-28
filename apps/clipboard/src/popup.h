/*
    The two popups and what they do: shown over D-Bus (the shortcuts start
    "rebreeze-clipboard --history" and "--emoji", which reach the program
    that already runs), fed by the bridge plasmoid, and ending in "on the
    clipboard" plus, when KWin allows it, the paste keys.

    D-Bus: org.kde.rebreeze.clipboard, /Popup, interface org.kde.rebreeze.clipboard
      showHistory(), showEmoji(), hide(), quit()
      to the bridge:   signals opened(), closed(), command(name, argument)
                       ("select", "text", "remove", "star", "unstar", "clear")
      from the bridge: bridgeReady(), setEntries(json), setText(uuid, text)
    The bridge's calls are only taken from plasmashell (or plasmawindowed).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "history.h"
#include "paster.h"

#include <KSharedConfig>

#include <QDBusContext>
#include <QElapsedTimer>
#include <QObject>
#include <QTimer>

#include <memory>

class Emoji;
class QDBusServiceWatcher;
class QQuickWindow;

class Popup : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.clipboard")
    Q_PROPERTY(bool open READ open NOTIFY openChanged)
    // "history" or "emoji"
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)
    // a line shown in the popup before it closes ("Copied …")
    Q_PROPERTY(QString notice READ notice NOTIFY noticeChanged)
    // choosing pastes into the focused window (else it only copies): only
    // when the user has turned that on ("./clipboard.sh paste on", [General]
    // Paste in rebreeze-clipboardrc) and KWin offers its fake input
    Q_PROPERTY(bool pastes READ pastes CONSTANT)
    Q_PROPERTY(History *history READ history CONSTANT)
    Q_PROPERTY(Emoji *emoji READ emoji CONSTANT)
    // how often the paste keys were sent (tests)
    Q_PROPERTY(int pasted READ pasted NOTIFY pastedChanged)
public:
    Popup(Emoji *emoji, QObject *parent = nullptr);

    bool registerOn();
    // the user's switch for pasting ("--paste on|off")
    static bool pasteWanted();
    static void setPasteWanted(bool on);
    bool open() const { return m_open; }
    QString mode() const { return m_mode; }
    QString notice() const { return m_notice; }
    bool pastes() const { return m_paster && m_paster->available(); }
    History *history() { return &m_history; }
    Emoji *emoji() { return m_emoji; }
    int pasted() const { return m_pasted; }

    // an entry of the history: on the clipboard (as plain text only when
    // asked), then pasted or announced
    Q_INVOKABLE void choose(const QString &uuid, bool plainText = false);
    Q_INVOKABLE void remove(const QString &uuid);
    Q_INVOKABLE void star(const QString &uuid, bool on);
    Q_INVOKABLE void clearAll();
    // row of the emoji model
    Q_INVOKABLE void pickEmoji(int row);
    Q_INVOKABLE void close();
    // the card's place in its window: blur behind exactly that
    Q_INVOKABLE void place(QQuickWindow *window, qreal x, qreal y, qreal width, qreal height, qreal radius);

public Q_SLOTS:
    Q_SCRIPTABLE void showHistory();
    Q_SCRIPTABLE void showEmoji();
    Q_SCRIPTABLE void hide();
    Q_SCRIPTABLE void quit();
    Q_SCRIPTABLE void bridgeReady();
    Q_SCRIPTABLE void setEntries(const QString &json);
    Q_SCRIPTABLE void setText(const QString &uuid, const QString &text);

Q_SIGNALS:
    Q_SCRIPTABLE void opened();
    Q_SCRIPTABLE void closed();
    Q_SCRIPTABLE void command(const QString &name, const QString &argument);
    void openChanged();
    void modeChanged();
    void noticeChanged();
    void pastedChanged();

private:
    void show(const QString &mode);
    void setOpen(bool open);
    void load();
    void loadFromKlipper();
    bool fromBridge();
    void copyText(const QString &text);
    // closes; pastes when allowed, else says "copied" first
    void finish(bool waitForClipboard);
    void pasteWhenReady();

    Emoji *m_emoji;
    History m_history;
    // only there when the user has turned pasting on
    std::unique_ptr<Paster> m_paster;
    KSharedConfig::Ptr m_config;
    QDBusServiceWatcher *m_bridgeWatcher;
    bool m_open = false;
    QString m_mode = QStringLiteral("history");
    QString m_notice;
    QString m_bridge;  // its bus name, empty: none
    QElapsedTimer m_started;
    // a plain-text request waiting for the bridge's answer
    QString m_wantText;
    // pasting after the popup is gone
    QTimer m_pasteTimer;
    QElapsedTimer m_hidden;
    bool m_pastePending = false;
    bool m_waitForClipboard = false;
    bool m_clipboardChanged = false;
    QTimer m_noticeTimer;
    int m_pasted = 0;
};
