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
    int progress = -1; // 0 … 100, -1 = not known
    QString status;
    virtual void start() = 0;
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
    explicit Store(QObject *parent = nullptr);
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

    Q_INVOKABLE void install(const QString &id, int offer = 0);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void launch(const QString &id);
    Q_INVOKABLE void checkUpdates();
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

private:
    void loaded(QList<App> apps);
    void readInstalled();
    void enqueue(Job *job);
    void next();
    QString appName(const QString &id) const;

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
    // "name", "recent" (newest release first)
    Q_PROPERTY(QString sort READ sort WRITE setSort NOTIFY filterChanged)
    Q_PROPERTY(int limit READ limit WRITE setLimit NOTIFY filterChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)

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

    Q_INVOKABLE QString idAt(int row) const;

Q_SIGNALS:
    void filterChanged();
    void countChanged();

private:
    void refilter();
    void refreshStates();
    QList<int> m_rows; // indexes into Store::apps()
    QString m_category, m_search, m_sort = QStringLiteral("name");
    bool m_installedOnly = false;
    QStringList m_ids;
    int m_limit = 0;
    bool m_pending = false;
};
