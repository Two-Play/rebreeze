/*
    The pictures of one folder and the one shown, for the QML side of the
    image viewer: opening, going through the folder (it follows changes),
    the facts of the picture (file, size, camera), and what can be done
    with it (trash, open with, show in the file manager, copy). The
    settings of the app live here as well (rebreeze-imageviewerrc).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigGroup>

#include <QFileInfo>
#include <QObject>
#include <QSize>
#include <QTimer>
#include <QUrl>
#include <QVariant>

class QFileSystemWatcher;
class QWindow;

class Viewer : public QObject
{
    Q_OBJECT
    // every picture of the folder, in the chosen order (the film strip)
    Q_PROPERTY(QList<QUrl> images READ images NOTIFY imagesChanged)
    Q_PROPERTY(int count READ count NOTIFY imagesChanged)
    Q_PROPERTY(int currentIndex READ currentIndex WRITE setCurrentIndex NOTIFY currentChanged)
    Q_PROPERTY(QUrl currentUrl READ currentUrl NOTIFY currentChanged)
    Q_PROPERTY(QString fileName READ fileName NOTIFY currentChanged)
    Q_PROPERTY(QString folderName READ folderName NOTIFY currentChanged)
    // size in pixels as shown (after the camera's orientation)
    Q_PROPERTY(QSize imageSize READ imageSize NOTIFY currentChanged)
    // more than one frame (GIF, WebP): shown with AnimatedImage
    Q_PROPERTY(bool animated READ animated NOTIFY currentChanged)
    // [{ group, label, value }]: file, picture, camera
    Q_PROPERTY(QVariantList details READ details NOTIFY currentChanged)
    // why the last file could not be opened, empty when it could
    Q_PROPERTY(QString error READ error NOTIFY currentChanged)
    // the file name patterns of every format the viewer reads
    Q_PROPERTY(QStringList nameFilters READ nameFilters CONSTANT)

    // ---- settings ----
    // the mouse wheel zooms (true) or goes to the next picture (false)
    Q_PROPERTY(bool wheelZooms READ wheelZooms WRITE setWheelZooms NOTIFY settingsChanged)
    // seconds per picture in the slide show
    Q_PROPERTY(int slideshowInterval READ slideshowInterval WRITE setSlideshowInterval NOTIFY settingsChanged)
    // after the last picture comes the first again
    Q_PROPERTY(bool wrapAround READ wrapAround WRITE setWrapAround NOTIFY settingsChanged)
    Q_PROPERTY(bool showFilmstrip READ showFilmstrip WRITE setShowFilmstrip NOTIFY settingsChanged)
    Q_PROPERTY(bool showInfo READ showInfo WRITE setShowInfo NOTIFY settingsChanged)
    Q_PROPERTY(bool confirmDelete READ confirmDelete WRITE setConfirmDelete NOTIFY settingsChanged)
    // "name" or "date" (oldest first)
    Q_PROPERTY(QString sortOrder READ sortOrder WRITE setSortOrder NOTIFY settingsChanged)
    // "window" (the app's colours) or "black"
    Q_PROPERTY(QString background READ background WRITE setBackground NOTIFY settingsChanged)
    // small pictures are enlarged to fill the window when fitted
    Q_PROPERTY(bool enlargeSmall READ enlargeSmall WRITE setEnlargeSmall NOTIFY settingsChanged)

public:
    explicit Viewer(QObject *parent = nullptr);

    QList<QUrl> images() const;
    int count() const { return m_files.size(); }
    int currentIndex() const { return m_index; }
    void setCurrentIndex(int index);
    QUrl currentUrl() const;
    QString fileName() const;
    QString folderName() const;
    QSize imageSize() const { return m_size; }
    bool animated() const { return m_animated; }
    QVariantList details() const { return m_details; }
    QString error() const { return m_error; }
    QStringList nameFilters() const;

    bool wheelZooms() const;
    void setWheelZooms(bool on);
    int slideshowInterval() const;
    void setSlideshowInterval(int seconds);
    bool wrapAround() const;
    void setWrapAround(bool on);
    bool showFilmstrip() const;
    void setShowFilmstrip(bool on);
    bool showInfo() const;
    void setShowInfo(bool on);
    bool confirmDelete() const;
    void setConfirmDelete(bool on);
    QString sortOrder() const;
    void setSortOrder(const QString &order);
    QString background() const;
    void setBackground(const QString &background);
    bool enlargeSmall() const;
    void setEnlargeSmall(bool on);
    Q_INVOKABLE void resetSettings();

    // a picture (its folder becomes the list), or a folder (its first picture)
    Q_INVOKABLE bool open(const QUrl &url);
    // the first of several (drag and drop) that can be shown
    Q_INVOKABLE bool openFirst(const QList<QUrl> &urls);
    // the file dialog of the desktop
    Q_INVOKABLE void openDialog(QWindow *parent);
    Q_INVOKABLE bool next();
    Q_INVOKABLE bool previous();
    Q_INVOKABLE void first();
    Q_INVOKABLE void last();
    // a file the viewer can show (by its name)
    Q_INVOKABLE bool isImage(const QUrl &url) const;

    // to the trash; the next picture takes its place
    Q_INVOKABLE void trashCurrent();
    // that file, whatever is shown now (the dialog was opened for it)
    Q_INVOKABLE void trashFile(const QUrl &url);
    // brings the file that was moved to the trash last back (the message's Undo)
    Q_INVOKABLE bool undoTrash();
    // [{ id, name, iconName }] of the apps for this kind of picture
    Q_INVOKABLE QVariantList apps() const;
    Q_INVOKABLE void openWith(const QString &storageId);
    // the desktop asks which app
    Q_INVOKABLE void openWithDialog();
    Q_INVOKABLE void showInFolder();
    // the picture (and its file) to the clipboard
    Q_INVOKABLE void copyImage();

Q_SIGNALS:
    void imagesChanged();
    void currentChanged();
    void settingsChanged();
    void trashed(const QString &name);
    void restored(const QString &name);
    void failed(const QString &message);

private:
    void rescan();
    void scheduleRescan();
    void setCurrentFile(const QString &path);
    void readCurrent();
    QStringList listFolder(const QString &folder) const;
    void writeSetting(const char *key, const QVariant &value);

    KConfigGroup m_config;
    QString m_folder;
    QString m_trashedPath;
    QUrl m_trashedUrl;
    QStringList m_files;
    int m_index = -1;
    QSize m_size;
    bool m_animated = false;
    QVariantList m_details;
    QString m_error;
    QFileSystemWatcher *m_watcher;
    QTimer m_rescan;
    QStringList m_suffixes;
};

#ifdef REBREEZE_TEST_HOOKS
// development only: pictures and events for tests/pages.qml
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    // test pictures in a folder: plain colours and shapes, one with a
    // camera's EXIF facts, one turned by its EXIF orientation; returns
    // their names
    Q_INVOKABLE QStringList makeImages(const QString &folder);
    // a large grey-scale picture (a gradient) "<folder>/big.png", to see that
    // the fitted view does not decode it in full; its path, or empty
    Q_INVOKABLE QString makeLargeImage(const QString &folder, int width, int height);
    Q_INVOKABLE bool exists(const QString &path) const;
    // the names in the trash of the (private) data folder
    Q_INVOKABLE QStringList trash() const;
    Q_INVOKABLE void wheel(QWindow *window, const QPointF &at, int delta, int modifiers = 0);
    // a key press through the window's shortcuts
    Q_INVOKABLE void key(QWindow *window, int key, int modifiers = 0);
    Q_INVOKABLE void click(QWindow *window, const QPointF &at, int button = Qt::LeftButton, bool twice = false);
    Q_INVOKABLE void drag(QWindow *window, const QPointF &from, const QPointF &to);
    Q_INVOKABLE QString configFile(const QString &name) const;
};
#endif
