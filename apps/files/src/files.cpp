/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "files.h"
#include "archives.h"

#include <KApplicationTrader>
#include <KJob>
#include <KFileUtils>
#include <KIO/ApplicationLauncherJob>
#include <KIO/BatchRenameJob>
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
#include <QJsonDocument>
#include <QJsonObject>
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
    // first, so the cached list is stale before anyone is told
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, [this] { m_cutValid = false; });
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
SETTING(bool, ownTitleBar, setOwnTitleBar, "OwnTitleBar", false)
SETTING(bool, restoreTabs, setRestoreTabs, "RestoreTabs", true)

QVariantMap Files::session() const
{
    return QJsonDocument::fromJson(m_config.readEntry("Session", QByteArray())).object().toVariantMap();
}

void Files::saveSession(const QVariantMap &session)
{
    m_config.writeEntry("Session", QJsonDocument(QJsonObject::fromVariantMap(session)).toJson(QJsonDocument::Compact));
    m_config.sync();
}

SETTING(bool, showExtensions, setShowExtensions, "ShowExtensions", true)
SETTING(bool, checkboxes, setCheckboxes, "Checkboxes", false)
SETTING(bool, descending, setDescending, "Descending", false)
SETTING(int, sidebarWidth, setSidebarWidth, "SidebarWidth", 0)
// the widths of the detail columns (date, type, size, folder), in grid units: "9.0,9.0,5.5,12.0"
SETTING(QString, columnWidths, setColumnWidths, "ColumnWidths", QString())

bool Files::singleClick() const
{
    // every row asks: read the file again only now and then (the setting is
    // changed in System Settings, a second late is fine)
    if (!m_singleClickAge.isValid() || m_singleClickAge.elapsed() > 2000) {
        KSharedConfig::openConfig(u"kdeglobals"_s)->reparseConfiguration();
        m_singleClick = m_kde.readEntry("SingleClick", false);
        m_singleClickAge.start();
    }
    return m_singleClick;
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
    // every row asks: the clipboard is read once per change
    if (m_cutValid) return m_cutUrls;
    m_cutValid = true;
    m_cutUrls.clear();
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime || !KIO::isClipboardDataCut(mime)) return m_cutUrls;
    for (const QUrl &u : KUrlMimeData::urlsFromMimeData(mime)) m_cutUrls.append(u.toString());
    return m_cutUrls;
}

// the folder's name as people know it
static QString placeName(const QUrl &url)
{
    if (url.isLocalFile() && QDir(url.toLocalFile()) == QDir::home()) return i18nc("the user's home folder", "Home");
    const QString name = url.adjusted(QUrl::StripTrailingSlash).fileName();
    return name.isEmpty() ? url.toDisplayString(QUrl::PreferLocalFile) : name;
}

void Files::setOperation(int id, const QVariantMap &values)
{
    for (QVariant &v : m_operations) {
        QVariantMap m = v.toMap();
        if (m.value(u"id"_s).toInt() != id) continue;
        m.insert(values);
        v = m;
        Q_EMIT operationsChanged();
        return;
    }
}

