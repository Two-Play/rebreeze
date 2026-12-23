/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "details.h"
#include <utility>

#include <KFormat>
#include <KLocalizedString>

#include <QClipboard>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QLocale>
#include <QMimeDatabase>
#include <QPointer>
#include <QThread>

#include <sys/stat.h>

#if HAVE_FILEMETADATA
#include <KFileMetaData/ExtractorCollection>
#include <KFileMetaData/PropertyInfo>
#include <KFileMetaData/SimpleExtractionResult>
#endif

using namespace Qt::StringLiterals;

namespace
{
// runs fn on a thread of its own, which cleans up after itself
template<typename Fn>
void inThread(Fn fn)
{
    QThread *t = QThread::create(std::move(fn));
    QObject::connect(t, &QThread::finished, t, &QObject::deleteLater);
    t->start(QThread::LowPriority);
}

// hands a result back to the main thread, if the object still exists
template<typename Fn>
void back(QPointer<FileDetails> guard, Fn fn)
{
    QMetaObject::invokeMethod(qApp, [guard, fn = std::move(fn)]() mutable {
        if (guard) fn(guard.data());
    }, Qt::QueuedConnection);
}

QVariantMap entry(const QString &group, const QString &label, const QString &value)
{
    return {{u"group"_s, group}, {u"label"_s, label}, {u"value"_s, value}};
}

QCryptographicHash::Algorithm algorithmOf(const QString &id, bool *ok)
{
    *ok = true;
    if (id == u"md5"_s) return QCryptographicHash::Md5;
    if (id == u"sha1"_s) return QCryptographicHash::Sha1;
    if (id == u"sha256"_s) return QCryptographicHash::Sha256;
    if (id == u"sha512"_s) return QCryptographicHash::Sha512;
    *ok = false;
    return QCryptographicHash::Md5;
}

QString octal(mode_t mode)
{
    return QString::number(mode & 07777, 8).rightJustified(4, u'0');
}

// everything read from the file itself, on the worker thread
QVariantList readDetails(const QString &path)
{
    QVariantList out;
    const QString file = i18nc("details group", "File");
    const QFileInfo fi(path);
    const QMimeType mime = QMimeDatabase().mimeTypeForFile(fi);
    const QLocale locale;

    out << entry(file, i18n("Full path"), fi.absoluteFilePath());
    out << entry(file, i18n("Type"), i18nc("mime comment (mime name)", "%1 (%2)", mime.comment(), mime.name()));
    if (fi.isSymLink()) out << entry(file, i18n("Points to"), fi.symLinkTarget());
    if (!fi.isDir()) out << entry(file, i18n("Size in bytes"), locale.toString(qulonglong(fi.size())));

    struct stat st;
    if (::lstat(QFile::encodeName(path).constData(), &st) == 0) {
        out << entry(file, i18n("Permissions"), octal(st.st_mode));
        out << entry(file, i18n("Owner (ID)"), i18nc("user name (numeric id)", "%1 (%2)", fi.owner(), QString::number(st.st_uid)));
        out << entry(file, i18n("Group (ID)"), i18nc("group name (numeric id)", "%1 (%2)", fi.group(), QString::number(st.st_gid)));
        out << entry(file, i18n("Inode"), QString::number(qulonglong(st.st_ino)));
        out << entry(file, i18n("Hard links"), QString::number(qulonglong(st.st_nlink)));
        out << entry(file, i18n("Blocks"), locale.toString(qulonglong(st.st_blocks)));
        const QDateTime changed = QDateTime::fromSecsSinceEpoch(st.st_ctime);
        out << entry(file, i18n("Status changed"),
                     i18nc("date, time", "%1, %2", locale.toString(changed.date(), QLocale::LongFormat), locale.toString(changed.time(), QLocale::ShortFormat)));
    }

    bool haveSize = false;
    if (mime.name().startsWith(u"image/"_s)) {
        QImageReader reader(path);
        const QSize size = reader.size();
        if (size.isValid()) {
            haveSize = true;
            const QString image = i18nc("details group", "Image");
            out << entry(image, i18n("Dimensions"), i18nc("width × height pixels", "%1 × %2 pixels", size.width(), size.height()));
            if (!reader.format().isEmpty()) out << entry(image, i18n("Format"), QString::fromLatin1(reader.format()).toUpper());
        }
    }

#if HAVE_FILEMETADATA
    if (fi.isFile()) {
        KFileMetaData::ExtractorCollection collection;
        KFileMetaData::SimpleExtractionResult result(path, mime.name(), KFileMetaData::ExtractionResult::ExtractMetaData);
        const auto extractors = collection.fetchExtractors(mime.name());
        for (KFileMetaData::Extractor *ex : extractors) ex->extract(&result);
        const QString meta = i18nc("details group", "Content");
        const auto props = result.properties();
        for (auto it = props.cbegin(); it != props.cend(); ++it) {
            // already shown as the picture's dimensions
            if (haveSize && (it.key() == KFileMetaData::Property::Width || it.key() == KFileMetaData::Property::Height)) continue;
            const KFileMetaData::PropertyInfo info(it.key());
            const QString value = info.formatAsDisplayString(it.value());
            if (!value.isEmpty()) out << entry(meta, info.displayName(), value);
        }
    }
#endif
    return out;
}
}

