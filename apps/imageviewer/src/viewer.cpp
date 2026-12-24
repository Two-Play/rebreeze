/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "viewer.h"

#include <KApplicationTrader>
#include <KFormat>
#include <KIO/ApplicationLauncherJob>
#include <KIO/CopyJob>
#include <KIO/JobUiDelegateFactory>
#include <KIO/OpenFileManagerWindowJob>
#include <KIO/RestoreJob>
#include <KLocalizedString>
#include <KService>
#include <KSharedConfig>

#if HAVE_FILEMETADATA
#include <KFileMetaData/ExtractorCollection>
#include <KFileMetaData/Properties>
#include <KFileMetaData/PropertyInfo>
#include <KFileMetaData/SimpleExtractionResult>
#endif

#include <QBuffer>
#include <QClipboard>
#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QFileDialog>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QImageReader>
#include <QImageWriter>
#include <QLinearGradient>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QRadialGradient>
#include <QStandardPaths>
#include <QTest>
#include <QWheelEvent>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
const QString kOwnService = u"org.kde.rebreeze.imageviewer.desktop"_s;

KJobUiDelegate *delegate()
{
    return KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr);
}

QVariantMap fact(const QString &group, const QString &label, const QString &value)
{
    return {{u"group"_s, group}, {u"label"_s, label}, {u"value"_s, value}};
}

// the formats Qt can read here, as file name endings
QStringList readableSuffixes()
{
    QStringList out;
    QMimeDatabase db;
    const auto mimes = QImageReader::supportedMimeTypes();
    for (const QByteArray &m : mimes) {
        const QMimeType type = db.mimeTypeForName(QString::fromLatin1(m));
        if (type.isValid()) out << type.suffixes();
    }
    const auto formats = QImageReader::supportedImageFormats();
    for (const QByteArray &f : formats) out << QString::fromLatin1(f).toLower();
    for (QString &s : out) s = s.toLower();
    out.removeDuplicates();
    // not pictures one wants to go through (cursor themes, …)
    out.removeAll(u"cur"_s);
    out.removeAll(u"ani"_s);
    return out;
}
}

