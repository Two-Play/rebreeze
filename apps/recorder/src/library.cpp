/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "library.h"
#include "testhooks.h"
#include "meter.h"

#include <KEMailClientLauncherJob>
#include <KIO/CopyJob>
#include <KIO/OpenFileManagerWindowJob>
#include <KIO/OpenUrlJob>
#include <KLocalizedString>

#include <QClipboard>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QMimeData>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <algorithm>

using namespace Qt::StringLiterals;

Library *Library::s_instance = nullptr;

namespace
{
const QStringList kSuffixes{u"ogg"_s, u"opus"_s, u"oga"_s, u"flac"_s, u"wav"_s, u"mp3"_s, u"m4a"_s, u"aac"_s, u"webm"_s};

QString dataDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/rebreeze-recorder"_s;
}
}

Library::Library(QObject *parent)
    : QAbstractListModel(parent)
    , m_watcher(new QFileSystemWatcher(this))
    , m_rescan(new QTimer(this))
    , m_test(!TEST_ENV("REBREEZE_RECORDER_TEST").isEmpty())
{
    s_instance = this;
    m_rescan->setSingleShot(true);
    m_rescan->setInterval(300);
    connect(m_rescan, &QTimer::timeout, this, &Library::rescan);
    connect(m_watcher, &QFileSystemWatcher::directoryChanged, m_rescan, qOverload<>(&QTimer::start));
    loadIndex();
}

Library *Library::instance()
{
    return s_instance;
}

int Library::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_shown.size();
}

QHash<int, QByteArray> Library::roleNames() const
{
    return {{PathRole, "path"},         {NameRole, "name"},         {FileNameRole, "fileName"},
            {ModifiedRole, "modified"}, {SizeRole, "size"},         {DurationRole, "duration"},
            {MarkersRole, "markers"},   {TranscriptRole, "transcript"}, {FormatRole, "format"}};
}

QVariant Library::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_shown.size()) return {};
    const Recording &r = m_all.at(m_shown.at(index.row()));
    switch (role) {
    case PathRole: return r.path;
    case NameRole: return r.name;
    case FileNameRole: return QFileInfo(r.path).fileName();
    case ModifiedRole: return r.modified;
    case SizeRole: return r.size;
    case DurationRole: return r.duration;
    case MarkersRole: return markers(r.path);
    case TranscriptRole: return transcript(r.path);
    case FormatRole: return QFileInfo(r.path).suffix().toUpper();
    }
    return {};
}

QVariantMap Library::get(const QString &path) const
{
    const int i = std::find_if(m_all.cbegin(), m_all.cend(), [&](const Recording &r) { return r.path == path; }) - m_all.cbegin();
    if (i >= m_all.size()) return {};
    const Recording &r = m_all.at(i);
    return {{u"path"_s, r.path},         {u"name"_s, r.name},           {u"fileName"_s, QFileInfo(r.path).fileName()},
            {u"modified"_s, r.modified}, {u"size"_s, r.size},           {u"duration"_s, r.duration},
            {u"markers"_s, markers(r.path)}, {u"transcript"_s, transcript(r.path)}, {u"format"_s, QFileInfo(r.path).suffix().toUpper()}};
}

int Library::indexOf(const QString &path) const
{
    for (int i = 0; i < m_shown.size(); ++i)
        if (m_all.at(m_shown.at(i)).path == path) return i;
    return -1;
}

QString Library::pathAt(int row) const
{
    return row >= 0 && row < m_shown.size() ? m_all.at(m_shown.at(row)).path : QString();
}

// ---- the folder ---------------------------------------------------------------------

void Library::setFolder(const QString &folder)
{
    if (folder == m_folder) return;
    if (!m_folder.isEmpty()) m_watcher->removePath(m_folder);
    m_folder = folder;
    Q_EMIT folderChanged();
    rescan();
}

void Library::setSearch(const QString &v)
{
    if (v == m_search) return;
    m_search = v;
    Q_EMIT searchChanged();
    beginResetModel();
    applyFilter();
    endResetModel();
    Q_EMIT countChanged();
}

