/*
    The "Details" and "Checksum" pages of the properties window for one
    file: technical facts and, when KFileMetaData is there, what the file
    says about itself (picture size, camera, artist, …), read in the
    background; checksums are computed on request, also in the background.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QUrl>
#include <QVariant>

#include <atomic>
#include <memory>

class FileDetails : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QUrl url READ url WRITE setUrl NOTIFY urlChanged)
    // [{group, label, value}]
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY entriesChanged)
    Q_PROPERTY(bool canHash READ canHash NOTIFY urlChanged)
    // algorithm id -> hex digest, filled in as they are computed
    Q_PROPERTY(QVariantMap checksums READ checksums NOTIFY checksumsChanged)
    // the algorithm being computed, "" when none
    Q_PROPERTY(QString hashing READ hashing NOTIFY checksumsChanged)
    // methods whose file could not be read
    Q_PROPERTY(QStringList failed READ failed NOTIFY checksumsChanged)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)

public:
    explicit FileDetails(QObject *parent = nullptr);
    ~FileDetails() override;

    QUrl url() const { return m_url; }
    void setUrl(const QUrl &url);
    QVariantList entries() const { return m_entries; }
    bool loading() const { return m_loading; }
    bool canHash() const;
    QVariantMap checksums() const { return m_checksums; }
    QString hashing() const { return m_hashing; }
    QStringList failed() const { return m_failed; }
    double progress() const { return m_progress; }

    // "md5", "sha1", "sha256", "sha512"
    Q_INVOKABLE void compute(const QString &algorithm);
    Q_INVOKABLE void cancel();
    // the algorithm a pasted checksum belongs to (by its length), "" if none
    Q_INVOKABLE QString algorithmFor(const QString &checksum) const;
    // the pasted text without spaces and in lower case
    Q_INVOKABLE QString normalized(const QString &checksum) const;
    Q_INVOKABLE void copy(const QString &text) const;

Q_SIGNALS:
    void urlChanged();
    void entriesChanged();
    void checksumsChanged();
    void progressChanged();

private:
    void load();

    QUrl m_url;
    QVariantList m_entries;
    bool m_loading = false;
    QVariantMap m_checksums;
    QString m_hashing;
    QString m_pending;
    QStringList m_failed;
    double m_progress = 0;
    // shared with the worker threads, so a closed window stops them
    std::shared_ptr<std::atomic_bool> m_stop = std::make_shared<std::atomic_bool>(false);
    int m_generation = 0;
};