Viewer::Viewer(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-imageviewerrc"_s)->group(u"General"_s))
    , m_watcher(new QFileSystemWatcher(this))
    , m_suffixes(readableSuffixes())
{
    m_rescan.setSingleShot(true);
    m_rescan.setInterval(250);
    connect(&m_rescan, &QTimer::timeout, this, &Viewer::rescan);
    connect(m_watcher, &QFileSystemWatcher::directoryChanged, this, &Viewer::scheduleRescan);
}

// ---- settings ----------------------------------------------------------------

void Viewer::writeSetting(const char *key, const QVariant &value)
{
    m_config.writeEntry(key, value);
    m_config.sync();
    Q_EMIT settingsChanged();
}

bool Viewer::wheelZooms() const { return m_config.readEntry("WheelZooms", true); }
void Viewer::setWheelZooms(bool on) { if (on != wheelZooms()) writeSetting("WheelZooms", on); }
int Viewer::slideshowInterval() const { return std::clamp(m_config.readEntry("SlideshowInterval", 4), 1, 60); }
void Viewer::setSlideshowInterval(int seconds) { if (seconds != slideshowInterval()) writeSetting("SlideshowInterval", std::clamp(seconds, 1, 60)); }
bool Viewer::wrapAround() const { return m_config.readEntry("WrapAround", true); }
void Viewer::setWrapAround(bool on) { if (on != wrapAround()) writeSetting("WrapAround", on); }
bool Viewer::showFilmstrip() const { return m_config.readEntry("ShowFilmstrip", true); }
void Viewer::setShowFilmstrip(bool on) { if (on != showFilmstrip()) writeSetting("ShowFilmstrip", on); }
bool Viewer::showInfo() const { return m_config.readEntry("ShowInfo", false); }
void Viewer::setShowInfo(bool on) { if (on != showInfo()) writeSetting("ShowInfo", on); }
bool Viewer::confirmDelete() const { return m_config.readEntry("ConfirmDelete", true); }
void Viewer::setConfirmDelete(bool on) { if (on != confirmDelete()) writeSetting("ConfirmDelete", on); }
bool Viewer::enlargeSmall() const { return m_config.readEntry("EnlargeSmall", false); }
void Viewer::setEnlargeSmall(bool on) { if (on != enlargeSmall()) writeSetting("EnlargeSmall", on); }

QString Viewer::sortOrder() const
{
    const QString o = m_config.readEntry("SortOrder", u"name"_s);
    return o == u"date"_s ? o : u"name"_s;
}

void Viewer::setSortOrder(const QString &order)
{
    if (order == sortOrder()) return;
    writeSetting("SortOrder", order == u"date"_s ? order : u"name"_s);
    rescan();
}

QString Viewer::background() const
{
    const QString b = m_config.readEntry("Background", u"window"_s);
    return b == u"black"_s ? b : u"window"_s;
}

void Viewer::setBackground(const QString &background)
{
    if (background != this->background()) writeSetting("Background", background == u"black"_s ? background : u"window"_s);
}

void Viewer::resetSettings()
{
    const QString order = sortOrder();
    m_config.deleteGroup();
    m_config.sync();
    Q_EMIT settingsChanged();
    if (order != sortOrder()) rescan();
}

// ---- the folder ----------------------------------------------------------------

QStringList Viewer::nameFilters() const
{
    QStringList out;
    for (const QString &s : m_suffixes) out << u"*."_s + s;
    return out;
}

bool Viewer::isImage(const QUrl &url) const
{
    if (!url.isLocalFile()) return false;
    const QFileInfo fi(url.toLocalFile());
    if (!fi.isFile()) return false;
    if (m_suffixes.contains(fi.suffix().toLower())) return true;
    // no or an unknown ending: by its content
    const QString mime = QMimeDatabase().mimeTypeForFile(fi).name();
    return QImageReader::supportedMimeTypes().contains(mime.toLatin1());
}

QStringList Viewer::listFolder(const QString &folder) const
{
    QDir dir(folder);
    QFileInfoList entries = dir.entryInfoList(QDir::Files | QDir::NoDotAndDotDot);
    entries.erase(std::remove_if(entries.begin(), entries.end(),
                                 [this](const QFileInfo &fi) { return !m_suffixes.contains(fi.suffix().toLower()); }),
                  entries.end());
    QCollator collator;
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    if (sortOrder() == u"date"_s) {
        std::stable_sort(entries.begin(), entries.end(), [&](const QFileInfo &a, const QFileInfo &b) {
            const QDateTime ta = a.lastModified(), tb = b.lastModified();
            return ta == tb ? collator.compare(a.fileName(), b.fileName()) < 0 : ta < tb;
        });
    } else {
        std::stable_sort(entries.begin(), entries.end(),
                         [&](const QFileInfo &a, const QFileInfo &b) { return collator.compare(a.fileName(), b.fileName()) < 0; });
    }
    QStringList out;
    out.reserve(entries.size());
    for (const QFileInfo &fi : std::as_const(entries)) out << fi.absoluteFilePath();
    return out;
}

bool Viewer::open(const QUrl &url)
{
    const QUrl u = url.isRelative() && !url.path().isEmpty() ? QUrl::fromLocalFile(QFileInfo(url.path()).absoluteFilePath()) : url;
    if (!u.isLocalFile()) {
        Q_EMIT failed(i18n("Only pictures on this computer can be shown: %1", u.toDisplayString()));
        return false;
    }
    const QFileInfo fi(u.toLocalFile());
    QString folder, file;
    if (fi.isDir()) {
        folder = fi.absoluteFilePath();
    } else if (fi.exists()) {
        folder = fi.absolutePath();
        file = fi.absoluteFilePath();
    } else {
        Q_EMIT failed(i18n("“%1” does not exist.", fi.absoluteFilePath()));
        return false;
    }

    if (!m_folder.isEmpty()) m_watcher->removePath(m_folder);
    m_folder = folder;
    m_watcher->addPath(m_folder);
    m_files = listFolder(folder);
    // opened by hand although its name does not say picture
    if (!file.isEmpty() && !m_files.contains(file)) m_files.prepend(file);
    Q_EMIT imagesChanged();
    m_index = -1;
    setCurrentFile(file.isEmpty() ? m_files.value(0) : file);
    if (fi.isDir() && m_files.isEmpty()) Q_EMIT failed(i18n("There are no pictures in “%1”.", fi.fileName()));
    return m_index >= 0;
}

bool Viewer::openFirst(const QList<QUrl> &urls)
{
    // several pictures given: just these, in this order (B-05)
    QStringList given;
    for (const QUrl &u : urls) {
        if (isImage(u) && !given.contains(QFileInfo(u.toLocalFile()).absoluteFilePath())) given << QFileInfo(u.toLocalFile()).absoluteFilePath();
    }
    if (given.size() > 1) {
        if (!m_folder.isEmpty()) m_watcher->removePath(m_folder);
        // no folder: nothing is rescanned, the list stays as given
        m_folder.clear();
        m_files = given;
        Q_EMIT imagesChanged();
        m_index = -1;
        setCurrentFile(given.first());
        return m_index >= 0;
    }
    for (const QUrl &u : urls) {
        if (isImage(u) || (u.isLocalFile() && QFileInfo(u.toLocalFile()).isDir())) return open(u);
    }
    if (!urls.isEmpty()) Q_EMIT failed(i18n("This is not a picture the viewer can show."));
    return false;
}

void Viewer::openDialog(QWindow *parent)
{
    const QString start = m_folder.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) : m_folder;
    auto *dialog = new QFileDialog(nullptr, i18n("Open a picture"), start,
                                   i18n("Pictures (%1)", nameFilters().join(u' ')) + u";;"_s + i18n("All files (*)"));
    dialog->setFileMode(QFileDialog::ExistingFile);
    dialog->setAcceptMode(QFileDialog::AcceptOpen);
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->winId();
    if (parent && dialog->windowHandle()) dialog->windowHandle()->setTransientParent(parent);
    connect(dialog, &QFileDialog::urlSelected, this, [this](const QUrl &url) { open(url); });
    dialog->open();
}

