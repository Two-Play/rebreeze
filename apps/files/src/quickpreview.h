/*
    Space in the file list: the quick preview (apps/quicklook, a program
    of its own) shows the selection without starting its app.

    It is reached over D-Bus (org.kde.rebreeze.quicklook, see
    apps/quicklook/src/preview.h) and started when it is not running.
    Moving the selection while it is open shows the next file there; its
    arrow keys select the file here.

    QuickPreview.toggle(urls, index, window)   Space: open, or close when open
                                               (then the files do not matter)
    QuickPreview.update(urls, index)           the selection moved
    QuickPreview.open                          it shows something
    QuickPreview.owner                         the view that opened it
    signal fileChanged(url)                    its arrow keys went to url

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QUrl>
#include <QVariant>

class QWindow;

class QuickPreview : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool open READ isOpen NOTIFY openChanged)
    Q_PROPERTY(QObject *owner MEMBER m_owner NOTIFY ownerChanged)
    // the program was found (else Space does nothing)
    Q_PROPERTY(bool available READ available CONSTANT)
    // for the tests: the last request, { mode, urls, index }
    Q_PROPERTY(QVariantMap lastRequest MEMBER m_lastRequest NOTIFY requested)

public:
    explicit QuickPreview(QObject *parent = nullptr);

    bool isOpen() const { return m_open; }
    bool available() const;

    Q_INVOKABLE void toggle(const QList<QUrl> &urls, int index, QWindow *window);
    Q_INVOKABLE void update(const QList<QUrl> &urls, int index);

public Q_SLOTS:
    // from the preview over D-Bus
    void onShownChanged(bool shown);
    void onFileChanged(const QString &url);

Q_SIGNALS:
    void openChanged();
    void ownerChanged();
    void requested();
    void fileChanged(const QUrl &url);

private:
    void setOpen(bool open);
    void show(const QStringList &files, int index, const QString &token);
    QString program() const;

    bool m_open = false;
    QPointer<QObject> m_owner;
    QVariantMap m_lastRequest;
    // the test drives it without the program
    bool m_fake = false;
};
