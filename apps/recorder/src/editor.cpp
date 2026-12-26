/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "editor.h"
#include "async.h"
#include "library.h"
#include "meter.h"

#include <KLocalizedString>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <algorithm>
#include <cstdio>

using namespace Qt::StringLiterals;

namespace
{
QString seconds(qint64 ms)
{
    return QString::number(ms / 1000.0, 'f', 3);
}

QString findModel()
{
    const QString env = qEnvironmentVariable("REBREEZE_WHISPER_MODEL");
    if (!env.isEmpty()) return QFileInfo::exists(env) ? env : QString();
    const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation);
    const QStringList dirs{data + u"/whisper.cpp/models"_s, data + u"/whisper.cpp"_s,  data + u"/whisper-cpp/models"_s,
                           data + u"/whisper"_s,            cache + u"/whisper.cpp"_s, cache + u"/whisper"_s,
                           u"/usr/share/whisper.cpp/models"_s, u"/usr/share/whisper-cpp/models"_s, u"/usr/local/share/whisper.cpp/models"_s};
    for (const QString &d : dirs) {
        // the smaller models first: they keep up on any computer
        QFileInfoList models = QDir(d).entryInfoList({u"ggml-*.bin"_s}, QDir::Files);
        std::sort(models.begin(), models.end(), [](const QFileInfo &a, const QFileInfo &b) { return a.size() < b.size(); });
        for (const QFileInfo &m : models)
            if (m.size() > 0) return m.absoluteFilePath();
    }
    return {};
}
}

Editor::Editor(Library *library, QObject *parent)
    : QObject(parent)
    , m_library(library)
    , m_ffmpeg(QStandardPaths::findExecutable(u"ffmpeg"_s))
{
    for (const QString &name : {u"whisper-cli"_s, u"whisper-cpp"_s, u"whisper.cpp"_s}) {
        m_whisper = QStandardPaths::findExecutable(name);
        if (!m_whisper.isEmpty()) break;
    }
    if (!m_whisper.isEmpty()) m_model = findModel();
}

Editor::~Editor()
{
    cancel();
}

QString Editor::model() const
{
    return QFileInfo(m_model).fileName();
}

QString Editor::copyPath(const QString &path) const
{
    const QFileInfo f(path);
    const QString base = i18nc("file name of an edited copy of a recording", "%1 (edited)", f.completeBaseName());
    QString target = f.absolutePath() + u'/' + base + u'.' + f.suffix();
    for (int n = 2; QFileInfo::exists(target); ++n)
        target = f.absolutePath() + u'/' + i18nc("file name of an edited copy of a recording; %2 a number", "%1 (edited %2)", f.completeBaseName(), n)
            + u'.' + f.suffix();
    return target;
}

QStringList Editor::encoderArgs(const QString &suffix)
{
    const QString s = suffix.toLower();
    if (s == u"flac") return {u"-c:a"_s, u"flac"_s};
    if (s == u"wav") return {u"-c:a"_s, u"pcm_s16le"_s};
    if (s == u"mp3") return {u"-c:a"_s, u"libmp3lame"_s, u"-q:a"_s, u"2"_s};
    if (s == u"m4a" || s == u"aac") return {u"-c:a"_s, u"aac"_s, u"-b:a"_s, u"192k"_s};
    if (s == u"ogg" || s == u"opus" || s == u"oga" || s == u"webm") return {u"-c:a"_s, u"libopus"_s, u"-b:a"_s, u"128k"_s};
    return {};
}

// ---- markers and waveform ------------------------------------------------------------

QList<qint64> Editor::trimMarkers(const QList<qint64> &markers, qint64 start, qint64 end)
{
    QList<qint64> out;
    for (qint64 m : markers)
        if (m >= start && m <= end) out << m - start;
    return out;
}

QList<qint64> Editor::cutMarkers(const QList<qint64> &markers, qint64 start, qint64 end)
{
    QList<qint64> out;
    for (qint64 m : markers) {
        if (m < start) out << m;
        else if (m > end) out << m - (end - start);
    }
    return out;
}

QByteArray Editor::trimPeaks(const QByteArray &peaks, qint64 start, qint64 end)
{
    const qsizetype a = std::clamp<qsizetype>(start / Meter::kBinMs, 0, peaks.size());
    const qsizetype b = std::clamp<qsizetype>(end / Meter::kBinMs, a, peaks.size());
    return peaks.mid(a, b - a);
}