FileDetails::FileDetails(QObject *parent)
    : QObject(parent)
{
}

FileDetails::~FileDetails()
{
    m_stop->store(true);
}

void FileDetails::setUrl(const QUrl &url)
{
    if (url == m_url) return;
    cancel();
    m_url = url;
    m_checksums.clear();
    m_failed.clear();
    Q_EMIT urlChanged();
    Q_EMIT checksumsChanged();
    load();
}

bool FileDetails::canHash() const
{
    if (!m_url.isLocalFile()) return false;
    const QFileInfo fi(m_url.toLocalFile());
    return fi.isFile() && fi.isReadable();
}

void FileDetails::load()
{
    m_entries.clear();
    const int generation = ++m_generation;
    if (!m_url.isLocalFile()) {
        m_entries << entry(i18nc("details group", "File"), i18n("Address"), m_url.toDisplayString(QUrl::PreferLocalFile));
        m_loading = false;
        Q_EMIT entriesChanged();
        return;
    }
    m_loading = true;
    Q_EMIT entriesChanged();
    const QString path = m_url.toLocalFile();
    QPointer<FileDetails> guard(this);
    inThread([path, guard, generation] {
        QVariantList list = readDetails(path);
        back(guard, [list = std::move(list), generation](FileDetails *self) {
            if (generation != self->m_generation) return;
            self->m_entries = list;
            self->m_loading = false;
            Q_EMIT self->entriesChanged();
        });
    });
}

void FileDetails::compute(const QString &algorithm)
{
    bool ok;
    const auto algo = algorithmOf(algorithm, &ok);
    if (!ok || !canHash() || m_checksums.contains(algorithm)) return;
    if (!m_hashing.isEmpty()) {
        // another one is running: this one follows when it is done
        if (m_hashing != algorithm) m_pending = algorithm;
        return;
    }
    m_failed.removeAll(algorithm);
    m_hashing = algorithm;
    m_progress = 0;
    m_stop = std::make_shared<std::atomic_bool>(false);
    Q_EMIT checksumsChanged();
    Q_EMIT progressChanged();

    const QString path = m_url.toLocalFile();
    const auto stop = m_stop;
    QPointer<FileDetails> guard(this);
    inThread([path, algo, algorithm, stop, guard] {
        QFile f(path);
        QString digest;
        if (f.open(QIODevice::ReadOnly)) {
            QCryptographicHash hash(algo);
            const qint64 total = std::max<qint64>(1, f.size());
            qint64 done = 0;
            int lastPercent = -1;
            QByteArray buf(1 << 20, Qt::Uninitialized);
            while (!stop->load()) {
                const qint64 n = f.read(buf.data(), buf.size());
                if (n <= 0) break;
                hash.addData(QByteArrayView(buf.constData(), n));
                done += n;
                const int percent = int(done * 100 / total);
                if (percent != lastPercent) {
                    lastPercent = percent;
                    back(guard, [percent, stop](FileDetails *self) {
                        if (stop != self->m_stop) return;
                        self->m_progress = percent / 100.0;
                        Q_EMIT self->progressChanged();
                    });
                }
            }
            if (!stop->load() && f.error() == QFile::NoError) digest = QString::fromLatin1(hash.result().toHex());
        }
        back(guard, [digest, algorithm, stop](FileDetails *self) {
            if (stop != self->m_stop) return;
            self->m_hashing.clear();
            if (!digest.isEmpty()) self->m_checksums.insert(algorithm, digest);
            else if (!stop->load()) self->m_failed.append(algorithm);
            Q_EMIT self->checksumsChanged();
            const QString next = std::exchange(self->m_pending, QString());
            if (!next.isEmpty()) self->compute(next);
        });
    });
}

void FileDetails::cancel()
{
    m_stop->store(true);
    m_pending.clear();
    if (!m_hashing.isEmpty()) {
        m_hashing.clear();
        Q_EMIT checksumsChanged();
    }
}

QString FileDetails::normalized(const QString &checksum) const
{
    QString s = checksum.trimmed().toLower();
    // "<digest>  filename" as written by sha256sum
    s = s.section(u' ', 0, 0);
    return s;
}

QString FileDetails::algorithmFor(const QString &checksum) const
{
    const QString s = normalized(checksum);
    for (const QChar c : s)
        if (!c.isDigit() && (c < u'a' || c > u'f')) return {};
    switch (s.size()) {
    case 32:
        return u"md5"_s;
    case 40:
        return u"sha1"_s;
    case 64:
        return u"sha256"_s;
    case 128:
        return u"sha512"_s;
    }
    return {};
}

void FileDetails::copy(const QString &text) const
{
    QGuiApplication::clipboard()->setText(text);
}
