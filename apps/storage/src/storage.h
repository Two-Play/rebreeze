/*
    What the window sees: the overview (disks, the breakdown, the largest
    files and folders) and the clean-up categories, each measured and
    cleaned in a worker thread so the window never waits.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "cleaners.h"
#include "scan.h"

#include <QHash>
#include <QObject>
#include <QVariant>

#include <atomic>
#include <memory>

class Config;

// one clean-up category (Cleaners): its texts, state and items
class Category : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString id MEMBER m_id CONSTANT)
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QString explanation READ explanation CONSTANT)
    Q_PROPERTY(QString icon READ icon CONSTANT)
    // delete, trash, admin, own or info
    Q_PROPERTY(QString action READ action CONSTANT)
    Q_PROPERTY(QString actionText READ actionText CONSTANT)
    Q_PROPERTY(bool admin READ admin CONSTANT)
    // [{key, label, from, to, default, suffix}]
    Q_PROPERTY(QVariantList optionList READ optionList CONSTANT)
    // idle, scanning, ready, cleaning, unavailable, needsAuth, notScanned
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)
    Q_PROPERTY(QVariantMap info READ info NOTIFY changed)
    // what could go (not kept), and what is chosen
    Q_PROPERTY(qint64 size READ size NOTIFY changed)
    Q_PROPERTY(qint64 selectedSize READ selectedSize NOTIFY changed)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY changed)
    Q_PROPERTY(bool sizeKnown READ sizeKnown NOTIFY changed)
    // the result of the last clean-up: {ok, freed, count, message}
    Q_PROPERTY(QVariantMap lastResult READ lastResult NOTIFY changed)

public:
    Category(const QString &id, QObject *parent);
    QString title() const { return m_desc.value(QStringLiteral("title")).toString(); }
    QString explanation() const { return m_desc.value(QStringLiteral("explanation")).toString(); }
    QString icon() const { return m_desc.value(QStringLiteral("icon")).toString(); }
    QString action() const { return m_desc.value(QStringLiteral("action")).toString(); }
    QString actionText() const { return m_desc.value(QStringLiteral("actionText")).toString(); }
    bool admin() const { return m_desc.value(QStringLiteral("admin")).toBool(); }
    QVariantList optionList() const { return m_desc.value(QStringLiteral("options")).toList(); }
    QString state() const { return m_state; }
    QString message() const { return m_message; }
    QVariantList items() const { return m_items; }
    QVariantMap info() const { return m_info; }
    qint64 size() const;
    qint64 selectedSize() const;
    int selectedCount() const;
    bool sizeKnown() const;
    QVariantMap lastResult() const { return m_lastResult; }

    Q_INVOKABLE void setChecked(const QString &key, bool on);
    Q_INVOKABLE void setAllChecked(bool on);
    Q_INVOKABLE QVariantList selectedItems() const;

    QString id() const { return m_id; }
    void setState(const QString &state, const QString &message = QString());
    void setResult(const Cleaners::ScanResult &r);
    void setCleaned(const Cleaners::CleanResult &r);

Q_SIGNALS:
    void changed();

private:
    QString m_id;
    QVariantMap m_desc;
    QString m_state = QStringLiteral("idle");
    QString m_message;
    QVariantList m_items;
    QVariantMap m_info;
    QVariantMap m_lastResult;
};

class Storage : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList volumes READ volumes NOTIFY overviewChanged)
    Q_PROPERTY(QVariantList breakdown READ breakdown NOTIFY overviewChanged)
    Q_PROPERTY(QVariantList largeFiles READ largeFiles NOTIFY overviewChanged)
    Q_PROPERTY(QVariantList largeFolders READ largeFolders NOTIFY overviewChanged)
    // the used space of the disks the breakdown is about
    Q_PROPERTY(qint64 systemUsed READ systemUsed NOTIFY overviewChanged)
    Q_PROPERTY(qint64 systemTotal READ systemTotal NOTIFY overviewChanged)
    // 0 enough space, 1 low, 2 very low (the warning's limits)
    Q_PROPERTY(int spaceLevel READ spaceLevel NOTIFY overviewChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(qint64 scannedFiles READ scannedFiles NOTIFY progressChanged)
    Q_PROPERTY(QList<QObject *> categories READ categories CONSTANT)
    // whichever category is being cleaned (one at a time), else empty
    Q_PROPERTY(QString cleaning READ cleaning NOTIFY cleaningChanged)
    // the timer of the automatic clean-up is installed
    Q_PROPERTY(bool timerInstalled READ timerInstalled CONSTANT)
    // tests: what "Show in Files" was asked to show
    Q_PROPERTY(QString lastShown READ lastShown NOTIFY lastShownChanged)
    Q_PROPERTY(bool testMode READ testMode CONSTANT)

public:
    explicit Storage(Config *config, QObject *parent = nullptr);
    ~Storage() override;

    QVariantList volumes() const { return m_volumes; }
    QVariantList breakdown() const { return m_breakdown; }
    QVariantList largeFiles() const { return m_largeFiles; }
    QVariantList largeFolders() const { return m_largeFolders; }
    qint64 systemUsed() const { return m_systemUsed; }
    qint64 systemTotal() const { return m_systemTotal; }
    int spaceLevel() const { return m_spaceLevel; }
    bool scanning() const { return m_scanning; }
    qint64 scannedFiles() const { return m_progress.load(); }
    QList<QObject *> categories() const { return m_categories; }
    QString cleaning() const { return m_cleaning; }
    bool timerInstalled() const;
    QString lastShown() const { return m_lastShown; }
    bool testMode() const;

    Q_INVOKABLE void refresh();               // the overview
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void scanCategory(const QString &id);
    Q_INVOKABLE void scanAll();
    Q_INVOKABLE QObject *category(const QString &id) const;
    // the chosen items of the category (the page asked first)
    Q_INVOKABLE void clean(const QString &id);
    // snapshots: read them with administrator rights (snapper refused)
    Q_INVOKABLE void readSnapshotsAsAdmin();
    Q_INVOKABLE void setTimelineLimits(const QString &config, const QVariantMap &limits);
    // duplicates: look for them now
    Q_INVOKABLE void findDuplicates();
    Q_INVOKABLE void setDuplicateFolders(const QStringList &folders);
    // the automatic clean-up's rules, now: {freed, done, errors}
    Q_INVOKABLE void runRulesNow();
    Q_INVOKABLE QString formatSize(qint64 bytes) const;
    Q_INVOKABLE void showInFiles(const QString &path);
    Q_INVOKABLE QString homePath() const;
    Q_INVOKABLE QStringList defaultDuplicateFolders() const;

Q_SIGNALS:
    void overviewChanged();
    void scanningChanged();
    void progressChanged();
    void cleaningChanged();
    void lastShownChanged();
    // after a clean-up: what it freed, or what went wrong
    void cleaned(const QString &id, bool ok, qint64 freed, int count, const QString &message);
    void limitsChanged(const QString &config, bool ok, const QString &message);
    void rulesDone(qint64 freed, const QStringList &done, const QStringList &errors);

private:
    void scanWith(const QString &id, const QVariantMap &extra);
    void startNextClean();

    Config *m_config;
    QList<QObject *> m_categories;
    QVariantList m_volumes, m_breakdown, m_largeFiles, m_largeFolders;
    qint64 m_systemUsed = 0, m_systemTotal = 0;
    int m_spaceLevel = 0;
    bool m_scanning = false;
    std::atomic<qint64> m_progress{0};
    std::shared_ptr<std::atomic<bool>> m_cancel;
    QString m_cleaning;
    QStringList m_cleanQueue;
    QString m_lastShown;
    // options a category keeps for its next scans (snapshots read as
    // administrator, duplicates looked for)
    QHash<QString, QVariantMap> m_extra;
    HomeScan m_home;
    qint64 m_rpm = -1, m_flatpakSystem = 0;
    bool m_homeReady = false;
    void updateBreakdown();
    void updateVolumes();
    class QTimer *m_progressTimer = nullptr;
};
