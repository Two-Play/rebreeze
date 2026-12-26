/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "archives.h"
#include "files.h"

#include <KFileUtils>
#include <KIO/CopyJob>
#include <KIO/FileUndoManager>
#include <KIO/JobTracker>
#include <KIO/JobUiDelegateFactory>
#include <KIO/ListJob>
#include <KIO/MkdirJob>
#include <KIO/UDSEntry>
#include <KJob>
#include <KJobTrackerInterface>
#include <KLocalizedString>
#include <KProtocolInfo>

#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>

#include <memory>

using namespace Qt::StringLiterals;

namespace
{
QString tool(const QString &name)
{
    return QStandardPaths::findExecutable(name);
}

// 7z for zip and 7z (or zip), tar for tar.gz and tar.xz
QString sevenZip()
{
    for (const QString &n : {u"7z"_s, u"7zz"_s, u"7za"_s}) {
        const QString p = tool(n);
        if (!p.isEmpty()) return p;
    }
    return QString();
}

// making an archive with a command line tool, as a job: it shows its
// progress in the notifications like KIO's own jobs and can be stopped there
class CompressJob : public KJob
{
public:
    CompressJob(const QString &title, const QString &program, const QStringList &args, const QString &dir, const QString &target, QObject *parent)
        : KJob(parent)
        , m_title(title)
        , m_program(program)
        , m_args(args)
        , m_dir(dir)
        , m_target(target)
    {
        setCapabilities(KJob::Killable);
    }

    void start() override
    {
        Q_EMIT description(this, m_title, qMakePair(i18nc("The destination of a file operation", "Destination"), m_target));
        m_process.setWorkingDirectory(m_dir);
        m_process.setProcessChannelMode(QProcess::MergedChannels);
        connect(&m_process, &QProcess::readyRead, this, [this] {
            // 7z with -bsp1 tells " 42%"
            static const QRegularExpression percent(u"(\\d+)%"_s);
            const QString out = QString::fromLocal8Bit(m_process.readAll());
            m_output += out;
            auto it = percent.globalMatch(out);
            int last = -1;
            while (it.hasNext()) last = it.next().captured(1).toInt();
            if (last >= 0) setPercent(last);
        });
        connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
            if (m_killed) return;
            if (status != QProcess::NormalExit || code > 1) {
                if (QFileInfo(m_target).isFile()) QFile::remove(m_target);
                setError(KJob::UserDefinedError);
                setErrorText(i18n("Could not create the archive:\n%1", m_output.trimmed().right(600)));
            }
            emitResult();
        });
        connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e != QProcess::FailedToStart) return;
            setError(KJob::UserDefinedError);
            setErrorText(i18n("Could not start %1.", m_program));
            emitResult();
        });
        m_process.start(m_program, m_args);
        // 7z asks for a password on stdin (rar with password …): nobody answers,
        // so it fails with its message instead of waiting for ever
        m_process.closeWriteChannel();
    }

protected:
    bool doKill() override
    {
        m_killed = true;
        m_process.kill();
        m_process.waitForFinished(2000);
        if (QFileInfo(m_target).isFile()) QFile::remove(m_target);
        return true;
    }

private:
    QProcess m_process;
    QString m_title;
    QString m_program;
    QStringList m_args;
    QString m_dir;
    QString m_target;
    QString m_output;
    bool m_killed = false;
};
}

Archives::Archives(Files *files, QObject *parent)
    : QObject(parent)
    , m_files(files)
{
}

QVariantList Archives::formats() const
{
    QVariantList out;
    const bool seven = !sevenZip().isEmpty();
    if (seven || !tool(u"zip"_s).isEmpty()) out << QVariantMap{{u"format"_s, u"zip"_s}, {u"text"_s, i18n("ZIP file")}};
    if (seven) out << QVariantMap{{u"format"_s, u"7z"_s}, {u"text"_s, i18n("7z file")}};
    if (!tool(u"tar"_s).isEmpty()) {
        out << QVariantMap{{u"format"_s, u"tar.gz"_s}, {u"text"_s, i18n("TAR.GZ file")}};
        if (!tool(u"xz"_s).isEmpty()) out << QVariantMap{{u"format"_s, u"tar.xz"_s}, {u"text"_s, i18n("TAR.XZ file")}};
    }
    return out;
}

