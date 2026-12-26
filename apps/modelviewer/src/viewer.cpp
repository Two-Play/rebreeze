/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "viewer.h"
#include "modelstats.h"
#include "testhooks.h"

#include <KFormat>
#include <KIO/OpenFileManagerWindowJob>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QGuiApplication>
#include <QLocale>
#include <QMouseEvent>
#include <QPainter>
#include <QPointer>
#include <QQuickWindow>
#include <QRadialGradient>
#include <QStandardPaths>
#include <QTest>
#include <QThreadPool>
#include <QWheelEvent>

#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

namespace
{
constexpr int kMaxRecent = 12;

// the endings the viewer opens; the RuntimeLoader (assimp) reads them all
const QStringList &suffixes()
{
    static const QStringList s = {u"gltf"_s, u"glb"_s, u"obj"_s, u"stl"_s, u"ply"_s, u"fbx"_s,
                                  u"dae"_s, u"3ds"_s, u"3mf"_s, u"off"_s};
    return s;
}

QString formatName(const QString &path)
{
    const QString suffix = QFileInfo(path).suffix().toLower();
    QFile f(path);
    QByteArray head;
    if (f.open(QIODevice::ReadOnly)) head = f.read(512);
    if (suffix == u"gltf"_s) return i18n("glTF 2.0");
    if (suffix == u"glb"_s) return i18n("glTF 2.0 (binary)");
    if (suffix == u"obj"_s) return i18n("Wavefront OBJ");
    if (suffix == u"stl"_s) {
        // ASCII files start with "solid" and have "facet" soon after
        const bool ascii = head.startsWith("solid") && head.contains("facet");
        return ascii ? i18n("STL (text)") : i18n("STL (binary)");
    }
    if (suffix == u"ply"_s) return head.contains("format ascii") ? i18n("PLY (text)") : i18n("PLY (binary)");
    if (suffix == u"fbx"_s) return i18n("Autodesk FBX");
    if (suffix == u"dae"_s) return i18n("COLLADA");
    if (suffix == u"3ds"_s) return i18n("3D Studio");
    if (suffix == u"3mf"_s) return i18n("3D Manufacturing Format");
    return suffix.toUpper();
}

QString cacheFolder(const QString &sub)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + u'/' + sub;
    QDir().mkpath(dir);
    return dir;
}

}