void Viewer::scheduleRescan()
{
    m_rescan.start();
}

void Viewer::rescan()
{
    if (m_folder.isEmpty()) return;
    const QString current = m_files.value(m_index);
    QStringList files = listFolder(m_folder);
    // a file opened by hand stays while it exists
    if (!current.isEmpty() && !files.contains(current) && QFileInfo::exists(current)) files.prepend(current);
    if (files != m_files) {
        m_files = files;
        Q_EMIT imagesChanged();
    }
    const qsizetype at = m_files.indexOf(current);
    if (at >= 0) {
        if (at != m_index) {
            m_index = int(at);
            Q_EMIT currentChanged();
        }
    } else {
        // gone: the one that came after it
        const int old = m_index;
        m_index = -1;
        setCurrentFile(m_files.value(std::clamp(old, 0, int(m_files.size()) - 1)));
    }
}

QList<QUrl> Viewer::images() const
{
    QList<QUrl> out;
    out.reserve(m_files.size());
    for (const QString &f : m_files) out << QUrl::fromLocalFile(f);
    return out;
}

void Viewer::setCurrentIndex(int index)
{
    if (index < 0 || index >= m_files.size() || index == m_index) return;
    setCurrentFile(m_files.at(index));
}

void Viewer::setCurrentFile(const QString &path)
{
    m_index = path.isEmpty() ? -1 : int(m_files.indexOf(path));
    readCurrent();
    Q_EMIT currentChanged();
}

bool Viewer::next()
{
    if (m_files.isEmpty()) return false;
    if (m_index + 1 < m_files.size()) setCurrentIndex(m_index + 1);
    else if (wrapAround() && m_files.size() > 1) setCurrentIndex(0);
    else return false;
    return true;
}

bool Viewer::previous()
{
    if (m_files.isEmpty()) return false;
    if (m_index > 0) setCurrentIndex(m_index - 1);
    else if (wrapAround() && m_files.size() > 1) setCurrentIndex(int(m_files.size()) - 1);
    else return false;
    return true;
}

void Viewer::first() { setCurrentIndex(0); }
void Viewer::last() { setCurrentIndex(int(m_files.size()) - 1); }

QUrl Viewer::currentUrl() const
{
    return m_index >= 0 ? QUrl::fromLocalFile(m_files.at(m_index)) : QUrl();
}

QString Viewer::fileName() const
{
    return m_index >= 0 ? QFileInfo(m_files.at(m_index)).fileName() : QString();
}

QString Viewer::folderName() const
{
    return QFileInfo(m_folder).fileName();
}

// ---- the picture's facts ---------------------------------------------------------