QByteArray Editor::cutPeaks(const QByteArray &peaks, qint64 start, qint64 end)
{
    const qsizetype a = std::clamp<qsizetype>(start / Meter::kBinMs, 0, peaks.size());
    const qsizetype b = std::clamp<qsizetype>(end / Meter::kBinMs, a, peaks.size());
    return peaks.left(a) + peaks.mid(b);
}

void Editor::probe(const QString &path, std::function<void(qint64)> done)
{
    Async::run(
        this, QFileInfo(m_ffmpeg).absolutePath() + u"/ffprobe"_s,
        {u"-v"_s, u"error"_s, u"-show_entries"_s, u"format=duration"_s, u"-of"_s, u"csv=p=0"_s, path},
        [done](const Async::ProcessResult &r) {
            bool ok = false;
            const double s = QString::fromUtf8(r.out).trimmed().toDouble(&ok);
            done(r.ok() && ok ? qint64(s * 1000.0 + 0.5) : -1);
        },
        10000);
}

// ---- edits ---------------------------------------------------------------------------

bool Editor::trim(const QString &path, qint64 start, qint64 end, bool overwrite)
{
    return runEdit(path, start, end, overwrite, false);
}

bool Editor::cut(const QString &path, qint64 start, qint64 end, bool overwrite)
{
    return runEdit(path, start, end, overwrite, true);
}

bool Editor::runEdit(const QString &path, qint64 start, qint64 end, bool overwrite, bool cutOut)
{
    if (busy() || !canEdit() || end <= start || start < 0) return false;
    const QFileInfo f(path);
    const QStringList encoder = encoderArgs(f.suffix());
    if (encoder.isEmpty() || !f.exists()) return false;
    const QString result = overwrite ? path : copyPath(path);
    // written beside it first: a failed edit leaves the recording as it was
    const QString temp = f.absolutePath() + u"/."_s + f.completeBaseName() + u".editing."_s + f.suffix();
    const QString filter = cutOut ? u"aselect='not(between(t,%1,%2))',asetpts=N/SR/TB"_s.arg(seconds(start), seconds(end))
                                  : u"atrim=start=%1:end=%2,asetpts=PTS-STARTPTS"_s.arg(seconds(start), seconds(end));
    QStringList args{u"-v"_s, u"error"_s, u"-nostdin"_s, u"-y"_s, u"-i"_s, path, u"-map"_s, u"0:a:0"_s, u"-map_metadata"_s, u"0"_s, u"-af"_s, filter};
    args << encoder << temp;

    const QList<qint64> markers = m_library->markerList(path);
    const QByteArray peaks = m_library->storedPeaks(path);
    m_process = new QProcess(this);
    m_task = u"edit"_s;
    m_busyPath = path;
    m_process->setProcessChannelMode(QProcess::MergedChannels);
    connect(m_process, &QProcess::finished, this, [=, this](int code, QProcess::ExitStatus status) {
        const QString output = QString::fromUtf8(m_process->readAll()).trimmed();
        if (status != QProcess::NormalExit || code != 0 || !QFileInfo::exists(temp)) {
            finish();
            QFile::remove(temp);
            Q_EMIT edited(path, {}, output.isEmpty() ? i18n("The recording could not be edited.") : output);
            return;
        }
        if (overwrite) m_library->forget(path);
        if (std::rename(QFile::encodeName(temp).constData(), QFile::encodeName(result).constData()) != 0) {
            finish();
            QFile::remove(temp);
            Q_EMIT edited(path, {}, i18n("The edited recording could not be saved."));
            return;
        }
        // the new length from ffprobe, without waiting for it in the window
        // (still busy until then)
        probe(result, [=, this](qint64 length) {
            finish();
            m_library->adopt(result, length, cutOut ? cutMarkers(markers, start, end) : trimMarkers(markers, start, end),
                             cutOut ? cutPeaks(peaks, start, end) : trimPeaks(peaks, start, end));
            Q_EMIT edited(path, result, {});
        });
    });
    m_process->start(m_ffmpeg, args);
    Q_EMIT busyChanged();
    return true;
}

