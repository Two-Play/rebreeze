/*
    The store: the catalogue, what is installed, and the jobs that install,
    remove and update apps – one at a time, in the order they were asked
    for. Distribution packages go through PackageKit (D-Bus, with KDE's
    usual password prompt), Flatpaks through the flatpak tool.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "catalog.h"
#include "updatepolicy.h"

#include <QAbstractListModel>
#include <QDate>
#include <QDBusObjectPath>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QSet>
#include <QVariantList>
#include <QWindow>

#include <algorithm>
#include <functional>

class Store;

// one thing to do; finished(ok, message) when done
class Job : public QObject
{
    Q_OBJECT
public:
    QString appId; // "" for "all updates"
    QString action; // "install", "remove", "update"
    QString title; // what the user sees
    QString icon;
    int progress = -1; // 0 … 100 over the whole job, -1 = not known yet
    QString status;
    // updates: the entries of Store::updates this job brings up to date
    // (their "key"), and the ones that failed with why
    QStringList keys;
    QHash<QString, QString> keyErrors;
    // system packages were downloaded and are installed at the next restart
    bool restartNeeded = false;
    // system packages: installed at the next restart (PackageKit's offline
    // update) or right away; downloadOnly: only fetched, nothing installed
    bool offline = true;
    bool downloadOnly = false;
    // tests only: the simulated run ends with this error
    QString testError;
    virtual void start() = 0;
    // stops the job (the running part: flatpak is asked to end, PackageKit
    // gets Cancel); it then finishes as failed with "Cancelled."
    virtual void cancel() { cancelled = true; }
    bool cancelled = false;
    // the store ended it because it reported nothing for too long
    bool timedOut = false;
    // the progress only goes forward: steps that start again at 0 (a
    // runtime, then the app) must not look like a new install. Reaching
    // 100 % before the job is done (unpacking, registering, the next part)
    // shows "Finishing…" with a running bar instead of standing at 100 %.
    void advance(int p)
    {
        if (p < 0 || m_finishing || p <= progress) return;
        if (p >= 100) {
            m_finishing = true;
            progress = -1;
            status = finishingText();
        } else {
            progress = p;
        }
        Q_EMIT changed();
    }
    bool finishing() const { return m_finishing; }

protected:
    static QString finishingText();
    bool m_finishing = false;
Q_SIGNALS:
    void changed();
    void finished(bool ok, const QString &message);
};

class Store : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(int appCount READ appCount NOTIFY loadingChanged)
    Q_PROPERTY(int installedCount READ installedCount NOTIFY installedChanged)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(QVariantList updates READ updates NOTIFY updatesChanged)
    Q_PROPERTY(bool checkingUpdates READ checkingUpdates NOTIFY updatesChanged)
    Q_PROPERTY(bool updatesChecked READ updatesChecked NOTIFY updatesChanged)
    // the last check could not ask PackageKit or flatpak: its list is incomplete
    Q_PROPERTY(bool updatesFailed READ updatesFailed NOTIFY updatesChanged)
    Q_PROPERTY(bool restartPending READ restartPending NOTIFY restartPendingChanged)
    // how each update ended, by its key: {ok, error, atRestart}
    Q_PROPERTY(QVariantMap updateResults READ updateResults NOTIFY updateResultsChanged)
    // updates still to do (not done, not waiting for the restart)
    Q_PROPERTY(int pendingUpdates READ pendingUpdates NOTIFY updateResultsChanged)
    // when system updates are installed: "now", "restart" or "ask" (the
    // settings page; Discover's UseOfflineUpdates)
    Q_PROPERTY(QString applyMode READ applyMode NOTIFY policyChanged)
    // automatic updates are paused until this day
    Q_PROPERTY(bool paused READ paused NOTIFY policyChanged)
    Q_PROPERTY(QDate pausedUntil READ pausedUntil NOTIFY policyChanged)
    // what installed updates still need: "", "session" (log out) or
    // "system" (restart); stays for this boot (or session)
    Q_PROPERTY(QString restartNeeded READ restartNeeded NOTIFY restartChanged)
    // open apps that were updated and use the new version after they
    // start again: [{key, appId, name, icon, kind}]
    Q_PROPERTY(QVariantList restartApps READ restartApps NOTIFY restartChanged)
    // what the updates still to do need once installed: {level, apps: [names]}
    Q_PROPERTY(QVariantMap restartSummary READ restartSummary NOTIFY updateResultsChanged)

public:
    // catalogue = false: no app catalogue (for the update watcher in the
    // tray, which only counts updates)
    explicit Store(QObject *parent = nullptr, bool catalogue = true);
    static Store *instance();

    bool loading() const { return m_loading; }
    int appCount() const { return m_apps.size(); }
    int installedCount() const;
    QVariantList jobs() const;
    QVariantList updates() const { return m_updates; }
    bool checkingUpdates() const { return m_checking > 0; }
    bool updatesChecked() const { return m_updatesChecked; }
    // the last check could not ask PackageKit: its list is incomplete
    bool updatesFailed() const { return m_updatesFailed; }
    bool restartPending() const { return m_restartPending; }
    QVariantMap updateResults() const { return m_updateResults; }
    int pendingUpdates() const;
    QString applyMode() const { return m_policy.apply; }
    bool paused() const { return m_policy.paused(); }
    QDate pausedUntil() const { return m_policy.pausedUntil; }
    const UpdatePolicy::Settings &policy() const { return m_policy; }
    QString restartNeeded() const { return m_restartNeeded; }
    QVariantList restartApps() const { return m_restartApps; }
    QVariantMap restartSummary() const;

    const QList<App> &apps() const { return m_apps; }
    int indexOf(const QString &id) const { return m_index.value(id, -1); }
    // the job for an app (queued or running), or null
    Job *jobFor(const QString &appId) const;

    // everything about one app, for its page
    Q_INVOKABLE QVariantMap app(const QString &id) const;
    // a few well-known apps for the start page (only those available)
    Q_INVOKABLE QStringList featured() const;
    // [{id, name, icon}] of the main categories
    Q_INVOKABLE QVariantList categories() const;
    Q_INVOKABLE QString sourceName(const QString &origin) const;
    // the finer AppStream categories inside a main one that have apps:
    // [{id, name, count}], most apps first
    Q_INVOKABLE QVariantList subcategories(const QString &category) const;
    // permissions and sizes of one way to get an app; slow, so the answer
    // comes later with detailsReady(id, offer, {downloadSize, installedSize,
    // permissions: [{icon, title, detail, level}], sandbox: 0 … 2})
    Q_INVOKABLE void requestDetails(const QString &id, int offer);

    Q_INVOKABLE void install(const QString &id, int offer = 0);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void launch(const QString &id);
    // takes a job of this app out of the queue, or stops it when it runs ("" = all updates)
    Q_INVOKABLE void cancel(const QString &appId);
    // opens a link from the catalogue or an update text: only http, https and mailto
    Q_INVOKABLE void openUrl(const QString &url);
    Q_INVOKABLE void checkUpdates();
    // in the background: PackageKit fetches fresh package lists first
    // (without asking for a password), then checkUpdates()
    Q_INVOKABLE void refreshAndCheckUpdates();
    // mode for system packages: "now", "restart", or "" for the setting
    // ("ask" asks before, in the page)
    Q_INVOKABLE void updateAll(const QString &mode = QString());
    // one update (its "key" from updates): a Flatpak right away, a system
    // package installed now or at the next restart, like updateAll
    Q_INVOKABLE void update(const QString &key, const QString &mode = QString());
    // the automatic run (the tray watcher): only these kinds; install =
    // false only downloads
    void autoUpdate(bool packages, bool flatpaks, bool install, bool offline);
    // the settings again (after the settings page changed them)
    Q_INVOKABLE void reloadPolicy();
    // the connection is metered (NetworkManager); waits up to 2 s (tests)
    Q_INVOKABLE bool metered() const;
    // the same without waiting: done(metered) in context's thread, not
    // after context is gone
    void askMetered(QObject *context, std::function<void(bool)> done) const;
    // for QML: the answer comes as meteredAnswered
    Q_INVOKABLE void askMetered();
    // see UpdatePolicy::automaticPlan
    Q_INVOKABLE QVariantMap automaticPlan(bool metered) const;
    // see UpdatePolicy::classify
    Q_INVOKABLE QVariantMap classifyRestart(const QString &kind, const QString &name, uint pkRestart, bool running) const;
    // what the tray icon shows: {active, icon, title, detail, reboot,
    // notify (a pop-up for new updates is wanted), security}
    Q_INVOKABLE QVariantMap trayState(bool storeOpen) const;
    Q_INVOKABLE void logout();
    // quits an updated open app and starts it again
    Q_INVOKABLE void restartApp(const QString &key);
    // "Later": the page stops offering the restart (the tray and the
    // settings page still show it)
    Q_INVOKABLE void dismissRestart();
    Q_PROPERTY(bool restartDismissed READ restartDismissed NOTIFY restartChanged)
    bool restartDismissed() const { return m_restartDismissed; }
    // what the source tells about one update beyond the list (change log,
    // advisories, sizes); slow, so the answer comes with updateDetailsReady
    Q_INVOKABLE void requestUpdateDetails(const QString &key);
    Q_INVOKABLE void restart();
    Q_INVOKABLE void reload();

    // development: the tests take pictures of the window
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    // tests only (REBREEZE_STORE_TEST): made-up updates instead of the real
    // ones; in tests every job is only simulated, nothing is changed
    Q_INVOKABLE void showTestUpdates();
    // tests: a job that reports nothing (ended by the watchdog)
    Q_INVOKABLE void testHang();
    bool testMode() const { return m_test; }
    // tests only: changes the (private) configuration, and pretends the
    // given programs run
    Q_INVOKABLE void testWriteConfig(const QString &file, const QString &group, const QString &key, const QVariant &value);
    Q_INVOKABLE QStringList testRestartedApps() const { return m_testRestarted; }

Q_SIGNALS:
    // the answer to askMetered()
    void meteredAnswered(bool metered);
    void loadingChanged();
    void installedChanged();
    void jobsChanged();
    void updatesChanged();
    // something went wrong, for a message at the bottom
    void message(const QString &text, bool error);
    void detailsReady(const QString &id, int offer, const QVariantMap &details);
    void updateResultsChanged();
    void restartPendingChanged();
    void policyChanged();
    void restartChanged();
    void updateDetailsReady(const QString &key, const QVariantMap &details);

private:
    void loaded(QList<App> apps);
    void readInstalled();
    void enqueue(Job *job);
    void next();
    QString appName(const QString &id) const;
    void flatpakDetails(const QString &id, int offer, const Offer &o);
    void packageDetails(const QString &id, int offer, const Offer &o);
    // the update entry with this key, or an empty map
    QVariantMap updateEntry(const QString &key) const;
    bool coveredByJob(const QString &key) const;
    // once all sources answered: installed versions, release notes and
    // what already waits for the restart
    // (asynchronous: the check counts as running until it is done)
    void finishCheck();
    void finishCheckWith(const QStringList &prepared);
    void completeCheck(const QStringList &prepared, const QSet<QString> &runningFlatpaks);
    void simulate(Job *job);
    // restart levels of the updates (classify), once the check is done;
    // runningFlatpaks: the Flatpak apps running now
    void classifyUpdates(const QSet<QString> &runningFlatpaks = {});
    // restartApp: waits (asynchronously) until the app has quit, then starts it
    void waitForQuit(const QVariantMap &app, const QList<int> &pids, int tries);
    // a job that installed updates now: what they need afterwards
    void afterInstall(Job *job, bool ok);
    void setRestartNeeded(const QString &level);
    UpdatePolicy::Settings m_policy;
    QString m_restartNeeded;
    QVariantList m_restartApps;
    bool m_restartDismissed = false;
    QStringList m_testRestarted;
    QHash<QString, QVariantMap> m_updateDetails; // key → what was found
    QHash<QString, QString> m_flatpakInstalled; // "--user|id|branch" → version
    QVariantMap m_updateResults;
    bool m_test = false;
    QHash<QString, QVariantMap> m_details; // "id|offer" → what was found

    QList<App> m_apps;
    QHash<QString, int> m_index;
    QSet<QString> m_rpms;
    bool m_loading = true;
    QList<Job *> m_queue;
    QPointer<Job> m_running;
    QVariantList m_updates;
    int m_checking = 0;
    bool m_updatesChecked = false;
    bool m_updatesFailed = false;
    QPointer<QProcess> m_rpmQuery;
    bool m_restartPending = false;
    int m_jobTimeout = 60 * 60 * 1000;
};

// a filtered, sorted list of apps for a page
class AppModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString category READ category WRITE setCategory NOTIFY filterChanged)
    Q_PROPERTY(QString search READ search WRITE setSearch NOTIFY filterChanged)
    Q_PROPERTY(bool installedOnly READ installedOnly WRITE setInstalledOnly NOTIFY filterChanged)
    Q_PROPERTY(QStringList ids READ ids WRITE setIds NOTIFY filterChanged)
    // "name", "released" (newest release first), "recent" (the same, only apps with pictures)
    Q_PROPERTY(QString sort READ sort WRITE setSort NOTIFY filterChanged)
    Q_PROPERTY(int limit READ limit WRITE setLimit NOTIFY filterChanged)
    // a finer AppStream category ("Photography"), "" = all
    Q_PROPERTY(QString subcategory READ subcategory WRITE setSubcategory NOTIFY filterChanged)
    // "" = all, "flatpak" or "package"
    Q_PROPERTY(QString kind READ kind WRITE setKind NOTIFY filterChanged)
    Q_PROPERTY(bool hideInstalled READ hideInstalled WRITE setHideInstalled NOTIFY filterChanged)
    // pages of pageSize apps (0 = all at once); page counts from 0
    Q_PROPERTY(int pageSize READ pageSize WRITE setPageSize NOTIFY filterChanged)
    Q_PROPERTY(int page READ page WRITE setPage NOTIFY pageChanged)
    Q_PROPERTY(int pageCount READ pageCount NOTIFY countChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // all apps that match, over all pages
    Q_PROPERTY(int total READ total NOTIFY countChanged)

public:
    enum Roles { IdRole = Qt::UserRole + 1, NameRole, SummaryRole, IconRole, InstalledRole, BusyRole, ProgressRole, SourcesRole, DeveloperRole, InstalledSourceRole };
    explicit AppModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString category() const { return m_category; }
    void setCategory(const QString &c);
    QString search() const { return m_search; }
    void setSearch(const QString &s);
    bool installedOnly() const { return m_installedOnly; }
    void setInstalledOnly(bool on);
    QStringList ids() const { return m_ids; }
    void setIds(const QStringList &ids);
    QString sort() const { return m_sort; }
    void setSort(const QString &s);
    int limit() const { return m_limit; }
    void setLimit(int l);
    int count() const { return m_rows.size(); }
    QString subcategory() const { return m_subcategory; }
    void setSubcategory(const QString &c);
    QString kind() const { return m_kind; }
    void setKind(const QString &k);
    bool hideInstalled() const { return m_hideInstalled; }
    void setHideInstalled(bool on);
    int pageSize() const { return m_pageSize; }
    void setPageSize(int n);
    int page() const { return m_page; }
    void setPage(int p);
    int pageCount() const { return m_pageSize > 0 ? std::max(1, int((m_all.size() + m_pageSize - 1) / m_pageSize)) : 1; }
    int total() const { return m_all.size(); }

    Q_INVOKABLE QString idAt(int row) const;

Q_SIGNALS:
    void filterChanged();
    void countChanged();
    void pageChanged();

private:
    void refilter();
    void refreshStates();
    void showPage();
    QList<int> m_all; // every match, indexes into Store::apps()
    QList<int> m_rows; // the ones on the current page
    QString m_category, m_search, m_sort = QStringLiteral("name");
    QString m_subcategory, m_kind;
    bool m_installedOnly = false;
    bool m_hideInstalled = false;
    int m_pageSize = 0;
    int m_page = 0;
    QStringList m_ids;
    int m_limit = 0;
    bool m_pending = false;
};