void Viewer::readCurrent()
{
    m_size = QSize();
    m_animated = false;
    m_details.clear();
    m_error.clear();
    if (m_index < 0) return;

    const QString path = m_files.at(m_index);
    const QFileInfo fi(path);
    QImageReader reader(path);
    reader.setAutoTransform(true);
    m_size = reader.size();
    if (m_size.isValid() && (reader.transformation() & QImageIOHandler::TransformationRotate90)) m_size.transpose();
    if (!reader.canRead()) m_error = reader.errorString();
    m_animated = reader.supportsAnimation() && reader.imageCount() > 1;

    const QString file = i18nc("info group", "File");
    const QString picture = i18nc("info group", "Picture");
    const QString camera = i18nc("info group", "Camera");
    const QLocale locale;
    const QMimeType mime = QMimeDatabase().mimeTypeForFile(fi);

    m_details << fact(file, i18n("Name"), fi.fileName());
    m_details << fact(file, i18n("Folder"), QDir::toNativeSeparators(fi.absolutePath()));
    m_details << fact(file, i18n("Size"), KFormat().formatByteSize(double(fi.size())));
    m_details << fact(file, i18n("Type"), mime.comment());
    m_details << fact(file, i18n("Modified"), locale.toString(fi.lastModified(), QLocale::ShortFormat));

    if (m_size.isValid()) {
        m_details << fact(picture, i18n("Resolution"), i18nc("width × height pixels", "%1 × %2 pixels", QString::number(m_size.width()), QString::number(m_size.height())));
        const double mp = double(m_size.width()) * m_size.height() / 1e6;
        if (mp >= 0.1) m_details << fact(picture, i18n("Megapixels"), i18nc("megapixels", "%1 MP", locale.toString(mp, 'f', 1)));
    }
    if (m_animated) m_details << fact(picture, i18n("Frames"), QString::number(reader.imageCount()));
    // what the file says about itself (PNG text)
    for (const QString &key : {u"Title"_s, u"Description"_s, u"Author"_s, u"Comment"_s}) {
        const QString text = reader.text(key).trimmed();
        if (!text.isEmpty() && text.size() < 300) m_details << fact(picture, key == u"Author"_s ? i18n("Author") : key == u"Title"_s ? i18n("Title")
                                                                     : key == u"Comment"_s ? i18n("Comment") : i18n("Description"), text);
    }

#if HAVE_FILEMETADATA
    KFileMetaData::ExtractorCollection collection;
    KFileMetaData::SimpleExtractionResult result(path, mime.name(), KFileMetaData::ExtractionResult::ExtractMetaData);
    const auto extractors = collection.fetchExtractors(mime.name());
    for (KFileMetaData::Extractor *ex : extractors) ex->extract(&result);
    const auto props = result.properties();
    auto text = [&](KFileMetaData::Property::Property p) {
        const QVariant v = props.value(p);
        return v.isValid() ? KFileMetaData::PropertyInfo(p).formatAsDisplayString(v) : QString();
    };
    namespace P = KFileMetaData::Property;
    const QString make = text(P::Manufacturer), model = text(P::Model);
    QString device = model.startsWith(make, Qt::CaseInsensitive) ? model : (make + u' ' + model).trimmed();
    if (!device.isEmpty()) m_details << fact(camera, i18n("Camera"), device);
    QVariant taken = props.value(P::PhotoDateTimeOriginal);
    if (!taken.isValid()) taken = props.value(P::ImageDateTime);
    if (taken.toDateTime().isValid()) m_details << fact(camera, i18n("Taken"), locale.toString(taken.toDateTime(), QLocale::ShortFormat));
    const QList<std::pair<P::Property, QString>> photo = {
        {P::PhotoExposureTime, i18n("Exposure time")},
        {P::PhotoFNumber, i18n("Aperture")},
        {P::PhotoISOSpeedRatings, i18n("ISO")},
        {P::PhotoFocalLength, i18n("Focal length")},
        {P::PhotoFocalLengthIn35mmFilm, i18n("Focal length (35 mm)")},
        {P::PhotoExposureBiasValue, i18n("Exposure bias")},
        {P::PhotoFlash, i18n("Flash")},
        {P::PhotoWhiteBalance, i18n("White balance")},
    };
    for (const auto &[p, label] : photo) {
        const QString v = text(p);
        if (!v.isEmpty()) m_details << fact(camera, label, v);
    }
    const QVariant lat = props.value(P::PhotoGpsLatitude), lon = props.value(P::PhotoGpsLongitude);
    if (lat.isValid() && lon.isValid())
        m_details << fact(camera, i18n("Location"), u"%1, %2"_s.arg(locale.toString(lat.toDouble(), 'f', 5), locale.toString(lon.toDouble(), 'f', 5)));
    for (const auto &[p, label] : QList<std::pair<P::Property, QString>>{{P::Artist, i18n("Artist")}, {P::Copyright, i18n("Copyright")}}) {
        const QString v = text(p);
        if (!v.isEmpty()) m_details << fact(camera, label, v);
    }
#endif
}

