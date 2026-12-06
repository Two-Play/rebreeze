/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "files.h"

#include <KApplicationTrader>
#include <KFileUtils>
#include <KIO/ApplicationLauncherJob>
#include <KIO/CopyJob>
#include <KIO/DeleteOrTrashJob>
#include <KIO/FileUndoManager>
#include <KIO/Global>
#include <KIO/JobUiDelegateFactory>
#include <KIO/MkdirJob>
#include <KIO/OpenUrlJob>
#include <KIO/Paste>
#include <KIO/PasteJob>
#include <KIO/RestoreJob>
#include <KIO/StoredTransferJob>
#include <KLocalizedString>
#include <KPropertiesDialog>
#include <KService>
#include <KSharedConfig>
#include <KTerminalLauncherJob>
#include <KUrlMimeData>
#include <KWindowEffects>

#include <QPlatformSurfaceEvent>
#include <QPointer>
#include <QTimer>
#include <QClipboard>
#include <QCollator>
#include <QDir>
#include <QDrag>
#include <QGuiApplication>
#include <QIcon>
#include <QMimeData>
#include <QMimeDatabase>
#include <QProcess>
#include <QQuickItem>
#include <QQuickWindow>
#include <QStorageInfo>
#include <QUrlQuery>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
KJobUiDelegate *delegate()
{
    return KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr);
}
}

Files::Files(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-filesrc"_s)->group(u"General"_s))
    , m_kde(KSharedConfig::openConfig(u"kdeglobals"_s)->group(u"KDE"_s))
{
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &Files::clipboardChanged);
    auto *undo = KIO::FileUndoManager::self();
    connect(undo, &KIO::FileUndoManager::undoAvailable, this, &Files::undoChanged);
    connect(undo, &KIO::FileUndoManager::undoTextChanged, this, &Files::undoChanged);
}

// ---- settings ---------------------------------------------------------------

// a setting with a default, written at once
#define SETTING(type, getter, setter, key, def)                                                                                                                \
    type Files::getter() const                                                                                                                                 \
    {                                                                                                                                                          \
        return m_config.readEntry(key, def);                                                                                                                   \
    }                                                                                                                                                          \
    void Files::setter(type v)                                                                                                                                 \
    {                                                                                                                                                          \
        if (v == getter()) return;                                                                                                                             \
        m_config.writeEntry(key, v);                                                                                                                           \
        m_config.sync();                                                                                                                                       \
        Q_EMIT settingsChanged();                                                                                                                              \
    }

QString Files::viewMode() const
{
    return m_config.readEntry("ViewMode", u"details"_s);
}
void Files::setViewMode(const QString &m)
{
    if (m == viewMode()) return;
    m_config.writeEntry("ViewMode", m);
    m_config.sync();
    Q_EMIT settingsChanged();
}
QString Files::sortKey() const
{
    return m_config.readEntry("SortKey", u"name"_s);
}
void Files::setSortKey(const QString &k)
{
    if (k == sortKey()) return;
    m_config.writeEntry("SortKey", k);
    m_config.sync();
    Q_EMIT settingsChanged();
}
QString Files::groupKey() const
{
    return m_config.readEntry("GroupBy", QString());
}
void Files::setGroupKey(const QString &k)
{
    if (k == groupKey()) return;
    m_config.writeEntry("GroupBy", k);
    m_config.sync();
    Q_EMIT settingsChanged();
}
SETTING(int, iconSize, setIconSize, "IconSize", 96)
SETTING(bool, showHidden, setShowHidden, "ShowHidden", false)
SETTING(bool, showDetailsPane, setShowDetailsPane, "ShowDetailsPane", false)
SETTING(bool, transparency, setTransparency, "Transparency", true)
SETTING(bool, blur, setBlur, "Blur", true)
SETTING(bool, ownTitleBar, setOwnTitleBar, "OwnTitleBar", false)

bool Files::blurAvailable() const
{
    return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
}