Viewer::Viewer(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-modelviewerrc"_s)->group(u"General"_s))
    , m_recent(KSharedConfig::openConfig(u"rebreeze-modelviewerrc"_s)->group(u"Recent"_s))
{
}

// ---- settings ----------------------------------------------------------------

void Viewer::writeSetting(const char *key, const QVariant &value)
{
    m_config.writeEntry(key, value);
    m_config.sync();
    Q_EMIT settingsChanged();
}

QString Viewer::choice(const char *key, const QStringList &allowed) const
{
    const QString v = m_config.readEntry(key, allowed.first());
    return allowed.contains(v) ? v : allowed.first();
}

#define CHOICE(get, set, key, ...)                                                   \
    QString Viewer::get() const { return choice(key, {__VA_ARGS__}); }               \
    void Viewer::set(const QString &v)                                               \
    {                                                                                \
        const QStringList allowed{__VA_ARGS__};                                      \
        if (v != get() && allowed.contains(v)) writeSetting(key, v);                 \
    }
CHOICE(lighting, setLighting, "Lighting", u"studio"_s, u"outdoor"_s, u"neutral"_s)
CHOICE(background, setBackground, "Background", u"dark"_s, u"light"_s, u"gradient"_s, u"transparent"_s)
CHOICE(displayMode, setDisplayMode, "DisplayMode", u"shaded"_s, u"wireframe"_s, u"shadedWireframe"_s, u"normals"_s, u"uv"_s)
CHOICE(pane, setPane, "Pane", u""_s, u"scene"_s, u"info"_s)
#undef CHOICE

#define SWITCH(get, set, key, def)                                                   \
    bool Viewer::get() const { return m_config.readEntry(key, def); }               \
    void Viewer::set(bool on) { if (on != get()) writeSetting(key, on); }
SWITCH(showGrid, setShowGrid, "ShowGrid", true)
SWITCH(showShadow, setShowShadow, "ShowShadow", true)
SWITCH(textures, setTextures, "Textures", true)
SWITCH(autoPlay, setAutoPlay, "AutoPlay", true)
SWITCH(ownTitleBar, setOwnTitleBar, "OwnTitleBar", false)
#undef SWITCH

bool Viewer::rememberRecent() const { return m_config.readEntry("RememberRecent", true); }
void Viewer::setRememberRecent(bool on)
{
    if (on == rememberRecent()) return;
    writeSetting("RememberRecent", on);
    if (!on) clearRecent();
}

void Viewer::resetSettings()
{
    const bool frame = ownTitleBar();
    m_config.deleteGroup();
    // the frame changes only with its own switch
    if (frame) m_config.writeEntry("OwnTitleBar", true);
    m_config.sync();
    Q_EMIT settingsChanged();
}

// ---- opening -------------------------------------------------------------------

QStringList Viewer::nameFilters() const
{
    QStringList out;
    for (const QString &s : suffixes()) out << u"*."_s + s;
    return out;
}

bool Viewer::isModel(const QUrl &url) const
{
    return url.isLocalFile() && suffixes().contains(QFileInfo(url.toLocalFile()).suffix().toLower());
}

QString Viewer::fileName() const
{
    return m_source.isEmpty() ? QString() : QFileInfo(m_source.toLocalFile()).fileName();
}

bool Viewer::open(const QUrl &input)
{
    const QUrl url = input.isLocalFile() || !input.scheme().isEmpty() ? input : QUrl::fromLocalFile(input.toString());
    if (!url.isLocalFile()) {
        Q_EMIT failed(i18n("Only files on this computer can be opened."));
        return false;
    }
    const QFileInfo info(url.toLocalFile());
    if (!info.exists() || !info.isFile()) {
        Q_EMIT failed(i18n("“%1” does not exist.", info.fileName()));
        return false;
    }
    if (!isModel(url)) {
        Q_EMIT failed(i18n("“%1” is not a 3D model this app can open.", info.fileName()));
        return false;
    }
    m_source = QUrl::fromLocalFile(info.absoluteFilePath());
    m_format = formatName(info.absoluteFilePath());
    m_fileSize = KFormat().formatByteSize(double(info.size()));
    m_modified = QLocale().toString(info.lastModified(), QLocale::ShortFormat);
    // in the list first: the view may find at once (while handling
    // currentChanged) that the file cannot be shown, and take it out again
    addRecent(info.absoluteFilePath());
    readStats();
    Q_EMIT currentChanged();
    return true;
}

bool Viewer::openFirst(const QList<QUrl> &urls)
{
    for (const QUrl &u : urls)
        if (isModel(u)) return open(u);
    if (!urls.isEmpty()) Q_EMIT failed(i18n("None of these files is a 3D model this app can open."));
    return false;
}

void Viewer::openDialog(QWindow *parent)
{
    const QString start = m_source.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::HomeLocation)
                                             : QFileInfo(m_source.toLocalFile()).absolutePath();
    auto *dialog = new QFileDialog(nullptr, i18n("Open a 3D model"), start,
                                   i18n("3D models (%1)", nameFilters().join(u' ')));
    dialog->setFileMode(QFileDialog::ExistingFile);
    dialog->setAcceptMode(QFileDialog::AcceptOpen);
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->winId();
    if (parent && dialog->windowHandle()) dialog->windowHandle()->setTransientParent(parent);
    connect(dialog, &QFileDialog::urlSelected, this, [this](const QUrl &url) { open(url); });
    dialog->open();
}

void Viewer::close()
{
    if (m_source.isEmpty()) return;
    ++m_generation;
    m_source.clear();
    m_format.clear();
    m_fileSize.clear();
    m_modified.clear();
    m_counting = m_hasStats = false;
    m_vertices = m_triangles = m_meshes = m_materials = 0;
    m_animations.clear();
    Q_EMIT currentChanged();
    Q_EMIT statsChanged();
}

void Viewer::readStats()
{
    const int generation = ++m_generation;
    m_counting = true;
    m_hasStats = false;
    m_vertices = m_triangles = m_meshes = m_materials = 0;
    m_animations.clear();
    Q_EMIT statsChanged();
    const QString path = m_source.toLocalFile();
    QPointer<Viewer> self(this);
    QThreadPool::globalInstance()->start([self, path, generation] {
        const ModelStats s = ModelStats::read(path);
        QMetaObject::invokeMethod(qApp, [self, s, generation] {
            if (!self || generation != self->m_generation) return;
            self->m_counting = false;
            self->m_hasStats = s.ok;
            self->m_vertices = s.vertices;
            self->m_triangles = s.triangles;
            self->m_meshes = s.meshes;
            self->m_materials = s.materials;
            QVariantList anims;
            for (const auto &a : s.animations)
                anims << QVariantMap{{u"name"_s, a.name.isEmpty() ? i18n("Animation %1", anims.size() + 1) : a.name},
                                     {u"seconds"_s, a.seconds}};
            self->m_animations = anims;
            Q_EMIT self->statsChanged();
        });
    });
}

