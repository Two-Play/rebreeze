/*
    What the "Update" page shows beyond its settings: the state of the
    updates (last check, last install, a restart that is due, an update
    waiting for the restart), the connection (metered or not) and the
    history of past updates – from dnf's history where dnf is there (it
    also has what was done in a terminal), else from PackageKit's list of
    transactions. The settings themselves are written by the page into
    the files Discover uses (see apps/store/src/updatepolicy.h, which this
    shares with the store).

    Nothing here needs root: reading the history, asking PackageKit and
    NetworkManager is allowed to every user; taking back an update that
    waits for the restart (Offline.Cancel) is allowed to the active
    session by PackageKit's polkit rules.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QObject>
#include <QVariantList>

class Updates : public QObject
{
    Q_OBJECT
    // [{id, when, kind ("update", "install", "remove", "downgrade",
    //   "other"), ok, count, title, source ("dnf" or "PackageKit"),
    //   packages: [{name, version, action}] (PackageKit: right away; dnf:
    //   after packagesOf(id))}], newest first
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)
    Q_PROPERTY(bool historyLoading READ historyLoading NOTIFY historyChanged)
    // where the history came from: "dnf", "PackageKit" or ""
    Q_PROPERTY(QString historySource READ historySource NOTIFY historyChanged)
    Q_PROPERTY(bool metered READ metered NOTIFY changed)
    // image based (Silverblue, Kinoite): rpm-ostree, its own policy
    Q_PROPERTY(bool atomic READ atomic CONSTANT)
    // rpm-ostree's AutomaticUpdatePolicy (none, check, stage), "" elsewhere
    Q_PROPERTY(QString ostreePolicy READ ostreePolicy NOTIFY changed)
    // PackageKit has an update ready for the next restart
    Q_PROPERTY(bool offlinePrepared READ offlinePrepared NOTIFY changed)
    // updates installed at once need: "", "session" or "system"
    Q_PROPERTY(QString restartNeeded READ restartNeeded NOTIFY changed)
    // a restart is due (offlinePrepared or restartNeeded "system")
    Q_PROPERTY(bool rebootPending READ rebootPending NOTIFY changed)
    Q_PROPERTY(QDateTime lastCheck READ lastCheck NOTIFY changed)
    Q_PROPERTY(QDateTime lastInstall READ lastInstall NOTIFY changed)
    // when the tray watcher looks next (invalid: never)
    Q_PROPERTY(QDateTime nextCheck READ nextCheck NOTIFY changed)

public:
    explicit Updates(QObject *parent = nullptr);

    QVariantList history() const { return m_history; }
    bool historyLoading() const { return m_loading > 0; }
    QString historySource() const { return m_source; }
    bool metered() const { return m_metered; }
    bool atomic() const;
    QString ostreePolicy() const { return m_ostreePolicy; }
    bool offlinePrepared() const { return m_offline; }
    QString restartNeeded() const { return m_restartNeeded; }
    bool rebootPending() const { return m_offline || m_restartNeeded == QLatin1String("system"); }
    QDateTime lastCheck() const { return m_lastCheck; }
    QDateTime lastInstall() const;
    QDateTime nextCheck() const;

    // the state again (after a setting changed, or the page opened)
    Q_INVOKABLE void refresh();
    // the history again; source "dnf", "packagekit" or "" (dnf if there)
    Q_INVOKABLE void refreshHistory(const QString &source = QString());
    // the packages of one dnf transaction: packagesReady(id, packages)
    Q_INVOKABLE void packagesOf(int id);
    // the update prepared for the restart is not installed then
    Q_INVOKABLE void cancelOffline();
    Q_INVOKABLE void restart();
    Q_INVOKABLE void logout();
    // the tray watcher looks for updates now (if it runs)
    Q_INVOKABLE void checkNow();

Q_SIGNALS:
    void changed();
    void historyChanged();
    void packagesReady(int id, const QVariantList &packages);
    // the answer of cancelOffline and checkNow (action; "" = done)
    void done(const QString &action, const QString &error);

private:
    void dnfHistory();
    void packageKitHistory();
    QVariantList m_history;
    int m_loading = 0;
    QString m_source;
    bool m_metered = false;
    QString m_ostreePolicy;
    bool m_offline = false;
    QString m_restartNeeded;
    QDateTime m_lastCheck;
    QDateTime m_lastInstalled; // from the state the store writes
};