void Files::blurBehind(QWindow *window, bool on)
{
    if (!window) return;
    // remembered on the window: when it gets a new surface (shown again,
    // other frame) the compositor has to be asked again
    window->setProperty("rebreezeBlur", on);
    if (!window->property("rebreezeBlurWatched").toBool()) {
        window->setProperty("rebreezeBlurWatched", true);
        window->installEventFilter(this);
    }
    KWindowEffects::enableBlurBehind(window, on);
}

bool Files::eventFilter(QObject *watched, QEvent *event)
{
    if (event->type() == QEvent::PlatformSurface || event->type() == QEvent::Show) {
        auto *window = qobject_cast<QWindow *>(watched);
        if (window && (event->type() != QEvent::PlatformSurface
                       || static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() == QPlatformSurfaceEvent::SurfaceCreated)) {
            QPointer<QWindow> w(window);
            QTimer::singleShot(0, this, [w] {
                if (w && w->isVisible()) KWindowEffects::enableBlurBehind(w, w->property("rebreezeBlur").toBool());
            });
        }
    }
    return QObject::eventFilter(watched, event);
}
SETTING(bool, showExtensions, setShowExtensions, "ShowExtensions", true)
SETTING(bool, checkboxes, setCheckboxes, "Checkboxes", false)
SETTING(bool, descending, setDescending, "Descending", false)
SETTING(int, sidebarWidth, setSidebarWidth, "SidebarWidth", 0)

bool Files::singleClick() const
{
    KSharedConfig::openConfig(u"kdeglobals"_s)->reparseConfiguration();
    return m_kde.readEntry("SingleClick", false);
}

QUrl Files::homeUrl() const
{
    return QUrl::fromLocalFile(QDir::homePath());
}

// ---- opening ----------------------------------------------------------------

void Files::open(const QList<QUrl> &urls)
{
    for (const QUrl &url : urls) {
        auto *job = new KIO::OpenUrlJob(url);
        job->setUiDelegate(delegate());
        job->setShowOpenOrExecuteDialog(true);
        job->start();
    }
}

void Files::openWith(const QList<QUrl> &urls, const QString &storageId)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service) return;
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->setUrls(urls);
    job->setUiDelegate(delegate());
    job->start();
}

void Files::openWithDialog(const QList<QUrl> &urls)
{
    // without a service the delegate asks which app to use
    auto *job = new KIO::ApplicationLauncherJob();
    job->setUrls(urls);
    job->setUiDelegate(delegate());
    job->start();
}

QVariantList Files::appsFor(const QStringList &mimeTypes) const
{
    QVariantList out;
    if (mimeTypes.isEmpty()) return out;
    const KService::List first = KApplicationTrader::queryByMimeType(mimeTypes.first());
    for (const KService::Ptr &s : first) {
        bool all = true;
        for (int i = 1; i < mimeTypes.size() && all; ++i) all = s->hasMimeType(mimeTypes.at(i));
        if (!all || s->noDisplay()) continue;
        out.append(QVariantMap{{u"id"_s, s->storageId()}, {u"name"_s, s->name()}, {u"iconName"_s, s->icon()}});
        if (out.size() >= 8) break;
    }
    return out;
}

void Files::openTerminal(const QUrl &folder)
{
    auto *job = new KTerminalLauncherJob(QString());
    job->setWorkingDirectory(folder.isLocalFile() ? folder.toLocalFile() : QDir::homePath());
    job->setUiDelegate(delegate());
    job->start();
}

void Files::properties(const QList<QUrl> &urls)
{
    if (!urls.isEmpty()) Q_EMIT propertiesRequested(urls);
}

void Files::classicProperties(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    KPropertiesDialog::showDialog(urls, nullptr, false);
}

void Files::newWindow(const QUrl &url)
{
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {url.toString()});
}

// ---- clipboard --------------------------------------------------------------

