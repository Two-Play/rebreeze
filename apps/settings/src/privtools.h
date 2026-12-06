/*
    Helpers for the "Privacy & security", "Update" and "Accessibility"
    pages that plain Sys cannot do: file search (Baloo) state and lists,
    the apps in the activity history, what each program sends as
    feedback, the push notification service (KUnifiedPush) and the trash
    folders of each drive with their limits (ktrashrc).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class PrivTools : public QObject
{
    Q_OBJECT
    // bumps after every change made here, so QML re-reads its bindings
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    // [{program, mode, description}], filled in the background
    Q_PROPERTY(QVariantList feedbackSources READ feedbackSources NOTIFY feedbackChanged)
    // [{program, path, count, latest, report}]: what each program really
    // sent (KUserFeedback audit log); latest: time of the newest report
    // (ms since the epoch), report: its sources as [{id, description,
    // mode, value}], value as one readable line
    Q_PROPERTY(QVariantList feedbackAudits READ feedbackAudits NOTIFY feedbackChanged)
    // the programs are still being asked what they send
    Q_PROPERTY(bool feedbackLoading READ feedbackLoading NOTIFY feedbackChanged)
    // trash folders: [{path, name, icon, size, total, mount}]; size -1 while counting
    Q_PROPERTY(QVariantList trashes READ trashes NOTIFY trashChanged)
public:
    explicit PrivTools(QObject *parent = nullptr);

    int revision() const { return m_revision; }
    Q_INVOKABLE void touch();

    // ---- File search ------------------------------------------------
    // what "balooctl6 status" says, in numbers: {running, state, indexed,
    // waiting, failed, size}
    Q_INVOKABLE QVariantMap balooStatus() const;
    // a list option of balooctl6 config ("includeFolders", "excludeFolders",
    // "excludeMimetypes", "excludeFilters")
    Q_INVOKABLE QStringList balooList(const QString &option) const;
    // add or remove a value of such a list; tells the indexer
    Q_INVOKABLE void balooListChange(const QString &option, const QString &value, bool add);
    // a plain option ("hidden", "contentIndexing"): yes/no
    Q_INVOKABLE void balooSet(const QString &option, bool on);
    // size of the index file in bytes (0 if there is none)
    Q_INVOKABLE double balooIndexFileSize() const;
    // the indexer re-reads its configuration
    Q_INVOKABLE void balooUpdateConfig();

    // ---- Activity history -------------------------------------------
    // desktop ids of apps that have entries in the history database
    Q_INVOKABLE QStringList historyApps() const;

    // ---- Feedback ---------------------------------------------------
    QVariantList feedbackSources() const { return m_sources; }
    QVariantList feedbackAudits() const { return m_audits; }
    bool feedbackLoading() const { return m_sourcesLoading; }
    // asks the programs again and re-reads the audit logs
    Q_INVOKABLE void loadFeedbackSources();

    // ---- Push notifications -----------------------------------------
    // a push service of any kind runs / the one of KDE runs
    Q_INVOKABLE bool pushHasDistributor() const;
    Q_INVOKABLE bool pushHasKdeDistributor() const;
    // 0 unknown, 1 idle, 2 connected, 3 no network, 4 authentication error, 5 not set up
    Q_INVOKABLE int pushStatus() const;
    Q_INVOKABLE QString pushError() const;
    Q_INVOKABLE QString pushProviderId() const;
    Q_INVOKABLE QVariantMap pushProviderConfig(const QString &id) const;
    Q_INVOKABLE void setPushProvider(const QString &id, const QVariantMap &config);
    // [{token, service, description}]
    Q_INVOKABLE QVariantList pushClients() const;
    Q_INVOKABLE void pushUnregister(const QString &token);

    // ---- Trash ------------------------------------------------------
    QVariantList trashes() const { return m_trashes; }
    Q_INVOKABLE void loadTrashes();
    Q_INVOKABLE QVariant trashRead(const QString &trashPath, const QString &key, const QVariant &fallback) const;
    Q_INVOKABLE void trashWrite(const QString &trashPath, const QString &key, const QVariant &value);
    Q_INVOKABLE QString formatSize(double bytes) const;

Q_SIGNALS:
    void changed();
    void feedbackChanged();
    void trashChanged();

private:
    QString runC(const QString &program, const QStringList &args, int timeout = 5000) const;
    void changedNow();

    int m_revision = 0;
    QVariantList m_sources;
    QVariantList m_audits;
    void loadFeedbackAudits();
    bool m_sourcesLoading = false;
    QVariantList m_trashes;
};