// ---- recent files --------------------------------------------------------------

QString Viewer::thumbnailPath(const QString &path) const
{
    const QByteArray hash = QCryptographicHash::hash(QFile::encodeName(path), QCryptographicHash::Sha1).toHex();
    return cacheFolder(u"thumbnails"_s) + u'/' + QString::fromLatin1(hash) + u".png"_s;
}

void Viewer::addRecent(const QString &path)
{
    // a new entry: the old list is not brought back over it
    m_clearedFiles.clear();
    m_clearedTimes.clear();
    if (!rememberRecent()) return;
    QStringList files = m_recent.readEntry("Files", QStringList());
    QStringList times = m_recent.readEntry("Times", QStringList());
    while (times.size() < files.size()) times << QString();
    const int at = files.indexOf(path);
    if (at >= 0) {
        files.removeAt(at);
        times.removeAt(at);
    }
    files.prepend(path);
    times.prepend(QDateTime::currentDateTime().toString(Qt::ISODate));
    while (files.size() > kMaxRecent) {
        QFile::remove(thumbnailPath(files.takeLast()));
        times.removeLast();
    }
    m_recent.writeEntry("Files", files);
    m_recent.writeEntry("Times", times);
    m_recent.sync();
    Q_EMIT recentChanged();
}

QVariantList Viewer::recentFiles() const
{
    QVariantList out;
    const QStringList files = m_recent.readEntry("Files", QStringList());
    const QStringList times = m_recent.readEntry("Times", QStringList());
    const QDate today = QDate::currentDate();
    for (int i = 0; i < files.size(); ++i) {
        const QFileInfo info(files.at(i));
        const QString thumb = thumbnailPath(files.at(i));
        const QDateTime when = QDateTime::fromString(times.value(i), Qt::ISODate);
        QString whenText;
        if (when.isValid())
            whenText = when.date() == today ? QLocale().toString(when.time(), QLocale::ShortFormat)
                                            : QLocale().toString(when.date(), QLocale::ShortFormat);
        out << QVariantMap{{u"url"_s, QUrl::fromLocalFile(files.at(i))},
                           {u"path"_s, files.at(i)},
                           {u"name"_s, info.fileName()},
                           {u"folder"_s, QDir::toNativeSeparators(info.absolutePath()).replace(QDir::homePath(), u"~"_s)},
                           {u"format"_s, info.suffix().toUpper()},
                           {u"thumbnail"_s, QFileInfo::exists(thumb) ? QUrl::fromLocalFile(thumb) : QUrl()},
                           {u"when"_s, whenText},
                           {u"exists"_s, info.exists()}};
    }
    return out;
}

void Viewer::removeRecent(const QString &path)
{
    QStringList files = m_recent.readEntry("Files", QStringList());
    QStringList times = m_recent.readEntry("Times", QStringList());
    const int at = files.indexOf(path);
    if (at < 0) return;
    files.removeAt(at);
    if (at < times.size()) times.removeAt(at);
    QFile::remove(thumbnailPath(path));
    m_recent.writeEntry("Files", files);
    m_recent.writeEntry("Times", times);
    m_recent.sync();
    Q_EMIT recentChanged();
}

void Viewer::restoreRecent()
{
    if (m_clearedFiles.isEmpty()) return;
    QStringList files = m_clearedFiles, times = m_clearedTimes;
    // what was opened since stays on top
    const QStringList now = m_recent.readEntry("Files", QStringList());
    const QStringList nowTimes = m_recent.readEntry("Times", QStringList());
    for (int i = int(now.size()) - 1; i >= 0; --i) {
        const int at = int(files.indexOf(now.at(i)));
        if (at >= 0) { files.removeAt(at); if (at < times.size()) times.removeAt(at); }
        files.prepend(now.at(i));
        times.prepend(nowTimes.value(i));
    }
    m_clearedFiles.clear();
    m_clearedTimes.clear();
    m_recent.writeEntry("Files", files);
    m_recent.writeEntry("Times", times);
    m_recent.sync();
    Q_EMIT recentChanged();
}

void Viewer::clearRecent()
{
    const QStringList files = m_recent.readEntry("Files", QStringList());
    if (!files.isEmpty()) {
        m_clearedFiles = files;
        m_clearedTimes = m_recent.readEntry("Times", QStringList());
    }
    for (const QString &f : files) QFile::remove(thumbnailPath(f));
    m_recent.deleteGroup();
    m_recent.sync();
    Q_EMIT recentChanged();
}

