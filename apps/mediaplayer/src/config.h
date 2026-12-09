/*
    The settings of the media player (rebreeze-mediaplayerrc), and what
    it keeps between starts: volume, shuffle and repeat, the play queue.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KSharedConfig>
#include <QObject>
#include <QStringList>
#include <QVariant>

class Config : public QObject
{
    Q_OBJECT
    Q_PROPERTY(qreal volume READ volume WRITE setVolume NOTIFY changed)
    Q_PROPERTY(bool muted READ muted WRITE setMuted NOTIFY changed)
    Q_PROPERTY(bool shuffle READ shuffle WRITE setShuffle NOTIFY changed)
    // "off", "all" or "one"
    Q_PROPERTY(QString repeat READ repeat WRITE setRepeat NOTIFY changed)
    // seconds for the arrow keys and the skip buttons
    Q_PROPERTY(int seekStep READ seekStep WRITE setSeekStep NOTIFY changed)
    // keep the play queue for the next start
    Q_PROPERTY(bool rememberQueue READ rememberQueue WRITE setRememberQueue NOTIFY changed)
    // open the playing view when a video starts
    Q_PROPERTY(bool videoFullView READ videoFullView WRITE setVideoFullView NOTIFY changed)
    Q_PROPERTY(bool sidebarCollapsed READ sidebarCollapsed WRITE setSidebarCollapsed NOTIFY changed)
    // the folders of the library; the XDG music and video folders unless set
    Q_PROPERTY(QStringList musicFolders READ musicFolders WRITE setMusicFolders NOTIFY foldersChanged)
    Q_PROPERTY(QStringList videoFolders READ videoFolders WRITE setVideoFolders NOTIFY foldersChanged)
    Q_PROPERTY(QStringList defaultMusicFolders READ defaultMusicFolders CONSTANT)
    Q_PROPERTY(QStringList defaultVideoFolders READ defaultVideoFolders CONSTANT)
    // the queue of the last session (urls) and the song that played
    Q_PROPERTY(QStringList savedQueue READ savedQueue CONSTANT)
    Q_PROPERTY(int savedIndex READ savedIndex CONSTANT)

public:
    explicit Config(QObject *parent = nullptr);

    qreal volume() const;
    void setVolume(qreal v);
    bool muted() const;
    void setMuted(bool on);
    bool shuffle() const;
    void setShuffle(bool on);
    QString repeat() const;
    void setRepeat(const QString &mode);
    int seekStep() const;
    void setSeekStep(int s);
    bool rememberQueue() const;
    void setRememberQueue(bool on);
    bool videoFullView() const;
    void setVideoFullView(bool on);
    bool sidebarCollapsed() const;
    void setSidebarCollapsed(bool on);
    QStringList musicFolders() const;
    void setMusicFolders(const QStringList &folders);
    QStringList videoFolders() const;
    void setVideoFolders(const QStringList &folders);
    QStringList defaultMusicFolders() const;
    QStringList defaultVideoFolders() const;
    QStringList savedQueue() const;
    int savedIndex() const;

    Q_INVOKABLE void saveQueue(const QStringList &urls, int index);
    // a folder chosen in a dialog (url) as a path
    Q_INVOKABLE static QString pathOf(const QUrl &url);

Q_SIGNALS:
    void changed();
    void foldersChanged();

private:
    template<typename T>
    T read(const char *key, const T &def) const;
    template<typename T>
    void write(const char *key, const T &value);
    KSharedConfigPtr m_config;
};
