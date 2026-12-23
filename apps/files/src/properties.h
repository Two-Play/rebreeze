/*
    What the properties window shows of one or more items: read through
    KIO (works for every place), the size of folders counted live, the
    permissions as three simple levels, the app that opens the type. apply()
    writes back a new name, permissions and default app.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KFileItem>
#include <KIO/DirectorySizeJob>

#include <QDateTime>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QUrl>
#include <QVariant>

class FileProperties : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QList<QUrl> urls READ urls WRITE setUrls NOTIFY urlsChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(QString iconName READ iconName NOTIFY changed)
    Q_PROPERTY(QUrl url READ url NOTIFY changed)
    Q_PROPERTY(QDateTime modifiedTime READ modifiedTime NOTIFY changed)
    Q_PROPERTY(bool canPreview READ canPreview NOTIFY changed)
    Q_PROPERTY(QString typeText READ typeText NOTIFY changed)
    Q_PROPERTY(QString mimeType READ mimeType NOTIFY changed)
    Q_PROPERTY(QString location READ location NOTIFY changed)
    Q_PROPERTY(QUrl locationUrl READ locationUrl NOTIFY changed)
    Q_PROPERTY(QString linkTarget READ linkTarget NOTIFY changed)
    Q_PROPERTY(QString created READ created NOTIFY changed)
    Q_PROPERTY(QString modified READ modified NOTIFY changed)
    Q_PROPERTY(QString accessed READ accessed NOTIFY changed)
    Q_PROPERTY(QString owner READ owner NOTIFY changed)
    Q_PROPERTY(QString group READ group NOTIFY changed)
    Q_PROPERTY(bool isDir READ isDir NOTIFY changed)
    Q_PROPERTY(bool allDirs READ allDirs NOTIFY changed)
    Q_PROPERTY(bool canRename READ canRename NOTIFY changed)
    Q_PROPERTY(bool canChmod READ canChmod NOTIFY changed)
    // 0 no access, 1 read, 2 read and write; -1 differs between the items
    Q_PROPERTY(int ownerAccess READ ownerAccess NOTIFY changed)
    Q_PROPERTY(int groupAccess READ groupAccess NOTIFY changed)
    Q_PROPERTY(int othersAccess READ othersAccess NOTIFY changed)
    Q_PROPERTY(bool executable READ executable NOTIFY changed)
    Q_PROPERTY(QString permissionsText READ permissionsText NOTIFY changed)
    Q_PROPERTY(QString sizeText READ sizeText NOTIFY sizeChanged)
    Q_PROPERTY(QString onDiskText READ onDiskText NOTIFY sizeChanged)
    Q_PROPERTY(QString containsText READ containsText NOTIFY sizeChanged)
    Q_PROPERTY(bool counting READ counting NOTIFY sizeChanged)
    // the drive it lies on
    Q_PROPERTY(QString driveText READ driveText NOTIFY changed)
    Q_PROPERTY(double driveUsed READ driveUsed NOTIFY changed)
    // [{id, name, iconName}], the current default first; "" if none
    Q_PROPERTY(QVariantList apps READ apps NOTIFY changed)
    Q_PROPERTY(QString defaultApp READ defaultApp NOTIFY changed)

public:
    explicit FileProperties(QObject *parent = nullptr);
    ~FileProperties() override;

    QList<QUrl> urls() const { return m_urls; }
    void setUrls(const QList<QUrl> &urls);
    bool ready() const { return m_ready; }
    int count() const { return m_items.size(); }
    QString name() const;
    QString iconName() const;
    QUrl url() const;
    QDateTime modifiedTime() const;
    bool canPreview() const;
    QString typeText() const;
    QString mimeType() const;
    QString location() const;
    QUrl locationUrl() const;
    QString linkTarget() const;
    QString created() const;
    QString modified() const;
    QString accessed() const;
    QString owner() const;
    QString group() const;
    bool isDir() const;
    bool allDirs() const;
    bool canRename() const;
    bool canChmod() const;
    int ownerAccess() const { return access(6); }
    int groupAccess() const { return access(3); }
    int othersAccess() const { return access(0); }
    bool executable() const;
    QString permissionsText() const;
    QString sizeText() const;
    QString onDiskText() const;
    QString containsText() const;
    bool counting() const { return m_sizeJob; }
    QString driveText() const;
    double driveUsed() const;
    QVariantList apps() const { return m_apps; }
    QString defaultApp() const { return m_defaultApp; }

    // levels as above, -1 keeps them as they are; "" when it worked
    Q_INVOKABLE QString apply(const QString &newName, int owner, int group, int others, bool executable, const QString &appId);

Q_SIGNALS:
    void urlsChanged();
    void changed();
    void sizeChanged();

private:
    void load();
    void loaded();
    void countSize();
    int access(int shift) const;
    QString dateOf(KFileItem::FileTimes which) const;

    QList<QUrl> m_urls;
    KFileItemList m_items;
    int m_generation = 0;
    int m_pending = 0;
    bool m_ready = false;
    QPointer<KIO::DirectorySizeJob> m_sizeJob;
    QTimer m_poll;
    KIO::filesize_t m_size = 0;
    KIO::filesize_t m_onDisk = 0;
    bool m_hasOnDisk = false;
    KIO::filesize_t m_files = 0;
    KIO::filesize_t m_dirs = 0;
    QVariantList m_apps;
    QString m_defaultApp;
};