// ---- what can be done with it -------------------------------------------------------

void Viewer::trashCurrent()
{
    if (m_index < 0) return;
    trashFile(QUrl::fromLocalFile(m_files.at(m_index)));
}

void Viewer::trashFile(const QUrl &url)
{
    const QString path = url.toLocalFile();
    const int at = int(m_files.indexOf(path));
    if (at < 0) return;
    const QString name = QFileInfo(path).fileName();
    // gone from the list at once; if it was the shown one, the next picture in its place
    const bool shown = at == m_index;
    m_files.removeAt(at);
    Q_EMIT imagesChanged();
    if (shown) {
        m_index = -1;
        setCurrentFile(m_files.value(std::min(at, int(m_files.size()) - 1)));
    } else if (at < m_index) {
        --m_index;
    }

    auto *job = KIO::trash(QUrl::fromLocalFile(path));
    // where it went in the trash, to bring it back
    auto *where = new QUrl;
    connect(job, &KIO::CopyJob::copyingDone, this, [where](KIO::Job *, const QUrl &, const QUrl &to) { *where = to; });
    connect(job, &KJob::result, this, [this, job, name, path, where] {
        if (job->error()) {
            Q_EMIT failed(job->errorString());
            rescan();
        } else {
            m_trashedPath = path;
            m_trashedUrl = *where;
            Q_EMIT trashed(name);
        }
        delete where;
    });
}

bool Viewer::undoTrash()
{
    if (m_trashedPath.isEmpty() || !m_trashedUrl.isValid()) return false;
    const QString path = m_trashedPath;
    auto *job = KIO::restoreFromTrash({m_trashedUrl});
    m_trashedPath.clear();
    m_trashedUrl.clear();
    connect(job, &KJob::result, this, [this, job, path] {
        if (job->error()) {
            Q_EMIT failed(job->errorString());
            return;
        }
        // back in its folder: in the list again (a list of single files gets it at the end)
        if (!m_files.contains(path)) {
            if (!m_folder.isEmpty()) {
                rescan();
            } else {
                m_files << path;
                Q_EMIT imagesChanged();
            }
        }
        Q_EMIT restored(QFileInfo(path).fileName());
    });
    return true;
}

QVariantList Viewer::apps() const
{
    QVariantList out;
    if (m_index < 0) return out;
    const QString mime = QMimeDatabase().mimeTypeForFile(m_files.at(m_index)).name();
    const KService::List services = KApplicationTrader::queryByMimeType(mime);
    for (const KService::Ptr &s : services) {
        if (s->noDisplay() || s->storageId() == kOwnService) continue;
        out.append(QVariantMap{{u"id"_s, s->storageId()}, {u"name"_s, s->name()}, {u"iconName"_s, s->icon()}});
        if (out.size() >= 8) break;
    }
    return out;
}

void Viewer::openWith(const QString &storageId)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service || m_index < 0) return;
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->setUrls({currentUrl()});
    job->setUiDelegate(delegate());
    job->start();
}

void Viewer::openWithDialog()
{
    if (m_index < 0) return;
    // without a service the delegate asks which app to use
    auto *job = new KIO::ApplicationLauncherJob();
    job->setUrls({currentUrl()});
    job->setUiDelegate(delegate());
    job->start();
}

void Viewer::showInFolder()
{
    if (m_index >= 0) KIO::highlightInFileManager({currentUrl()});
}

void Viewer::copyImage()
{
    if (m_index < 0) return;
    QImageReader reader(m_files.at(m_index));
    reader.setAutoTransform(true);
    auto *data = new QMimeData;
    const QImage image = reader.read();
    if (!image.isNull()) data->setImageData(image);
    data->setUrls({currentUrl()});
    QGuiApplication::clipboard()->setMimeData(data);
}

// ---- tests ------------------------------------------------------------------------