void Files::track(KJob *job, const QString &title, const QList<QUrl> &sources, bool keepsSources)
{
    const int id = ++m_nextOperation;
    m_operations.prepend(QVariantMap{{u"id"_s, id}, {u"title"_s, title}, {u"state"_s, u"running"_s},
                                     {u"time"_s, QLocale().toString(QTime::currentTime(), QLocale::ShortFormat)}});
    while (m_operations.size() > 30) m_operations.removeLast();
    Q_EMIT operationsChanged();
    ++s_running;

    // what arrived where (copy jobs say so file by file)
    auto from = std::make_shared<QList<QUrl>>();
    auto to = std::make_shared<QStringList>();
    if (auto *copy = qobject_cast<KIO::CopyJob *>(job)) {
        connect(copy, &KIO::CopyJob::copyingDone, this, [from, to](KIO::Job *, const QUrl &f, const QUrl &t) {
            from->append(f);
            to->append(t.toDisplayString(QUrl::PreferLocalFile));
        });
        connect(copy, &KIO::CopyJob::copyingLinkDone, this, [from, to](KIO::Job *, const QUrl &f, const QString &, const QUrl &t) {
            from->append(f);
            to->append(t.toDisplayString(QUrl::PreferLocalFile));
        });
    }
    connect(job, &KJob::finished, this, [this, id, title, sources, keepsSources, from, to](KJob *j) {
        --s_running;
        const int error = j->error();
        const bool cancelled = error == KJob::KilledJobError || error == KIO::ERR_USER_CANCELED;
        QStringList done = *to, open;
        for (const QUrl &source : sources) {
            const bool touched = std::any_of(from->cbegin(), from->cend(), [&source](const QUrl &f) { return f == source || source.isParentOf(f); });
            const QString path = source.toDisplayString(QUrl::PreferLocalFile);
            if (!keepsSources) {
                // moved, trashed or deleted: gone means done
                const bool still = source.isLocalFile() ? QFileInfo::exists(source.toLocalFile()) : error != 0 && !touched;
                if (still) open.append(path);
                else if (!touched) done.append(path);
            } else if (!touched || error) {
                // skipped, never started, or a folder that is only partly there
                if (!touched || QFileInfo(source.toLocalFile()).isDir()) open.append(path);
            }
        }
        // cancelled in the question before anything happened: nothing to note
        if (cancelled && done.isEmpty()) {
            for (int i = 0; i < m_operations.size(); ++i) {
                if (m_operations.at(i).toMap().value(u"id"_s).toInt() == id) m_operations.removeAt(i--);
            }
            Q_EMIT operationsChanged();
            return;
        }
        const QString state = cancelled ? u"cancelled"_s : error ? u"failed"_s : !open.isEmpty() ? u"partial"_s : u"done"_s;
        setOperation(id, {{u"state"_s, state}, {u"error"_s, error && !cancelled ? j->errorString() : QString()},
                          {u"done"_s, done.mid(0, 500)}, {u"open"_s, open.mid(0, 500)},
                          {u"doneCount"_s, int(done.size())}, {u"openCount"_s, int(open.size())}});
        if (state != u"done"_s) {
            const QString what = cancelled ? i18n("%1: cancelled.", title) : error ? i18n("%1: not everything worked.", title)
                                                                                   : i18n("%1: something was left out.", title);
            Q_EMIT operationProblem(what + u' ' + i18n("%1 done, %2 not done.", int(done.size()), int(open.size())));
        }
    });
}

void Files::paste(const QUrl &folder)
{
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime) return;
    const bool wasCut = KIO::isClipboardDataCut(mime);
    const QStringList cutBefore = wasCut ? cutUrls() : QStringList();
    // files: our own copy job, so we learn what happened to each of them
    const QList<QUrl> urls = KUrlMimeData::urlsFromMimeData(mime, KUrlMimeData::PreferLocalUrls);
    if (!urls.isEmpty()) {
        KIO::CopyJob *job = wasCut ? KIO::move(urls, folder) : KIO::copy(urls, folder);
        job->setUiDelegate(delegate());
        KIO::FileUndoManager::self()->recordCopyJob(job);
        track(job, wasCut ? i18n("Move to “%1”", placeName(folder)) : i18n("Copy to “%1”", placeName(folder)), urls, !wasCut);
        auto created = std::make_shared<QList<QUrl>>();
        connect(job, &KIO::CopyJob::copyingDone, this, [created, folder](KIO::Job *, const QUrl &, const QUrl &to) {
            if (to.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == folder.adjusted(QUrl::StripTrailingSlash)) created->append(to);
        });
        connect(job, &KJob::result, this, [this, folder, created, wasCut, cutBefore](KJob *j) {
            if (!j->error() && wasCut) clearCutClipboard(cutBefore);
            if (!created->isEmpty()) Q_EMIT arrived(folder, *created);
        });
        return;
    }
    KIO::Job *job = KIO::paste(mime, folder);
    if (!job) return;
    job->setUiDelegate(delegate());
    auto created = std::make_shared<QList<QUrl>>();
    if (auto *pj = qobject_cast<KIO::PasteJob *>(job)) {
        connect(pj, &KIO::PasteJob::itemCreated, this, [created](const QUrl &u) { created->append(u); });
    }
    connect(job, &KJob::result, this, [this, folder, created, wasCut, cutBefore](KJob *j) {
        // cut and pasted: the clipboard has nothing left to move
        if (!j->error() && wasCut) clearCutClipboard(cutBefore);
        if (!created->isEmpty()) Q_EMIT arrived(folder, *created);
    });
}

// empties the clipboard, unless it holds something else by now
void Files::clearCutClipboard(const QStringList &was)
{
    if (cutUrls() == was) QGuiApplication::clipboard()->clear();
}

void Files::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

// ---- changes ----------------------------------------------------------------

