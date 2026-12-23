/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "findinfiles.h"
#include "document.h"
#include "editorview.h"
#include "textcodec.h"

#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QMetaObject>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace
{
constexpr int kMaxRows = 20000;
constexpr int kPreview = 160;
}

FindInFiles::FindInFiles(QObject *parent)
    : QAbstractListModel(parent)
{
}

FindInFiles::~FindInFiles()
{
    cancel();
    if (m_thread) {
        m_thread->wait();
        delete m_thread;
    }
}

int FindInFiles::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant FindInFiles::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size()) return {};
    const Row &r = m_rows[index.row()];
    switch (role) {
    case FilePathRole: return r.path;
    case RelativePathRole: return QDir(m_folder).relativeFilePath(r.path);
    case LineRole: return r.line;
    case ColumnRole: return r.column;
    case LengthRole: return r.length;
    case PreviewRole:
    case Qt::DisplayRole: return r.preview;
    case PreviewStartRole: return r.previewStart;
    }
    return {};
}

QHash<int, QByteArray> FindInFiles::roleNames() const
{
    return {{FilePathRole, "filePath"}, {RelativePathRole, "relativePath"}, {LineRole, "line"}, {ColumnRole, "column"},
            {LengthRole, "length"}, {PreviewRole, "preview"}, {PreviewStartRole, "previewStart"}};
}

QVariantMap FindInFiles::get(int row) const
{
    if (row < 0 || row >= m_rows.size()) return {};
    const Row &r = m_rows[row];
    return {{u"filePath"_s, r.path}, {u"line"_s, r.line}, {u"column"_s, r.column}, {u"length"_s, r.length}, {u"preview"_s, r.preview}};
}

void FindInFiles::clear()
{
    cancel();
    beginResetModel();
    m_rows.clear();
    m_files.clear();
    endResetModel();
    m_fileCount = m_searched = 0;
    m_truncated = false;
    m_error.clear();
    Q_EMIT stateChanged();
}

void FindInFiles::cancel()
{
    if (m_cancel) *m_cancel = true;
    if (m_running) {
        m_running = false;
        ++m_generation;
        Q_EMIT stateChanged();
    }
}

bool FindInFiles::wait(int msecs)
{
    QElapsedTimer t;
    t.start();
    while (m_running && t.elapsed() < msecs) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return !m_running;
}

void FindInFiles::start(const QString &folder, const QString &pattern, int flags, const QString &filters)
{
    clear();
    m_folder = QDir(folder).absolutePath();
    m_pattern = pattern;
    QString err;
    const QRegularExpression re = EditorView::makeExpression(pattern, flags, &err);
    if (pattern.isEmpty() || !re.isValid() || !QFileInfo(m_folder).isDir()) {
        m_error = !QFileInfo(m_folder).isDir() ? u"folder"_s : err;
        Q_EMIT stateChanged();
        Q_EMIT finished();
        return;
    }
    QStringList nameFilters;
    for (const QString &f : filters.split(QRegularExpression(u"[\\s;,]+"_s), Qt::SkipEmptyParts)) nameFilters << f;

    if (m_thread) {
        m_thread->wait();
        delete m_thread;
        m_thread = nullptr;
    }
    m_cancel = std::make_shared<std::atomic<bool>>(false);
    auto cancelled = m_cancel;
    const int generation = ++m_generation;
    m_running = true;
    Q_EMIT stateChanged();
    QPointer<FindInFiles> self(this);
    const QString root = m_folder;

    m_thread = QThread::create([self, cancelled, generation, root, re, nameFilters] {
        QList<Row> batch;
        int searched = 0;
        int total = 0;
        bool truncated = false;
        QElapsedTimer flush;
        flush.start();
        auto send = [&](bool last) {
            const QList<Row> rows = std::move(batch);
            batch.clear();
            const int s = searched;
            QMetaObject::invokeMethod(
                self.data(),
                [self, rows, s, generation, last, truncated] {
                    if (!self || self->m_generation != generation) return;
                    self->addRows(rows, s);
                    if (last) self->done(s, truncated);
                },
                Qt::QueuedConnection);
        };
        // without QDir::Hidden the iterator leaves hidden folders (.git) out
        QDirIterator it(root, nameFilters, QDir::Files | QDir::NoSymLinks | QDir::Readable, QDirIterator::Subdirectories);
        while (it.hasNext() && !*cancelled) {
            const QString path = it.next();
            const QFileInfo info = it.fileInfo();
            if (info.size() > Document::openLimit) continue;
            QFile f(path);
            if (!f.open(QIODevice::ReadOnly)) continue;
            // the start tells binary files: no need to read a large one whole
            QByteArray bytes = f.read(65536);
            ++searched;
            if (TextCodec::decode(bytes).binary) continue;
            while (!f.atEnd() && !*cancelled) bytes += f.read(4 * 1024 * 1024);
            if (*cancelled) break;
            const TextCodec::Decoded d = TextCodec::decode(bytes);
            if (d.binary) continue;
            // line by line: the line numbers come for free
            int lineNo = 0;
            qsizetype pos = 0;
            const QString &text = d.text;
            while (pos <= text.size() && !*cancelled) {
                qsizetype end = text.indexOf(u'\n', pos);
                if (end < 0) end = text.size();
                ++lineNo;
                const QStringView line = QStringView(text).mid(pos, end - pos);
                auto m = re.globalMatchView(line);
                while (m.hasNext()) {
                    const QRegularExpressionMatch match = m.next();
                    if (match.capturedLength() == 0) continue;
                    Row r;
                    r.path = path;
                    r.line = lineNo;
                    r.column = int(match.capturedStart()) + 1;
                    r.length = int(match.capturedLength());
                    // the line around the match, without its indentation
                    int lead = 0;
                    while (lead < line.size() && line[lead].isSpace()) ++lead;
                    int from = std::max<int>(lead, int(match.capturedStart()) - kPreview / 3);
                    r.preview = line.mid(from, kPreview).toString();
                    r.previewStart = int(match.capturedStart()) - from;
                    if (from > lead) {
                        r.preview.prepend(u'…');
                        ++r.previewStart;
                    }
                    batch.append(r);
                    if (++total >= kMaxRows) {
                        truncated = true;
                        break;
                    }
                }
                if (truncated) break;
                pos = end + 1;
            }
            if (truncated) break;
            if (flush.elapsed() > 120) {
                send(false);
                flush.restart();
            }
        }
        send(true);
    });
    m_thread->start();
}

void FindInFiles::addRows(const QList<Row> &rows, int searched)
{
    m_searched = searched;
    if (!rows.isEmpty()) {
        beginInsertRows(QModelIndex(), int(m_rows.size()), int(m_rows.size() + rows.size() - 1));
        m_rows += rows;
        endInsertRows();
        for (const Row &r : rows) m_files.insert(r.path);
        m_fileCount = int(m_files.size());
    }
    Q_EMIT stateChanged();
}

void FindInFiles::done(int searched, bool truncated)
{
    m_searched = searched;
    m_truncated = truncated;
    m_running = false;
    Q_EMIT stateChanged();
    Q_EMIT finished();
}