namespace
{
// a small EXIF block (little-endian TIFF) as a camera writes it
struct Tag {
    quint16 tag;
    quint16 type; // 2 ASCII, 3 SHORT, 4 LONG, 5 RATIONAL
    quint32 count;
    QByteArray value;
};

QByteArray le16(quint16 v)
{
    QByteArray b;
    b.append(char(v & 0xff));
    b.append(char(v >> 8));
    return b;
}
QByteArray le32(quint32 v) { return le16(v & 0xffff) + le16(v >> 16); }
Tag ascii(quint16 tag, const char *text) { QByteArray v(text); v.append('\0'); return {tag, 2, quint32(v.size()), v}; }
Tag shortTag(quint16 tag, quint16 v) { return {tag, 3, 1, le16(v) + le16(0)}; }
Tag longTag(quint16 tag, quint32 v) { return {tag, 4, 1, le32(v)}; }
Tag rational(quint16 tag, quint32 n, quint32 d) { return {tag, 5, 1, le32(n) + le32(d)}; }

// one directory at offset start (from the TIFF header), its long values after it
QByteArray ifd(const QList<Tag> &tags, quint32 start)
{
    QByteArray head = le16(quint16(tags.size())), data;
    const quint32 dataStart = start + 2 + 12 * tags.size() + 4;
    for (const Tag &t : tags) {
        head += le16(t.tag) + le16(t.type) + le32(t.count);
        if (t.value.size() <= 4) {
            head += t.value.leftJustified(4, '\0');
        } else {
            head += le32(dataStart + data.size());
            data += t.value;
            if (data.size() % 2) data += '\0';
        }
    }
    return head + le32(0) + data;
}

QByteArray exif(quint16 orientation, bool camera)
{
    QList<Tag> main = {shortTag(0x0112, orientation)};
    QList<Tag> photo;
    if (camera) {
        main = {ascii(0x010F, "Testcam"), ascii(0x0110, "Testcam X100"), shortTag(0x0112, orientation), ascii(0x0132, "2024:05:17 19:42:10")};
        photo = {rational(0x829A, 1, 250), rational(0x829D, 28, 10), shortTag(0x8827, 200), ascii(0x9003, "2024:05:17 19:42:10"),
                 rational(0x920A, 35, 1)};
        main << longTag(0x8769, 0);
    }
    QByteArray first = ifd(main, 8);
    if (camera) {
        // the place of the photo directory: right after the first one
        main.last() = longTag(0x8769, 8 + first.size());
        first = ifd(main, 8);
        first += ifd(photo, 8 + first.size());
    }
    const QByteArray tiff = QByteArray("II*\0", 4) + le32(8) + first;
    const QByteArray payload = QByteArray("Exif\0\0", 6) + tiff;
    QByteArray marker("\xff\xe1", 2);
    marker.append(char((payload.size() + 2) >> 8));
    marker.append(char((payload.size() + 2) & 0xff));
    return marker + payload;
}

QImage scene(QSize size, QColor top, QColor bottom, QColor sun, QColor hills, int seed)
{
    QImage img(size, QImage::Format_RGB32);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing);
    QLinearGradient sky(0, 0, 0, size.height());
    sky.setColorAt(0, top);
    sky.setColorAt(1, bottom);
    p.fillRect(img.rect(), sky);
    const qreal r = size.height() * 0.13;
    QRadialGradient glow(size.width() * (0.3 + 0.1 * seed), size.height() * 0.42, r * 2.5);
    glow.setColorAt(0, sun);
    glow.setColorAt(1, Qt::transparent);
    p.fillRect(img.rect(), glow);
    p.setPen(Qt::NoPen);
    p.setBrush(sun);
    p.drawEllipse(QPointF(size.width() * (0.3 + 0.1 * seed), size.height() * 0.42), r, r);
    for (int layer = 0; layer < 3; ++layer) {
        QPainterPath path;
        const qreal base = size.height() * (0.62 + 0.1 * layer);
        path.moveTo(0, size.height());
        path.lineTo(0, base);
        for (int i = 0; i <= 8; ++i) {
            const qreal x = size.width() * i / 8.0;
            const qreal y = base - size.height() * 0.08 * (((i * (seed + 3) + layer * 5) % 7) / 6.0);
            path.lineTo(x, y);
        }
        path.lineTo(size.width(), size.height());
        p.setBrush(hills.darker(100 + 35 * layer));
        p.drawPath(path);
    }
    return img;
}