void Viewer::saveThumbnail(const QVariant &image)
{
    const QImage img = image.value<QImage>();
    if (img.isNull() || m_source.isEmpty() || !rememberRecent()) return;
    const QString path = m_source.toLocalFile();
    if (!m_recent.readEntry("Files", QStringList()).contains(path)) return;
    // a square from the middle, small
    const int side = std::min(img.width(), img.height());
    const QImage square = img.copy((img.width() - side) / 2, (img.height() - side) / 2, side, side);
    if (square.scaled(192, 192, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).save(thumbnailPath(path)))
        Q_EMIT recentChanged();
}

// ---- screenshots ---------------------------------------------------------------

QString Viewer::defaultScreenshotPath() const
{
    QString folder = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    if (folder.isEmpty() || !QDir(folder).exists()) folder = QDir::homePath();
    const QString base = m_source.isEmpty() ? i18n("3D view") : QFileInfo(m_source.toLocalFile()).completeBaseName();
    QString path = folder + u'/' + base + u".png"_s;
    for (int n = 2; QFileInfo::exists(path); ++n) path = folder + u'/' + u"%1 (%2).png"_s.arg(base).arg(n);
    return path;
}

void Viewer::askScreenshot(QWindow *parent)
{
    auto *dialog = new QFileDialog(nullptr, i18n("Save a picture of the view"), defaultScreenshotPath(), i18n("PNG picture (*.png)"));
    dialog->setAcceptMode(QFileDialog::AcceptSave);
    dialog->setDefaultSuffix(u"png"_s);
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    // the tests answer a dialog of their own (the desktop's cannot be reached from here)
    if (!TEST_ENV("REBREEZE_MODELVIEWER_TEST").isEmpty()) dialog->setOption(QFileDialog::DontUseNativeDialog);
    dialog->winId();
    if (parent && dialog->windowHandle()) dialog->windowHandle()->setTransientParent(parent);
    connect(dialog, &QFileDialog::accepted, this, [this, dialog] {
        if (!dialog->selectedFiles().isEmpty()) Q_EMIT screenshotPathChosen(dialog->selectedFiles().constFirst());
    });
    dialog->open();
}

bool Viewer::saveImage(const QVariant &image, const QString &path)
{
    const QImage img = image.value<QImage>();
    if (img.isNull() || path.isEmpty()) {
        Q_EMIT failed(i18n("The picture could not be made."));
        return false;
    }
    if (!img.save(path, "PNG")) {
        Q_EMIT failed(i18n("“%1” could not be saved.", QFileInfo(path).fileName()));
        return false;
    }
    Q_EMIT screenshotSaved(path);
    return true;
}

void Viewer::showInFolder(const QString &path)
{
    KIO::highlightInFileManager({QUrl::fromLocalFile(path.isEmpty() ? m_source.toLocalFile() : path)});
}

// ---- the scene -------------------------------------------------------------------

QVariantList Viewer::timelines(QObject *root) const
{
    QVariantList out;
    if (!root) return out;
    const auto all = root->findChildren<QObject *>();
    for (QObject *o : all) {
        if (o->inherits("QQuickTimelineAnimation")) o->setProperty("running", false);
        else if (o->inherits("QQuickTimeline")) out << QVariant::fromValue(o);
    }
    return out;
}

void Viewer::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

QUrl Viewer::shadowTexture() const
{
    const QString path = cacheFolder(u"textures"_s) + u"/shadow-2.png"_s;
    if (!QFileInfo::exists(path)) {
        const int size = 256;
        QImage img(size, size, QImage::Format_ARGB32_Premultiplied);
        img.fill(Qt::transparent);
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing);
        QRadialGradient g(QPointF(size / 2.0, size / 2.0), size / 2.0);
        // soft towards the edge, like a shadow of an overcast sky
        for (int i = 0; i <= 10; ++i) {
            const qreal t = i / 10.0;
            g.setColorAt(t, QColor(0, 0, 0, int(200 * std::pow(1 - t, 1.8))));
        }
        p.fillRect(img.rect(), g);
        p.end();
        img.save(path);
    }
    return QUrl::fromLocalFile(path);
}