void Library::rescan()
{
    if (!m_folder.isEmpty() && QFileInfo(m_folder).isDir() && !m_watcher->directories().contains(m_folder)) m_watcher->addPath(m_folder);
    QList<Recording> found;
    const QDir dir(m_folder);
    for (const QFileInfo &f : dir.entryInfoList(QDir::Files | QDir::Readable, QDir::NoSort)) {
        if (!kSuffixes.contains(f.suffix().toLower())) continue;
        // a file being written by an edit
        if (f.fileName().startsWith(u'.')) continue;
        Recording r;
        r.path = f.absoluteFilePath();
        r.name = f.completeBaseName();
        r.modified = f.lastModified().toMSecsSinceEpoch();
        r.size = f.size();
        const QJsonObject e = entry(r.path);
        // the length is only trusted for the same file
        if (e.value(u"size"_s).toInteger() == r.size && e.contains(u"duration"_s)) r.duration = e.value(u"duration"_s).toInteger(-1);
        if (r.duration < 0 && !m_probeQueue.contains(r.path)) m_probeQueue << r.path;
        found << r;
    }
    std::sort(found.begin(), found.end(), [](const Recording &a, const Recording &b) {
        return a.modified != b.modified ? a.modified > b.modified : a.name.localeAwareCompare(b.name) < 0;
    });
    beginResetModel();
    m_all = found;
    applyFilter();
    endResetModel();
    Q_EMIT countChanged();
    probeNext();
}

void Library::applyFilter()
{
    m_shown.clear();
    const QString s = m_search.trimmed();
    for (int i = 0; i < m_all.size(); ++i) {
        const Recording &r = m_all.at(i);
        if (s.isEmpty() || r.name.contains(s, Qt::CaseInsensitive) || transcript(r.path).contains(s, Qt::CaseInsensitive)) m_shown << i;
    }
}

void Library::updateRecording(const QString &path)
{
    for (int i = 0; i < m_shown.size(); ++i) {
        if (m_all.at(m_shown.at(i)).path != path) continue;
        Q_EMIT dataChanged(index(i), index(i));
    }
    Q_EMIT changedRecording(path);
}

// ---- lengths: ffprobe, one file after the other ------------------------------------

void Library::probeNext()
{
    if (m_probe || m_probeQueue.isEmpty()) return;
    const QString ffprobe = QStandardPaths::findExecutable(u"ffprobe"_s);
    if (ffprobe.isEmpty()) {
        m_probeQueue.clear();
        return;
    }
    const QString path = m_probeQueue.takeFirst();
    m_probe = new QProcess(this);
    connect(m_probe, &QProcess::finished, this, [this, path] {
        bool ok = false;
        const double s = QString::fromUtf8(m_probe->readAllStandardOutput()).trimmed().toDouble(&ok);
        m_probe->deleteLater();
        m_probe = nullptr;
        if (ok) {
            for (Recording &r : m_all) {
                if (r.path != path) continue;
                r.duration = qint64(s * 1000.0 + 0.5);
                QJsonObject e = entry(path);
                e[u"duration"_s] = r.duration;
                e[u"size"_s] = r.size;
                setEntry(path, e);
                updateRecording(path);
            }
        }
        probeNext();
    });
    m_probe->start(ffprobe, {u"-v"_s, u"error"_s, u"-show_entries"_s, u"format=duration"_s, u"-of"_s, u"csv=p=0"_s, path});
}

// ---- what is kept beside the files --------------------------------------------------

void Library::loadIndex()
{
    QFile f(dataDir() + u"/recordings.json"_s);
    if (f.open(QIODevice::ReadOnly)) m_index = QJsonDocument::fromJson(f.readAll()).object();
}

void Library::saveIndex()
{
    QDir().mkpath(dataDir());
    QSaveFile f(dataDir() + u"/recordings.json"_s);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.write(QJsonDocument(m_index).toJson(QJsonDocument::Compact));
    f.commit();
}

QJsonObject Library::entry(const QString &path) const
{
    return m_index.value(path).toObject();
}

void Library::setEntry(const QString &path, const QJsonObject &e)
{
    if (e.isEmpty()) m_index.remove(path);
    else m_index.insert(path, e);
    saveIndex();
}

QString Library::peaksFile(const QString &path) const
{
    return dataDir() + u"/peaks/"_s + QString::fromLatin1(QCryptographicHash::hash(path.toUtf8(), QCryptographicHash::Sha1).toHex()) + u".peaks"_s;
}

void Library::adopt(const QString &path, qint64 duration, const QList<qint64> &markers, const QByteArray &peaks)
{
    QJsonObject e = entry(path);
    if (duration >= 0) e[u"duration"_s] = duration;
    e[u"size"_s] = QFileInfo(path).size();
    QJsonArray m;
    for (qint64 v : markers) m.append(v);
    e[u"markers"_s] = m;
    e.remove(u"transcript"_s);
    setEntry(path, e);
    QDir().mkpath(dataDir() + u"/peaks"_s);
    if (!peaks.isEmpty()) {
        QSaveFile f(peaksFile(path));
        if (f.open(QIODevice::WriteOnly)) {
            f.write(peaks);
            f.commit();
        }
    } else {
        QFile::remove(peaksFile(path));
    }
    m_peaksFailed.remove(path);
    m_probeQueue.removeAll(path);
    rescan();
    updateRecording(path);
    Q_EMIT peaksReady(path);
}