bool saveJpeg(const QImage &img, const QString &path, const QByteArray &exifBlock)
{
    QByteArray bytes;
    QBuffer buf(&bytes);
    buf.open(QIODevice::WriteOnly);
    if (!img.save(&buf, "JPEG", 90)) return false;
    // after the start marker: the EXIF block
    bytes.insert(2, exifBlock);
    QFile f(path);
    return f.open(QIODevice::WriteOnly) && f.write(bytes) == bytes.size();
}
}

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

QStringList TestTools::makeImages(const QString &folder)
{
    QDir().mkpath(folder);
    // a folder without pictures
    QDir().mkpath(folder + u"/empty"_s);
    QStringList out;
    auto add = [&](const QString &name, bool ok) { if (ok) out << name; };
    add(u"1 sunset.jpg"_s, saveJpeg(scene({1600, 1000}, QColor(0x3b, 0x2a, 0x6b), QColor(0xf2, 0x8c, 0x4b), QColor(0xff, 0xe0, 0x8a),
                                          QColor(0x5a, 0x3a, 0x5c), 1), folder + u"/1 sunset.jpg"_s, exif(1, true)));
    add(u"2 forest.png"_s, scene({800, 1200}, QColor(0x9c, 0xd3, 0xe8), QColor(0xe8, 0xf4, 0xd8), QColor(0xff, 0xff, 0xf0),
                                 QColor(0x3e, 0x7a, 0x4a), 2).save(folder + u"/2 forest.png"_s));
    // stored lying on its side: the camera's orientation turns it upright (480 × 640)
    add(u"3 sea.jpg"_s, saveJpeg(scene({640, 480}, QColor(0x1d, 0x5b, 0x9a), QColor(0x9a, 0xd0, 0xf0), QColor(0xff, 0xff, 0xff),
                                       QColor(0x14, 0x4a, 0x7a), 3).transformed(QTransform().rotate(-90)), folder + u"/3 sea.jpg"_s, exif(6, false)));
    add(u"10 small.png"_s, scene({96, 64}, QColor(0x40, 0x40, 0x48), QColor(0xc0, 0x80, 0x90), QColor(0xff, 0xd0, 0xd0),
                                 QColor(0x30, 0x30, 0x38), 0).save(folder + u"/10 small.png"_s));
    QFile notes(folder + u"/notes.txt"_s);
    if (notes.open(QIODevice::WriteOnly)) notes.write("not a picture\n");
    return out;
}

QString TestTools::makeLargeImage(const QString &folder, int width, int height)
{
    QDir().mkpath(folder);
    QImage image(width, height, QImage::Format_Grayscale8);
    for (int y = 0; y < height; ++y) {
        uchar *line = image.scanLine(y);
        for (int x = 0; x < width; ++x) line[x] = uchar((x * 255 / width + y * 255 / height) / 2);
    }
    const QString path = folder + u"/big.png"_s;
    return image.save(path) ? path : QString();
}

bool TestTools::exists(const QString &path) const
{
    return QFileInfo::exists(path);
}

QStringList TestTools::trash() const
{
    return QDir(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/Trash/files"_s).entryList(QDir::Files);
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

void TestTools::drag(QWindow *window, const QPointF &from, const QPointF &to)
{
    if (!window) return;
    static quint64 time = 1000;
    auto send = [window](QEvent::Type type, const QPointF &at, Qt::MouseButtons buttons) {
        const Qt::MouseButton button = type == QEvent::MouseMove ? Qt::NoButton : Qt::LeftButton;
        QMouseEvent e(type, at, window->mapToGlobal(at), button, buttons, Qt::NoModifier);
        // a real time step: handlers ignore moves without one
        e.setTimestamp(time += 16);
        QCoreApplication::sendEvent(window, &e);
    };
    send(QEvent::MouseButtonPress, from, Qt::LeftButton);
    const int steps = std::max(12, int(QLineF(from, to).length() / 4));
    for (int i = 1; i <= steps; ++i) {
        send(QEvent::MouseMove, from + (to - from) * i / steps, Qt::LeftButton);
        QCoreApplication::processEvents();
    }
    send(QEvent::MouseButtonRelease, to, Qt::NoButton);
}

QString TestTools::configFile(const QString &name) const
{
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u'/' + name);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
#endif