// KDE's own archive protocols only: KProtocolManager picks any that claims
// the type, with Krusader installed sometimes its krarc, which fileOf() and
// the rest of the app do not know
static QString archiveProtocol(const QString &mimeType)
{
    for (const QString &protocol : {u"zip"_s, u"tar"_s, u"sevenz"_s, u"ar"_s}) {
        if (KProtocolInfo::archiveMimetypes(protocol).contains(mimeType)) return protocol;
    }
    return QString();
}

bool Archives::canBrowse(const QString &mimeType) const
{
    if (mimeType.isEmpty()) return false;
    const QString protocol = archiveProtocol(mimeType);
    // an OpenDocument or a web archive is a zip too, but opened as a document
    return !protocol.isEmpty() && !mimeType.startsWith(u"application/vnd.oasis"_s)
        && !mimeType.startsWith(u"application/vnd.openxmlformats"_s) && mimeType != u"application/x-webarchive"_s
        && mimeType != u"application/java-archive"_s && !mimeType.startsWith(u"application/x-krita"_s)
        && !mimeType.startsWith(u"application/epub"_s);
}

bool Archives::isArchive(const QString &mimeType) const
{
    if (canBrowse(mimeType)) return true;
    const bool rar = mimeType == u"application/vnd.rar"_s || mimeType == u"application/x-rar"_s;
    return rar && !sevenZip().isEmpty();
}

QUrl Archives::browseUrl(const QUrl &file, const QString &mimeType) const
{
    if (!file.isLocalFile() || !canBrowse(mimeType)) return QUrl();
    QUrl u = file;
    u.setScheme(archiveProtocol(mimeType));
    u.setPath(file.path() + u'/');
    return u;
}

QUrl Archives::fileOf(const QUrl &url)
{
    const QString scheme = url.scheme();
    if (scheme != u"zip"_s && scheme != u"tar"_s && scheme != u"sevenz"_s && scheme != u"ar"_s) return QUrl();
    // the longest beginning of the path that is a file
    QString path = url.path();
    while (path.size() > 1) {
        while (path.endsWith(u'/') && path.size() > 1) path.chop(1);
        const QFileInfo info(path);
        if (info.isFile()) return QUrl::fromLocalFile(path);
        const int slash = path.lastIndexOf(u'/');
        if (slash <= 0) break;
        path.truncate(slash);
    }
    return QUrl();
}

QString Archives::baseName(const QString &fileName) const
{
    const QString suffix = QMimeDatabase().suffixForFileName(fileName);
    if (!suffix.isEmpty() && fileName.size() > suffix.size() + 1) return fileName.left(fileName.size() - suffix.size() - 1);
    const int dot = fileName.lastIndexOf(u'.');
    return dot > 0 ? fileName.left(dot) : fileName;
}

QUrl Archives::freeUrl(const QUrl &folder, const QString &name) const
{
    QUrl u = folder.adjusted(QUrl::StripTrailingSlash);
    QString n = name;
    if (folder.isLocalFile() && QFileInfo::exists(QDir(folder.toLocalFile()).filePath(n))) {
        n = KFileUtils::suggestName(folder, n);
    }
    u.setPath(joinPath(u.path(), n));
    return u;
}

void Archives::extract(const QList<QUrl> &archives, const QUrl &folder, bool subfolder)
{
    const QMimeDatabase db;
    for (const QUrl &a : archives) {
        const QString mime = db.mimeTypeForUrl(a).name();
        if (isArchive(mime)) extractOne(a, mime, folder, subfolder);
    }
}