void Files::trash(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    auto *job = new KIO::DeleteOrTrashJob(urls, KIO::AskUserActionInterface::Trash, KIO::AskUserActionInterface::DefaultConfirmation, this);
    track(job, i18n("Move to trash"), urls, false);
    // where there is no trash, KIO itself offers to delete for good
    job->start();
}

void Files::remove(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    auto *job = new KIO::DeleteOrTrashJob(urls, KIO::AskUserActionInterface::Delete, KIO::AskUserActionInterface::DefaultConfirmation, this);
    track(job, i18n("Delete permanently"), urls, false);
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

QString Files::renameError(const QUrl &url, const QString &newName) const
{
    const QString name = newName.trimmed();
    if (name.isEmpty()) return i18n("The name cannot be empty.");
    if (name.contains(u'/')) return i18n("The name cannot contain “/”.");
    if (name == u"."_s || name == u".."_s) return i18n("“%1” cannot be used as a name.", name);
    const QUrl dest = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    QUrl target = dest;
    target.setPath(joinPath(dest.path(), name));
    if (target == url) return {};
    if (url.isLocalFile() && QFileInfo::exists(target.toLocalFile()) && url.fileName().compare(name, Qt::CaseInsensitive) != 0) {
        return i18n("There is already an item called “%1” here.", name);
    }
    if (name.toUtf8().size() > 255) return i18n("This name is too long.");
    return {};
}

QString Files::rename(const QUrl &url, const QString &newName)
{
    const QString error = renameError(url, newName);
    if (!error.isEmpty()) return error;
    const QString name = newName.trimmed();
    const QUrl dest = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    QUrl target = dest;
    target.setPath(joinPath(dest.path(), name));
    if (target == url) return {};
    KIO::CopyJob *job = KIO::moveAs(url, target, KIO::HideProgressInfo);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {url}, target, job);
    return {};
}

static QUrl sibling(const QUrl &url, const QString &name)
{
    QUrl out = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    out.setPath(joinPath(out.path(), name));
    return out;
}

QVariantList Files::renamePreview(const QList<QUrl> &urls, const QVariantList &dirs, const QVariantMap &rule,
                                  const QStringList &taken) const
{
    const bool number = rule.value(u"mode"_s).toString() == u"number"_s;
    const QString base = rule.value(u"name"_s).toString().trimmed();
    const QString find = rule.value(u"find"_s).toString();
    const QString replace = rule.value(u"replace"_s).toString();
    const Qt::CaseSensitivity cs = rule.value(u"matchCase"_s).toBool() ? Qt::CaseSensitive : Qt::CaseInsensitive;
    const int digits = qBound(1, rule.value(u"digits"_s, 1).toInt(), 9);
    int n = rule.value(u"start"_s, 1).toInt();

    QStringList oldNames, newNames;
    for (int i = 0; i < urls.size(); ++i) {
        const QString old = urls[i].adjusted(QUrl::StripTrailingSlash).fileName();
        const int cut = baseNameLength(old, dirs.value(i).toBool());
        QString stem = old.left(cut);
        if (number) {
            const QString num = QString::number(n++).rightJustified(digits, u'0');
            if (!base.isEmpty()) stem = base;
            stem = rule.value(u"before"_s).toBool() ? num + u' ' + stem : stem + u' ' + num;
        } else if (!find.isEmpty()) {
            stem.replace(find, replace, cs);
        }
        oldNames.append(old);
        newNames.append(stem == old.left(cut) ? old : stem + old.mid(cut));
    }

    // names that stay in use: everything in the folder that is not renamed away
    QSet<QString> leaving;
    for (int i = 0; i < urls.size(); ++i) {
        if (oldNames[i] != newNames[i]) leaving.insert(oldNames[i]);
    }
    const QSet<QString> here(taken.cbegin(), taken.cend());
    QHash<QString, int> wanted;
    for (const QString &name : std::as_const(newNames)) ++wanted[name];

    QVariantList out;
    for (int i = 0; i < urls.size(); ++i) {
        const QString &name = newNames[i];
        QString error;
        if (name != oldNames[i]) {
            const bool dir = dirs.value(i).toBool();
            if (name.trimmed().isEmpty() || (!dir && name.left(baseNameLength(name, dir)).trimmed().isEmpty())
                || (name.startsWith(u'.') && !oldNames[i].startsWith(u'.'))) {
                error = i18n("Nothing is left of the name");
            } else if (name.contains(u'/')) {
                error = i18n("The name cannot contain “/”.");
            } else if (name.toUtf8().size() > 255) {
                error = i18n("This name is too long.");
            } else if (wanted.value(name) > 1) {
                error = i18n("Two items would get this name");
            } else if (!leaving.contains(name)) {
                const QUrl to = sibling(urls[i], name);
                const bool exists = to.isLocalFile() ? QFileInfo::exists(to.toLocalFile()) || QFileInfo(to.toLocalFile()).isSymLink()
                                                     : here.contains(name);
                if (exists) error = i18n("There is already an item with this name");
            }
        } else if (wanted.value(name) > 1) {
            error = i18n("Two items would get this name");
        }
        out.append(QVariantMap{{u"name"_s, oldNames[i]}, {u"newName"_s, name}, {u"error"_s, error}});
    }
    return out;
}