void Library::forget(const QString &path)
{
    setEntry(path, {});
    QFile::remove(peaksFile(path));
}

QList<qint64> Library::markerList(const QString &path) const
{
    QList<qint64> out;
    for (const QJsonValue v : entry(path).value(u"markers"_s).toArray()) out << v.toInteger();
    std::sort(out.begin(), out.end());
    return out;
}

QVariantList Library::markers(const QString &path) const
{
    QVariantList out;
    for (qint64 v : markerList(path)) out << v;
    return out;
}

void Library::addMarker(const QString &path, qint64 ms)
{
    QList<qint64> list = markerList(path);
    if (list.contains(ms)) return;
    list << ms;
    std::sort(list.begin(), list.end());
    QJsonObject e = entry(path);
    QJsonArray m;
    for (qint64 v : list) m.append(v);
    e[u"markers"_s] = m;
    setEntry(path, e);
    updateRecording(path);
}

void Library::removeMarker(const QString &path, int index)
{
    QList<qint64> list = markerList(path);
    if (index < 0 || index >= list.size()) return;
    list.removeAt(index);
    QJsonObject e = entry(path);
    QJsonArray m;
    for (qint64 v : list) m.append(v);
    e[u"markers"_s] = m;
    setEntry(path, e);
    updateRecording(path);
}

QString Library::transcript(const QString &path) const
{
    return entry(path).value(u"transcript"_s).toString();
}

void Library::setTranscript(const QString &path, const QString &text)
{
    QJsonObject e = entry(path);
    e[u"transcript"_s] = text;
    setEntry(path, e);
    updateRecording(path);
}

QByteArray Library::storedPeaks(const QString &path) const
{
    QFile f(peaksFile(path));
    if (f.open(QIODevice::ReadOnly)) return f.readAll();
    return {};
}

// ---- the waveform of a file that came without one: decoded by ffmpeg ----------------

QByteArray Library::peaks(const QString &path)
{
    const QByteArray stored = storedPeaks(path);
    if (!stored.isEmpty() || path.isEmpty()) return stored;
    if (!m_peaksQueue.contains(path) && !m_peaksFailed.contains(path)) {
        m_peaksQueue << path;
        computePeaksNext();
    }
    return {};
}

void Library::computePeaksNext()
{
    if (m_peaksProcess || m_peaksQueue.isEmpty()) return;
    const QString ffmpeg = QStandardPaths::findExecutable(u"ffmpeg"_s);
    if (ffmpeg.isEmpty()) {
        for (const QString &p : std::as_const(m_peaksQueue)) m_peaksFailed.insert(p);
        m_peaksQueue.clear();
        return;
    }
    const QString path = m_peaksQueue.takeFirst();
    m_peaksProcess = new QProcess(this);
    m_peaksPcm.clear();
    auto peaks = std::make_shared<QByteArray>();
    const int binBytes = Meter::kRate * Meter::kBinMs / 1000 * 2;
    connect(m_peaksProcess, &QProcess::readyReadStandardOutput, this, [this, peaks, binBytes] {
        m_peaksPcm += m_peaksProcess->readAllStandardOutput();
        int offset = 0;
        while (m_peaksPcm.size() - offset >= binBytes) {
            peaks->append(char(Meter::peakOf(reinterpret_cast<const qint16 *>(m_peaksPcm.constData() + offset), binBytes / 2)));
            offset += binBytes;
        }
        m_peaksPcm.remove(0, offset);
    });
    connect(m_peaksProcess, &QProcess::finished, this, [this, path, peaks](int code) {
        if (m_peaksPcm.size() >= 2)
            peaks->append(char(Meter::peakOf(reinterpret_cast<const qint16 *>(m_peaksPcm.constData()), m_peaksPcm.size() / 2)));
        m_peaksProcess->deleteLater();
        m_peaksProcess = nullptr;
        if (code == 0 && !peaks->isEmpty()) {
            QDir().mkpath(dataDir() + u"/peaks"_s);
            QSaveFile f(peaksFile(path));
            if (f.open(QIODevice::WriteOnly)) {
                f.write(*peaks);
                f.commit();
            }
            Q_EMIT peaksReady(path);
        } else {
            m_peaksFailed.insert(path);
        }
        computePeaksNext();
    });
    m_peaksProcess->setStandardErrorFile(QProcess::nullDevice());
    m_peaksProcess->start(ffmpeg, {u"-v"_s, u"error"_s, u"-nostdin"_s, u"-i"_s, path, u"-vn"_s, u"-ac"_s, u"1"_s, u"-ar"_s,
                                   QString::number(Meter::kRate), u"-f"_s, u"s16le"_s, u"-"_s});
}