void Archives::extractOne(const QUrl &archive, const QString &mimeType, const QUrl &folder, bool subfolder)
{
    const QString name = baseName(archive.fileName());
    const QUrl root = browseUrl(archive, mimeType);
    if (root.isEmpty()) {
        // rar and others: 7z does it
        const QUrl target = freeUrl(folder, name);
        if (!target.isLocalFile()) return;
        QDir().mkpath(target.toLocalFile());
        auto *job = new CompressJob(i18nc("@title job", "Extracting"), sevenZip(),
                                    {u"x"_s, u"-bsp1"_s, u"-bso0"_s, u"-y"_s, u"-o"_s + target.toLocalFile(), u"--"_s, archive.toLocalFile()},
                                    folder.toLocalFile(), target.toLocalFile(), this);
        job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        KIO::getJobTracker()->registerJob(job);
        connect(job, &KJob::result, this, [this, folder, target](KJob *j) {
            if (!j->error()) Q_EMIT m_files->arrived(folder, {target});
        });
        job->start();
        return;
    }

    // what is at the top of the archive decides: one thing comes out as it
    // is, several go into a folder of the archive's name
    auto names = std::make_shared<QStringList>();
    auto *list = KIO::listDir(root, KIO::HideProgressInfo);
    // a broken archive: KIO says so
    list->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    connect(list, &KIO::ListJob::entries, this, [names](KIO::Job *, const KIO::UDSEntryList &entries) {
        for (const KIO::UDSEntry &e : entries) {
            const QString n = e.stringValue(KIO::UDSEntry::UDS_NAME);
            if (n != u"."_s && n != u".."_s) names->append(n);
        }
    });
    connect(list, &KJob::result, this, [this, root, folder, name, names, subfolder](KJob *j) {
        if (j->error() || names->isEmpty()) return;
        QList<QUrl> sources;
        for (const QString &n : std::as_const(*names)) {
            QUrl src = root;
            src.setPath(root.path() + n);
            sources << src;
        }
        if (!subfolder && sources.size() == 1) {
            const QUrl result = freeUrl(folder, names->first());
            copyOut(sources, result, true, folder, result);
            return;
        }
        // the folder first, then everything into it
        const QUrl result = freeUrl(folder, name);
        auto *mkdir = KIO::mkdir(result);
        mkdir->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, result, mkdir);
        connect(mkdir, &KJob::result, this, [this, sources, result, folder](KJob *m) {
            if (m->error()) return;
            copyOut(sources, result, false, folder, result);
        });
    });
}

void Archives::copyOut(const QList<QUrl> &sources, const QUrl &target, bool as, const QUrl &folder, const QUrl &shown)
{
    KIO::CopyJob *copy = as ? KIO::copyAs(sources.first(), target) : KIO::copy(sources, target);
    copy->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    KIO::FileUndoManager::self()->recordCopyJob(copy);
    connect(copy, &KJob::result, this, [this, folder, shown](KJob *c) {
        if (!c->error()) Q_EMIT m_files->arrived(folder, {shown});
    });
}

QUrl Archives::compress(const QList<QUrl> &urls, const QString &format)
{
    if (urls.isEmpty() || !urls.first().isLocalFile()) return QUrl();
    const QString dir = QFileInfo(urls.first().toLocalFile()).absolutePath();
    QStringList names;
    for (const QUrl &u : urls) {
        if (!u.isLocalFile()) return QUrl();
        names << QFileInfo(u.toLocalFile()).fileName();
    }
    // one thing: its name; several: the folder's
    const QString base = urls.size() == 1 ? (QFileInfo(urls.first().toLocalFile()).isDir() ? names.first() : baseName(names.first()))
                                          : QFileInfo(dir).fileName();
    const QUrl folder = QUrl::fromLocalFile(dir);
    const QUrl target = freeUrl(folder, (base.isEmpty() ? i18n("Archive") : base) + u'.' + format);
    const QString out = target.toLocalFile();

    QString program;
    QStringList args;
    if (format == u"zip"_s || format == u"7z"_s) {
        program = sevenZip();
        if (!program.isEmpty()) {
            args = {u"a"_s, u"-t"_s + format, u"-bsp1"_s, u"-bso0"_s, u"-y"_s, out, u"--"_s};
        } else if (format == u"zip"_s) {
            program = tool(u"zip"_s);
            args = {u"-r"_s, u"-q"_s, out, u"--"_s};
        }
    } else if (format == u"tar.gz"_s || format == u"tar.xz"_s) {
        program = tool(u"tar"_s);
        args = {format == u"tar.gz"_s ? u"-czf"_s : u"-cJf"_s, out, u"--"_s};
    }
    if (program.isEmpty()) return QUrl();
    args << names;

    auto *job = new CompressJob(i18nc("@title job", "Compressing"), program, args, dir, out, this);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    KIO::getJobTracker()->registerJob(job);
    connect(job, &KJob::result, this, [this, folder, target](KJob *j) {
        if (!j->error()) Q_EMIT m_files->arrived(folder, {target});
    });
    job->start();
    return target;
}