static QMimeData *mimeFor(const QList<QUrl> &urls, bool cut)
{
    auto *mime = new QMimeData;
    KUrlMimeData::setUrls(urls, urls, mime);
    KIO::setClipboardDataCut(mime, cut);
    QStringList text;
    for (const QUrl &u : urls) text.append(u.toDisplayString(QUrl::PreferLocalFile));
    mime->setText(text.join(u'\n'));
    return mime;
}

void Files::copy(const QList<QUrl> &urls)
{
    if (!urls.isEmpty()) QGuiApplication::clipboard()->setMimeData(mimeFor(urls, false));
}

void Files::cut(const QList<QUrl> &urls)
{
    if (!urls.isEmpty()) QGuiApplication::clipboard()->setMimeData(mimeFor(urls, true));
}

void Files::copyPath(const QList<QUrl> &urls)
{
    QStringList text;
    for (const QUrl &u : urls) text.append(u.toDisplayString(QUrl::PreferLocalFile));
    QGuiApplication::clipboard()->setText(text.join(u'\n'));
}

bool Files::canPaste() const
{
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    return mime && (mime->hasUrls() || mime->hasImage() || mime->hasText());
}

QStringList Files::cutUrls() const
{
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime || !KIO::isClipboardDataCut(mime)) return {};
    QStringList out;
    for (const QUrl &u : KUrlMimeData::urlsFromMimeData(mime)) out.append(u.toString());
    return out;
}

void Files::paste(const QUrl &folder)
{
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime) return;
    const bool wasCut = KIO::isClipboardDataCut(mime);
    KIO::Job *job = KIO::paste(mime, folder);
    if (!job) return;
    job->setUiDelegate(delegate());
    auto created = std::make_shared<QList<QUrl>>();
    if (auto *pj = qobject_cast<KIO::PasteJob *>(job)) {
        connect(pj, &KIO::PasteJob::itemCreated, this, [created](const QUrl &u) { created->append(u); });
    }
    connect(job, &KJob::result, this, [this, folder, created, wasCut](KJob *j) {
        // cut and pasted: the clipboard has nothing left to move
        if (!j->error() && wasCut) QGuiApplication::clipboard()->clear();
        if (!created->isEmpty()) Q_EMIT arrived(folder, *created);
    });
}

// ---- changes ----------------------------------------------------------------

void Files::trash(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    auto *job = new KIO::DeleteOrTrashJob(urls, KIO::AskUserActionInterface::Trash, KIO::AskUserActionInterface::DefaultConfirmation, this);
    job->start();
}

void Files::remove(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    auto *job = new KIO::DeleteOrTrashJob(urls, KIO::AskUserActionInterface::Delete, KIO::AskUserActionInterface::DefaultConfirmation, this);
    job->start();
}

void Files::emptyTrash()
{
    auto *job = new KIO::DeleteOrTrashJob({}, KIO::AskUserActionInterface::EmptyTrash, KIO::AskUserActionInterface::DefaultConfirmation, this);
    job->start();
}

void Files::restore(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    KIO::RestoreJob *job = KIO::restoreFromTrash(urls);
    job->setUiDelegate(delegate());
}

QString Files::rename(const QUrl &url, const QString &newName)
{
    const QString name = newName.trimmed();
    if (name.isEmpty()) return i18n("The name cannot be empty.");
    if (name.contains(u'/')) return i18n("The name cannot contain “/”.");
    if (name == u"."_s || name == u".."_s) return i18n("“%1” cannot be used as a name.", name);
    const QUrl dest = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    QUrl target = dest;
    target.setPath(dest.path() + u'/' + name);
    if (target == url) return {};
    if (url.isLocalFile() && QFileInfo::exists(target.toLocalFile()) && url.fileName().compare(name, Qt::CaseInsensitive) != 0) {
        return i18n("There is already an item called “%1” here.", name);
    }
    KIO::CopyJob *job = KIO::moveAs(url, target, KIO::HideProgressInfo);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {url}, target, job);
    return {};
}