QString Files::renameMany(const QList<QUrl> &urls, const QVariantList &dirs, const QVariantMap &rule, const QStringList &taken)
{
    // checked again: the folder may have changed since the preview
    const QVariantList preview = renamePreview(urls, dirs, rule, taken);
    QList<std::pair<QUrl, QUrl>> todo;
    for (int i = 0; i < preview.size(); ++i) {
        const QVariantMap row = preview[i].toMap();
        const QString error = row.value(u"error"_s).toString();
        if (!error.isEmpty()) return i18n("“%1”: %2", row.value(u"newName"_s).toString(), error);
        if (row.value(u"name"_s) != row.value(u"newName"_s)) {
            todo.append({urls[i], sibling(urls[i], row.value(u"newName"_s).toString())});
        }
    }
    if (todo.isEmpty()) return {};

    QSet<QUrl> sources;
    for (const auto &t : std::as_const(todo)) sources.insert(t.first);
    const bool inUse = std::any_of(todo.cbegin(), todo.cend(), [&](const auto &t) { return sources.contains(t.second); });
    const QUrl folder = todo.first().first.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    const auto show = [this, folder](bool, const QList<QUrl> &renamed) {
        if (!renamed.isEmpty()) Q_EMIT arrived(folder, renamed);
    };
    if (!inUse) {
        renameStep(todo, show);
        return {};
    }

    // some new names are still in use by others of the lot (renumbering,
    // swapping): over spare names first. KIO takes a batch back in the order
    // it was done, which only works when no name is used twice in it
    QList<std::pair<QUrl, QUrl>> away, back;
    for (int i = 0; i < todo.size(); ++i) {
        const QString name = todo[i].first.fileName();
        const int cut = baseNameLength(name, false);
        const QUrl spare = sibling(todo[i].first, u"%1~renaming%2%3"_s.arg(name.left(cut)).arg(i + 1).arg(name.mid(cut)));
        away.append({todo[i].first, spare});
        back.append({spare, todo[i].second});
    }
    renameStep(away, [this, away, back, show](bool ok, const QList<QUrl> &moved) {
        if (!ok) {
            // not recorded for Undo: give the spare names back at once
            for (const auto &[from, spare] : away) {
                if (moved.contains(spare)) KIO::moveAs(spare, from, KIO::HideProgressInfo)->setUiDelegate(delegate());
            }
            return;
        }
        renameStep(back, [this, show](bool done, const QList<QUrl> &renamed) {
            if (done) m_twoSteps.insert(KIO::FileUndoManager::self()->currentCommandSerialNumber());
            show(done, renamed);
        });
    });
    return {};
}

void Files::renameStep(const QList<std::pair<QUrl, QUrl>> &steps, std::function<void(bool, const QList<QUrl> &)> then)
{
    QList<QUrl> sources;
    for (const auto &s : steps) sources.append(s.first);
    // KIO hands over the name without what it takes for the extension and
    // puts that back itself
    auto next = std::make_shared<int>(0);
    KIO::BatchRenameJob *job = KIO::batchRenameWithFunction(sources, [steps, next](QStringView stem) {
        const auto &[from, to] = steps.at((*next)++);
        const QString kept = from.fileName().mid(stem.size());
        const QString name = to.fileName();
        return name.endsWith(kept) ? name.chopped(kept.size()) : name;
    });
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::BatchRename, sources, steps.first().second, job);
    auto renamed = std::make_shared<QList<QUrl>>();
    connect(job, &KIO::BatchRenameJob::fileRenamed, this, [renamed](const QUrl &, const QUrl &to) { renamed->append(to); });
    connect(job, &KJob::result, this, [this, renamed, then = std::move(then)](KJob *j) {
        if (j->error()) Q_EMIT operationProblem(i18n("Not all items were renamed: %1", j->errorString()));
        then(!j->error(), *renamed);
    });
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
    url.setPath(joinPath(url.path(), freeName(folder, i18n("New folder"))));
    KIO::MkdirJob *job = KIO::mkdir(url);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, url, job);
    return url;
}