QUrl Viewer::checkerTexture() const
{
    const QString path = cacheFolder(u"textures"_s) + u"/uvcheck-1.png"_s;
    if (!QFileInfo::exists(path)) {
        const int size = 512, cells = 8, cell = size / cells;
        QImage img(size, size, QImage::Format_RGB32);
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing);
        QFont font = p.font();
        font.setPixelSize(cell / 3);
        font.setBold(true);
        p.setFont(font);
        for (int y = 0; y < cells; ++y) {
            for (int x = 0; x < cells; ++x) {
                // the colour says the column, the brightness the row: a
                // stretched or turned texture shows at once
                const QColor hue = QColor::fromHsvF(x / qreal(cells), 0.55, 0.95 - 0.06 * y);
                const bool odd = (x + y) % 2;
                const QRect r(x * cell, y * cell, cell, cell);
                p.fillRect(r, odd ? hue : QColor(245, 245, 245));
                p.setPen(odd ? QColor(255, 255, 255) : hue.darker(160));
                p.drawText(r, Qt::AlignCenter, QString(QChar(u'A' + x)) + QString::number(cells - y));
            }
        }
        p.end();
        img.save(path);
    }
    return QUrl::fromLocalFile(path);
}

// ---- tests -----------------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

bool TestTools::exists(const QString &path) const
{
    return QFileInfo::exists(path);
}

QVariantMap TestTools::inspect(const QString &path) const
{
    const QImage img = QImage(path).convertToFormat(QImage::Format_ARGB32);
    if (img.isNull()) return {};
    const QRgb corner = img.pixel(0, 0);
    qint64 differ = 0, clear = 0;
    for (int y = 0; y < img.height(); ++y) {
        const QRgb *row = reinterpret_cast<const QRgb *>(img.constScanLine(y));
        for (int x = 0; x < img.width(); ++x) {
            const QRgb c = row[x];
            if (qAlpha(c) < 250) ++clear;
            if (std::abs(qRed(c) - qRed(corner)) + std::abs(qGreen(c) - qGreen(corner)) + std::abs(qBlue(c) - qBlue(corner))
                    + std::abs(qAlpha(c) - qAlpha(corner)) > 40)
                ++differ;
        }
    }
    const qreal all = qreal(img.width()) * img.height();
    return {{u"width"_s, img.width()}, {u"height"_s, img.height()}, {u"covered"_s, differ / all}, {u"transparent"_s, clear / all}};
}

QColor TestTools::pixel(QWindow *window, qreal x, qreal y) const
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return {};
    const QImage img = quick->grabWindow();
    return img.pixelColor(std::clamp(int(x * img.width()), 0, img.width() - 1), std::clamp(int(y * img.height()), 0, img.height() - 1));
}

void TestTools::wheel(QWindow *window, const QPointF &at, int delta, int modifiers)
{
    if (!window) return;
    QWheelEvent e(at, window->mapToGlobal(at), QPoint(), QPoint(0, delta), Qt::NoButton, Qt::KeyboardModifiers(modifiers), Qt::NoScrollPhase, false);
    QCoreApplication::sendEvent(window, &e);
}

void TestTools::key(QWindow *window, int key, int modifiers)
{
    QTest::keyClick(window, Qt::Key(key), Qt::KeyboardModifiers(modifiers));
}

void TestTools::click(QWindow *window, const QPointF &at, int button, bool twice)
{
    if (twice) QTest::mouseDClick(window, Qt::MouseButton(button), {}, at.toPoint());
    else QTest::mouseClick(window, Qt::MouseButton(button), {}, at.toPoint());
}

void TestTools::drag(QWindow *window, const QPointF &from, const QPointF &to, int button)
{
    if (!window) return;
    static quint64 time = 1000;
    const auto b = Qt::MouseButton(button);
    auto send = [window, b](QEvent::Type type, const QPointF &at, Qt::MouseButtons buttons) {
        QMouseEvent e(type, at, window->mapToGlobal(at), type == QEvent::MouseMove ? Qt::NoButton : b, buttons, Qt::NoModifier);
        // a real time step: handlers ignore moves without one
        e.setTimestamp(time += 16);
        QCoreApplication::sendEvent(window, &e);
    };
    send(QEvent::MouseButtonPress, from, b);
    const int steps = std::max(12, int(QLineF(from, to).length() / 4));
    for (int i = 1; i <= steps; ++i) {
        send(QEvent::MouseMove, from + (to - from) * i / steps, b);
        QCoreApplication::processEvents();
    }
    send(QEvent::MouseButtonRelease, to, Qt::NoButton);
}

QString TestTools::configFile(const QString &name) const
{
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u'/' + name);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool TestTools::answerFileDialog(const QString &path)
{
    const auto widgets = QApplication::topLevelWidgets();
    for (QWidget *w : widgets) {
        if (auto *dialog = qobject_cast<QFileDialog *>(w); dialog && dialog->isVisible()) {
            dialog->selectFile(QDir::cleanPath(path));
            QMetaObject::invokeMethod(dialog, "accept");
            return true;
        }
    }
    return false;
}
#endif