// "New folder", or "New folder (1)" when that exists already
static QString freeName(const QUrl &folder, const QString &name)
{
    if (folder.isLocalFile() && !QFileInfo::exists(QDir(folder.toLocalFile()).filePath(name))) return name;
    return KFileUtils::suggestName(folder, name);
}

QUrl Files::newFolder(const QUrl &folder)
{
    QUrl url = folder.adjusted(QUrl::StripTrailingSlash);
    url.setPath(url.path() + u'/' + freeName(folder, i18n("New folder")));
    KIO::MkdirJob *job = KIO::mkdir(url);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, url, job);
    return url;
}

QUrl Files::newTextFile(const QUrl &folder)
{
    QUrl url = folder.adjusted(QUrl::StripTrailingSlash);
    url.setPath(url.path() + u'/' + freeName(folder, i18n("New text document.txt")));
    KIO::StoredTransferJob *job = KIO::storedPut(QByteArray(), url, -1, KIO::HideProgressInfo);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Put, {}, url, job);
    return url;
}

bool Files::canUndo() const
{
    return KIO::FileUndoManager::self()->isUndoAvailable();
}

QString Files::undoText() const
{
    // KIO already says "Undo: …", with an accelerator mark
    return KLocalizedString::removeAcceleratorMarker(KIO::FileUndoManager::self()->undoText());
}

void Files::undo()
{
    KIO::FileUndoManager::self()->undo();
}

// ---- drag and drop ----------------------------------------------------------

bool Files::sameDevice(const QList<QUrl> &urls, const QUrl &target) const
{
    if (!target.isLocalFile()) return false;
    const QString root = QStorageInfo(target.toLocalFile()).rootPath();
    for (const QUrl &u : urls) {
        if (!u.isLocalFile() || QStorageInfo(u.toLocalFile()).rootPath() != root) return false;
    }
    return true;
}

void Files::drop(const QList<QUrl> &urls, const QUrl &target, const QString &action)
{
    if (urls.isEmpty() || !target.isValid()) return;
    // nothing to do when dropped where it already is, or onto itself
    const QUrl t = target.adjusted(QUrl::StripTrailingSlash);
    QList<QUrl> list;
    for (const QUrl &u : urls) {
        if (u.adjusted(QUrl::StripTrailingSlash) == t) continue;
        if (u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == t && action != u"copy"_s) continue;
        list.append(u);
    }
    if (list.isEmpty()) return;
    if (target.scheme() == u"trash"_s) {
        trash(list);
        return;
    }
    bool move = action == u"move"_s;
    if (action.isEmpty()) {
        const Qt::KeyboardModifiers mods = QGuiApplication::queryKeyboardModifiers();
        move = mods & Qt::ControlModifier ? false : mods & Qt::ShiftModifier ? true : sameDevice(list, target);
    }
    KIO::CopyJob *job = move ? KIO::move(list, target) : KIO::copy(list, target);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordCopyJob(job);
    auto created = std::make_shared<QList<QUrl>>();
    connect(job, &KIO::CopyJob::copyingDone, this, [created, target](KIO::Job *, const QUrl &, const QUrl &to) {
        // only the items that land directly in the folder
        if (to.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == target.adjusted(QUrl::StripTrailingSlash)) created->append(to);
    });
    connect(job, &KJob::result, this, [this, target, created] {
        if (!created->isEmpty()) Q_EMIT arrived(target, *created);
    });
}

void Files::startDrag(QQuickItem *source, const QList<QUrl> &urls, const QString &iconName)
{
    if (urls.isEmpty()) return;
    auto *mime = new QMimeData;
    KUrlMimeData::setUrls(urls, urls, mime);
    // owned by this object: the item it started from may be gone after exec()
    auto *drag = new QDrag(this);
    drag->setMimeData(mime);
    const qreal dpr = source && source->window() ? source->window()->devicePixelRatio() : 1.0;
    QPixmap pix = QIcon::fromTheme(iconName, QIcon::fromTheme(u"unknown"_s)).pixmap(QSize(48, 48), dpr);
    drag->setPixmap(pix);
    drag->setHotSpot(QPoint(24, 24));
    drag->exec(Qt::CopyAction | Qt::MoveAction | Qt::LinkAction, Qt::MoveAction);
    drag->deleteLater();
}

