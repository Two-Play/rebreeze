/*
    The store: the catalogue, what is installed, and the jobs that install,
    remove and update apps – one at a time, in the order they were asked
    for. Distribution packages go through PackageKit (D-Bus, with KDE's
    usual password prompt), Flatpaks through the flatpak tool.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "catalog.h"

#include <QAbstractListModel>
#include <QDBusObjectPath>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantList>
#include <QWindow>

#include <algorithm>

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
    virtual void start() = 0;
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
    Q_PROPERTY(bool restartPending READ restartPending NOTIFY updatesChanged)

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
    bool restartPending() const { return m_restartPending; }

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
    Q_INVOKABLE void checkUpdates();
    // in the background: PackageKit fetches fresh package lists first
    // (without asking for a password), then checkUpdates()
    void refreshAndCheckUpdates();
    Q_INVOKABLE void updateAll();
    Q_INVOKABLE void restart();
    Q_INVOKABLE void reload();

    // development: the tests take pictures of the window
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);

Q_SIGNALS:
    void loadingChanged();
    void installedChanged();
    void jobsChanged();
    void updatesChanged();
    // something went wrong, for a message at the bottom
    void message(const QString &text, bool error);
    void detailsReady(const QString &id, int offer, const QVariantMap &details);

private:
    void loaded(QList<App> apps);
    void readInstalled();
    void enqueue(Job *job);
    void next();
    QString appName(const QString &id) const;
    void flatpakDetails(const QString &id, int offer, const Offer &o);
    void packageDetails(const QString &id, int offer, const Offer &o);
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
    bool m_restartPending = false;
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