QUrl Files::newTextFile(const QUrl &folder)
{
    QUrl url = folder.adjusted(QUrl::StripTrailingSlash);
    url.setPath(joinPath(url.path(), freeName(folder, i18n("New text document.txt"))));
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
    auto *undo = KIO::FileUndoManager::self();
    // the second half of a renumbering first, then the first one with it
    if (m_twoSteps.remove(undo->currentCommandSerialNumber())) {
        connect(undo, &KIO::FileUndoManager::undoJobFinished, this, [undo] { undo->undo(); },
                Qt::ConnectionType(Qt::QueuedConnection | Qt::SingleShotConnection));
    }
    undo->undo();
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
    // the keys first: Ctrl copies, also into the folder the items are in
    const Qt::KeyboardModifiers mods = QGuiApplication::queryKeyboardModifiers();
    const bool copying = action == u"copy"_s || (action.isEmpty() && (mods & Qt::ControlModifier));
    QList<QUrl> list;
    for (const QUrl &u : urls) {
        if (u.adjusted(QUrl::StripTrailingSlash) == t) continue;
        if (u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == t && !copying) continue;
        list.append(u);
    }
    if (list.isEmpty()) return;
    if (target.scheme() == u"trash"_s) {
        trash(list);
        return;
    }
    bool move = action == u"move"_s;
    if (action.isEmpty()) {
        move = mods & Qt::ControlModifier ? false : mods & Qt::ShiftModifier ? true : sameDevice(list, target);
    }
    KIO::CopyJob *job = move ? KIO::move(list, target) : KIO::copy(list, target);
    job->setUiDelegate(delegate());
    KIO::FileUndoManager::self()->recordCopyJob(job);
    track(job, move ? i18n("Move to “%1”", placeName(target)) : i18n("Copy to “%1”", placeName(target)), list, !move);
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
    dragEnd();
}

void Files::dragOver(const QList<QUrl> &urls, const QUrl &target)
{
    m_dragUrls = urls;
    m_dragTarget = target;
    refreshDragHint();
}

void Files::dragEnd()
{
    dragOver({}, {});
}

void Files::refreshDragHint()
{
    QString hint;
    const QUrl t = m_dragTarget.adjusted(QUrl::StripTrailingSlash);
    const Qt::KeyboardModifiers mods = QGuiApplication::queryKeyboardModifiers();
    const bool copyKey = mods & Qt::ControlModifier;
    // the same rules as drop()
    const bool useful = !t.isEmpty() && std::any_of(m_dragUrls.cbegin(), m_dragUrls.cend(), [&](const QUrl &u) {
        return u.adjusted(QUrl::StripTrailingSlash) != t && (copyKey || u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) != t);
    });
    if (useful) {
        if (t.scheme() == u"trash"_s) hint = i18n("Move to trash");
        else if (!copyKey && (mods & Qt::ShiftModifier || sameDevice(m_dragUrls, t))) hint = i18n("Move to “%1”", placeName(t));
        else hint = i18n("Copy to “%1”", placeName(t));
    }
    if (hint == m_dragHint) return;
    m_dragHint = hint;
    Q_EMIT dragHintChanged();
}

// ---- navigation -------------------------------------------------------------

QString Files::pathError(const QUrl &url) const
{
    if (!url.isLocalFile()) return {};
    const QFileInfo info(url.toLocalFile());
    if (!info.exists()) return i18n("“%1” does not exist. Check the path.", url.toLocalFile());
    if (info.isDir() && (!info.isReadable() || !info.isExecutable())) return i18n("You are not allowed to open “%1”.", url.toLocalFile());
    return {};
}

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
    // short shell:/-like names for well-known places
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
    // the top of an archive: up is the folder the archive file is in
    const QUrl archive = Archives::fileOf(url);
    if (!archive.isEmpty()) {
        QString inside = url.path();
        while (inside.endsWith(u'/')) inside.chop(1);
        if (inside == archive.path()) return KIO::upUrl(archive);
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

bool Files::exists(const QUrl &url) const
{
    return url.isLocalFile() && QFileInfo::exists(url.toLocalFile());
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