// ---- navigation -------------------------------------------------------------

QVariantList Files::subfolders(const QUrl &url, bool hidden) const
{
    QVariantList out;
    if (!url.isLocalFile()) return out;
    QDir::Filters f = QDir::Dirs | QDir::NoDotAndDotDot;
    if (hidden) f |= QDir::Hidden;
    QFileInfoList list = QDir(url.toLocalFile()).entryInfoList(f);
    QCollator c;
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(list.begin(), list.end(), [&c](const QFileInfo &a, const QFileInfo &b) { return c.compare(a.fileName(), b.fileName()) < 0; });
    for (const QFileInfo &fi : std::as_const(list)) {
        out.append(QVariantMap{{u"name"_s, fi.fileName()}, {u"url"_s, QUrl::fromLocalFile(fi.absoluteFilePath())}});
        if (out.size() >= 200) break;
    }
    return out;
}

QUrl Files::urlFromText(const QString &input, const QUrl &base) const
{
    QString text = input.trimmed();
    if (text.isEmpty()) return {};
    if (text == u"~"_s || text.startsWith(u"~/"_s)) text.replace(0, 1, QDir::homePath());
    if (text.startsWith(u'/')) return QUrl::fromLocalFile(QDir::cleanPath(text));
    // shell:/-like names people know from the Explorer
    const QString lower = text.toLower();
    if (lower == u"trash"_s || lower == i18n("Trash").toLower()) return QUrl(u"trash:/"_s);
    const QUrl url(text);
    if (url.isValid() && !url.scheme().isEmpty() && url.scheme().size() > 1) return url;
    const QString dir = base.isLocalFile() ? base.toLocalFile() : QDir::homePath();
    return QUrl::fromLocalFile(QDir::cleanPath(QDir(dir).absoluteFilePath(text)));
}

QUrl Files::searchUrl(const QUrl &folder, const QString &text) const
{
    // the same URL Dolphin builds (kio-extras' filenamesearch worker)
    QUrl url(u"filenamesearch:/"_s);
    QUrlQuery q;
    q.addQueryItem(u"search"_s, text);
    q.addQueryItem(u"url"_s, folder.url());
    url.setQuery(q);
    return url;
}

QUrl Files::parentUrl(const QUrl &url) const
{
    if (url.scheme() == u"filenamesearch"_s) {
        return QUrl(QUrlQuery(url).queryItemValue(u"url"_s, QUrl::FullyDecoded));
    }
    const QUrl up = KIO::upUrl(url);
    return up.adjusted(QUrl::StripTrailingSlash) == url.adjusted(QUrl::StripTrailingSlash) ? QUrl() : up;
}

QString Files::displayPath(const QUrl &url) const
{
    if (url.isLocalFile()) return url.toLocalFile();
    return url.toDisplayString();
}

bool Files::isFolder(const QUrl &url) const
{
    return !url.isLocalFile() || QFileInfo(url.toLocalFile()).isDir();
}

QString Files::iconForUrl(const QUrl &url) const
{
    if (url.isLocalFile() && QDir(url.toLocalFile()) == QDir::home()) return u"user-home"_s;
    return KIO::iconNameForUrl(url);
}

int Files::baseNameLength(const QString &name, bool isDir) const
{
    if (isDir) return name.size();
    const QString suffix = QMimeDatabase().suffixForFileName(name);
    if (!suffix.isEmpty()) return name.size() - suffix.size() - 1;
    const int dot = name.lastIndexOf(u'.');
    return dot > 0 ? dot : name.size();
}