bool Editor::evenOut(const QString &path, std::function<void(bool)> done)
{
    const QFileInfo f(path);
    const QStringList encoder = encoderArgs(f.suffix());
    if (busy() || !canEdit() || encoder.isEmpty()) return false;
    const QString temp = f.absolutePath() + u"/."_s + f.completeBaseName() + u".editing."_s + f.suffix();
    QStringList args{u"-v"_s, u"error"_s, u"-nostdin"_s, u"-y"_s, u"-i"_s, path, u"-map"_s, u"0:a:0"_s, u"-af"_s, u"dynaudnorm=f=250:g=15:m=12"_s};
    args << encoder << temp;
    m_process = new QProcess(this);
    m_task = u"evenOut"_s;
    m_busyPath = path;
    connect(m_process, &QProcess::finished, this, [=, this](int code, QProcess::ExitStatus status) {
        finish();
        const bool ok = status == QProcess::NormalExit && code == 0 && QFileInfo::exists(temp)
            && std::rename(QFile::encodeName(temp).constData(), QFile::encodeName(path).constData()) == 0;
        if (!ok) QFile::remove(temp);
        done(ok);
    });
    m_process->start(m_ffmpeg, args);
    Q_EMIT busyChanged();
    return true;
}

// ---- transcript ----------------------------------------------------------------------

bool Editor::transcribe(const QString &path)
{
    if (busy() || !canTranscribe()) return false;
    delete m_temp;
    m_temp = new QTemporaryDir;
    const QString wav = m_temp->filePath(u"speech.wav"_s);
    const QString out = m_temp->filePath(u"speech"_s);
    m_task = u"transcribe"_s;
    m_busyPath = path;
    // whisper.cpp reads 16 kHz mono WAV
    m_process = new QProcess(this);
    connect(m_process, &QProcess::finished, this, [=, this](int code) {
        m_process->deleteLater();
        if (code != 0) {
            m_process = nullptr;
            finish();
            Q_EMIT transcribed(path, i18n("The recording could not be read."));
            return;
        }
        m_process = new QProcess(this);
        connect(m_process, &QProcess::finished, this, [=, this](int code2) {
            QString text;
            QFile txt(out + u".txt"_s);
            if (txt.open(QIODevice::ReadOnly)) text = QString::fromUtf8(txt.readAll());
            else text = QString::fromUtf8(m_process->readAllStandardOutput());
            const QString err = QString::fromUtf8(m_process->readAllStandardError()).trimmed();
            delete m_temp;
            m_temp = nullptr;
            finish();
            // whisper writes one line per segment, each with a leading space
            QStringList lines;
            for (const QString &l : text.split(u'\n')) {
                const QString t = l.trimmed();
                if (!t.isEmpty()) lines << t;
            }
            text = lines.join(u'\n');
            if (code2 != 0 || text.isEmpty()) {
                Q_EMIT transcribed(path, code2 != 0 ? (err.isEmpty() ? i18n("The transcription failed.") : err.section(u'\n', -1))
                                                    : i18n("No speech was recognised."));
                return;
            }
            m_library->setTranscript(path, text);
            Q_EMIT transcribed(path, {});
        });
        m_process->start(m_whisper, {u"-m"_s, m_model, u"-f"_s, wav, u"-l"_s, u"auto"_s, u"-nt"_s, u"-np"_s, u"-otxt"_s, u"-of"_s, out});
        Q_EMIT busyChanged();
    });
    m_process->start(m_ffmpeg, {u"-v"_s, u"error"_s, u"-nostdin"_s, u"-y"_s, u"-i"_s, path, u"-vn"_s, u"-ac"_s, u"1"_s, u"-ar"_s, u"16000"_s,
                                u"-c:a"_s, u"pcm_s16le"_s, wav});
    Q_EMIT busyChanged();
    return true;
}

void Editor::cancel()
{
    if (!m_process) return;
    QProcess *p = m_process;
    m_process = nullptr;
    p->disconnect(this);
    p->kill();
    p->waitForFinished(1000);
    p->deleteLater();
    m_task.clear();
    m_busyPath.clear();
    delete m_temp;
    m_temp = nullptr;
    Q_EMIT busyChanged();
}

void Editor::finish()
{
    if (m_process) m_process->deleteLater();
    m_process = nullptr;
    m_task.clear();
    m_busyPath.clear();
    Q_EMIT busyChanged();
}
