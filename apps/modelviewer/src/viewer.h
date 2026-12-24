/*
    The model that is open, for the QML side of the 3D viewer: opening
    (command line, file dialog, drag and drop), the facts of the file and
    the numbers of the model (vertices, triangles, meshes, materials,
    animations), the recently opened files with a small picture of each,
    screenshots of the view, and the settings of the app
    (rebreeze-modelviewerrc). The model itself is shown by Qt Quick 3D's
    RuntimeLoader in ModelView.qml.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigGroup>

#include <QImage>
#include <QObject>
#include <QUrl>
#include <QVariant>

class QWindow;

class Viewer : public QObject
{
    Q_OBJECT
    // the file shown, empty on the start page
    Q_PROPERTY(QUrl source READ source NOTIFY currentChanged)
    Q_PROPERTY(QString fileName READ fileName NOTIFY currentChanged)
    Q_PROPERTY(QString filePath READ filePath NOTIFY currentChanged)
    // "glTF 2.0 (binary)", "Wavefront OBJ", …
    Q_PROPERTY(QString format READ format NOTIFY currentChanged)
    // the file size as text ("1.2 MiB")
    Q_PROPERTY(QString fileSize READ fileSize NOTIFY currentChanged)
    Q_PROPERTY(QString modified READ modified NOTIFY currentChanged)
    // the numbers of the model are being read (in the background)
    Q_PROPERTY(bool counting READ counting NOTIFY statsChanged)
    // they could be read
    Q_PROPERTY(bool hasStats READ hasStats NOTIFY statsChanged)
    Q_PROPERTY(int vertices READ vertices NOTIFY statsChanged)
    Q_PROPERTY(int triangles READ triangles NOTIFY statsChanged)
    Q_PROPERTY(int meshes READ meshes NOTIFY statsChanged)
    Q_PROPERTY(int materials READ materials NOTIFY statsChanged)
    // [{ name, seconds }] in the order of the file
    Q_PROPERTY(QVariantList animations READ animations NOTIFY statsChanged)
    // the file patterns of the formats the viewer opens
    Q_PROPERTY(QStringList nameFilters READ nameFilters CONSTANT)

    // [{ url, path, name, folder, thumbnail, when, exists }], newest first
    Q_PROPERTY(QVariantList recentFiles READ recentFiles NOTIFY recentChanged)

    // pictures the scene uses: the soft shadow under the model and the
    // checker pattern for the UV view (made once, in the cache folder)
    Q_PROPERTY(QUrl shadowTexture READ shadowTexture CONSTANT)
    Q_PROPERTY(QUrl checkerTexture READ checkerTexture CONSTANT)

    // ---- settings ----
    // "studio", "outdoor" or "neutral"
    Q_PROPERTY(QString lighting READ lighting WRITE setLighting NOTIFY settingsChanged)
    // "dark", "light", "gradient" or "transparent" (the window shows through)
    Q_PROPERTY(QString background READ background WRITE setBackground NOTIFY settingsChanged)
    Q_PROPERTY(bool showGrid READ showGrid WRITE setShowGrid NOTIFY settingsChanged)
    Q_PROPERTY(bool showShadow READ showShadow WRITE setShowShadow NOTIFY settingsChanged)
    // "shaded", "wireframe", "shadedWireframe", "normals" or "uv"
    Q_PROPERTY(QString displayMode READ displayMode WRITE setDisplayMode NOTIFY settingsChanged)
    Q_PROPERTY(bool textures READ textures WRITE setTextures NOTIFY settingsChanged)
    // the pane on the right: "" (closed), "scene" or "info"
    Q_PROPERTY(QString pane READ pane WRITE setPane NOTIFY settingsChanged)
    // animations start when a model is opened
    Q_PROPERTY(bool autoPlay READ autoPlay WRITE setAutoPlay NOTIFY settingsChanged)
    Q_PROPERTY(bool rememberRecent READ rememberRecent WRITE setRememberRecent NOTIFY settingsChanged)
    // the app draws its own title bar (as in Files and Terminal)
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY settingsChanged)

public:
    explicit Viewer(QObject *parent = nullptr);

    QUrl source() const { return m_source; }
    QString fileName() const;
    QString filePath() const { return m_source.toLocalFile(); }
    QString format() const { return m_format; }
    QString fileSize() const { return m_fileSize; }
    QString modified() const { return m_modified; }
    bool counting() const { return m_counting; }
    bool hasStats() const { return m_hasStats; }
    int vertices() const { return m_vertices; }
    int triangles() const { return m_triangles; }
    int meshes() const { return m_meshes; }
    int materials() const { return m_materials; }
    QVariantList animations() const { return m_animations; }
    QStringList nameFilters() const;
    QVariantList recentFiles() const;
    QUrl shadowTexture() const;
    QUrl checkerTexture() const;

    QString lighting() const;
    void setLighting(const QString &v);
    QString background() const;
    void setBackground(const QString &v);
    bool showGrid() const;
    void setShowGrid(bool on);
    bool showShadow() const;
    void setShowShadow(bool on);
    QString displayMode() const;
    void setDisplayMode(const QString &v);
    bool textures() const;
    void setTextures(bool on);
    QString pane() const;
    void setPane(const QString &v);
    bool autoPlay() const;
    void setAutoPlay(bool on);
    bool rememberRecent() const;
    void setRememberRecent(bool on);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool on);
    Q_INVOKABLE void resetSettings();

    // a 3D file; false (and failed()) when it cannot be opened
    Q_INVOKABLE bool open(const QUrl &url);
    // the first of several (drag and drop) that can be shown
    Q_INVOKABLE bool openFirst(const QList<QUrl> &urls);
    // the file dialog of the desktop
    Q_INVOKABLE void openDialog(QWindow *parent);
    // back to the start page
    Q_INVOKABLE void close();
    // a file the viewer opens (by its name)
    Q_INVOKABLE bool isModel(const QUrl &url) const;

    Q_INVOKABLE void removeRecent(const QString &path);
    Q_INVOKABLE void clearRecent();
    // the list as it was before "Clear the list", for a while
    Q_PROPERTY(bool canRestoreRecent READ canRestoreRecent NOTIFY recentChanged)
    bool canRestoreRecent() const { return !m_clearedFiles.isEmpty(); }
    Q_INVOKABLE void restoreRecent();
    // the small picture of the open file on the start page
    Q_INVOKABLE void saveThumbnail(const QVariant &image);

    // where a screenshot goes: asks with the file dialog; empty when cancelled
    // (the dialog does not block: the path comes with screenshotPathChosen)
    Q_INVOKABLE void askScreenshot(QWindow *parent);
    // the default place: Pictures/<model> 3D.png (numbered if taken)
    Q_INVOKABLE QString defaultScreenshotPath() const;
    Q_INVOKABLE bool saveImage(const QVariant &image, const QString &path);
    Q_INVOKABLE void showInFolder(const QString &path);

    // the timelines the RuntimeLoader made for the animations of the file,
    // in their order (Timeline objects of QtQuick.Timeline); their own
    // looping animations are stopped, the viewer sets the frame itself
    Q_INVOKABLE QVariantList timelines(QObject *root) const;
    // the window gets a new frame (own title bar on or off): its native
    // window is made again when it is shown
    Q_INVOKABLE void releaseWindow(QWindow *window);

Q_SIGNALS:
    void currentChanged();
    void statsChanged();
    void recentChanged();
    void settingsChanged();
    void failed(const QString &message);
    void screenshotSaved(const QString &path);
    void screenshotPathChosen(const QString &path);

private:
    void readStats();
    void addRecent(const QString &path);
    QString thumbnailPath(const QString &path) const;
    void writeSetting(const char *key, const QVariant &value);
    QString choice(const char *key, const QStringList &allowed) const;

    KConfigGroup m_config;
    KConfigGroup m_recent;
    QStringList m_clearedFiles;
    QStringList m_clearedTimes;
    QUrl m_source;
    QString m_format;
    QString m_fileSize;
    QString m_modified;
    bool m_counting = false;
    bool m_hasStats = false;
    int m_vertices = 0;
    int m_triangles = 0;
    int m_meshes = 0;
    int m_materials = 0;
    QVariantList m_animations;
    int m_generation = 0;
};

#ifdef REBREEZE_TEST_HOOKS
// development only: events and pictures for tests/pages.qml
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    // answers the open file dialog (a save dialog) with this file; whether there was one
    Q_INVOKABLE bool answerFileDialog(const QString &path);
    Q_INVOKABLE bool exists(const QString &path) const;
    // width, height, the share of pixels that differ from the corner
    // colour, and whether the picture has see-through pixels
    Q_INVOKABLE QVariantMap inspect(const QString &path) const;
    // the colour at x, y (0 … 1) of the window
    Q_INVOKABLE QColor pixel(QWindow *window, qreal x, qreal y) const;
    Q_INVOKABLE void wheel(QWindow *window, const QPointF &at, int delta, int modifiers = 0);
    Q_INVOKABLE void key(QWindow *window, int key, int modifiers = 0);
    Q_INVOKABLE void click(QWindow *window, const QPointF &at, int button = Qt::LeftButton, bool twice = false);
    Q_INVOKABLE void drag(QWindow *window, const QPointF &from, const QPointF &to, int button = Qt::LeftButton);
    Q_INVOKABLE QString configFile(const QString &name) const;
};
#endif