// ---- texts --------------------------------------------------------------------------

QString Library::durationText(qint64 ms) const
{
    if (ms < 0) return u"–"_s;
    const qint64 s = ms / 1000;
    if (s >= 3600) return u"%1:%2:%3"_s.arg(s / 3600).arg((s / 60) % 60, 2, 10, u'0').arg(s % 60, 2, 10, u'0');
    return u"%1:%2"_s.arg(s / 60).arg(s % 60, 2, 10, u'0');
}

QString Library::sizeText(qint64 bytes) const
{
    return QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeSIFormat);
}

QString Library::dateText(qint64 ms) const
{
    const QDateTime t = QDateTime::fromMSecsSinceEpoch(ms);
    const QDate today = QDate::currentDate();
    const QString time = QLocale().toString(t.time(), QLocale::ShortFormat);
    if (t.date() == today) return i18nc("a recording's date; %1 the time", "Today, %1", time);
    if (t.date() == today.addDays(-1)) return i18nc("a recording's date; %1 the time", "Yesterday, %1", time);
    if (t.date().year() == today.year()) return QLocale().toString(t, u"d MMMM, "_s) + time;
    return QLocale().toString(t.date(), QLocale::LongFormat);
}

// ---- files --------------------------------------------------------------------------

QString Library::rename(const QString &path, const QString &name)
{
    const QString clean = name.trimmed();
    if (clean.isEmpty()) return i18n("The name is empty.");
    if (clean.contains(u'/') || clean == u"." || clean == u"..") return i18n("A name cannot contain “/”.");
    const QFileInfo f(path);
    const QString target = f.absolutePath() + u'/' + clean + u'.' + f.suffix();
    if (target == path) return {};
    // also in another format: the list would show the name twice
    for (const Recording &r : std::as_const(m_all))
        if (r.path != path && r.name.compare(clean, Qt::CaseInsensitive) == 0 && QFileInfo(r.path).absolutePath() == f.absolutePath())
            return i18n("A recording with this name already exists.");
    if (QFileInfo::exists(target)) return i18n("A recording with this name already exists.");
    if (!QFile::rename(path, target)) return i18n("The recording could not be renamed.");
    // what is kept moves along
    const QJsonObject e = entry(path);
    m_index.remove(path);
    if (!e.isEmpty()) m_index.insert(target, e);
    saveIndex();
    QFile::rename(peaksFile(path), peaksFile(target));
    rescan();
    Q_EMIT renamed(path, target);
    return {};
}

void Library::trash(const QString &path)
{
    KIO::CopyJob *job = KIO::trash({QUrl::fromLocalFile(path)}, KIO::HideProgressInfo);
    connect(job, &KJob::result, this, [this, path](KJob *j) {
        if (j->error()) {
            Q_EMIT failed(path, j->errorString());
            return;
        }
        forget(path);
        rescan();
        Q_EMIT trashed(path);
    });
}

void Library::showInFolder(const QString &path)
{
    m_lastRequest = u"show "_s + path;
    if (m_test) return;
    KIO::highlightInFileManager({QUrl::fromLocalFile(path)});
}

void Library::copyFile(const QString &path)
{
    auto *mime = new QMimeData;
    mime->setUrls({QUrl::fromLocalFile(path)});
    // file managers paste a copy of the file
    mime->setData(u"x-special/gnome-copied-files"_s, "copy\n" + QUrl::fromLocalFile(path).toEncoded());
    QGuiApplication::clipboard()->setMimeData(mime);
    m_lastRequest = u"copy "_s + path;
}

void Library::email(const QString &path)
{
    m_lastRequest = u"email "_s + path;
    if (m_test) return;
    auto *job = new KEMailClientLauncherJob(this);
    job->setSubject(QFileInfo(path).completeBaseName());
    job->setAttachments({QUrl::fromLocalFile(path)});
    job->start();
}

void Library::openWith(const QString &path)
{
    m_lastRequest = u"open "_s + path;
    if (m_test) return;
    auto *job = new KIO::OpenUrlJob(QUrl::fromLocalFile(path));
    job->start();
}

QString Library::saveTranscript(const QString &path)
{
    const QString text = transcript(path);
    if (text.isEmpty()) return {};
    const QFileInfo f(path);
    QString target = f.absolutePath() + u'/' + f.completeBaseName() + u".txt"_s;
    for (int n = 2; QFileInfo::exists(target); ++n) target = f.absolutePath() + u'/' + f.completeBaseName() + u" (%1).txt"_s.arg(n);
    QSaveFile out(target);
    if (!out.open(QIODevice::WriteOnly)) return {};
    out.write(text.toUtf8());
    if (!text.endsWith(u'\n')) out.write("\n");
    return out.commit() ? target : QString();
}
