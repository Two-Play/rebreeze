/*
    Archives (zip, 7z, tar.gz, …), like the Explorer: opened as folders
    through KIO's archive workers, extracted with KIO (progress in the
    notifications, Ctrl+Z takes it back) and made with 7z or tar.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QUrl>
#include <QVariant>

class Files;

class Archives : public QObject
{
    Q_OBJECT
    // which archives can be made here: [{ format, text }]
    Q_PROPERTY(QVariantList formats READ formats CONSTANT)

public:
    explicit Archives(Files *files, QObject *parent = nullptr);

    QVariantList formats() const;

    // an archive that opens as a folder
    Q_INVOKABLE bool canBrowse(const QString &mimeType) const;
    // an archive that can be extracted (also rar with 7z)
    Q_INVOKABLE bool isArchive(const QString &mimeType) const;
    // the folder inside: zip:/path/a.zip/
    Q_INVOKABLE QUrl browseUrl(const QUrl &file, const QString &mimeType) const;
    // the archive file a folder inside it belongs to, or an empty url
    Q_INVOKABLE QUrl archiveFile(const QUrl &url) const { return fileOf(url); }
    static QUrl fileOf(const QUrl &url);
    // the name without the archive's extension: "a" for a.tar.gz
    Q_INVOKABLE QString baseName(const QString &fileName) const;

    // into folder; subfolder: always into a folder of the archive's name,
    // otherwise only when the archive holds more than one thing
    Q_INVOKABLE void extract(const QList<QUrl> &archives, const QUrl &folder, bool subfolder);
    // into the folder of the first url; gives the archive's url
    Q_INVOKABLE QUrl compress(const QList<QUrl> &urls, const QString &format);

private:
    void extractOne(const QUrl &archive, const QString &mimeType, const QUrl &folder, bool subfolder);
    void copyOut(const QList<QUrl> &sources, const QUrl &target, bool as, const QUrl &folder, const QUrl &shown);
    QUrl freeUrl(const QUrl &folder, const QString &name) const;

    Files *m_files;
};
