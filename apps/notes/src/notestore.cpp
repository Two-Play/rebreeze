/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "notestore.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStringDecoder>
#include <QTextDocument>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
const QStringList kColors = {u"yellow"_s, u"orange"_s, u"pink"_s, u"purple"_s, u"blue"_s, u"teal"_s, u"green"_s, u"grey"_s};

QString isoNow(const QDateTime &t)
{
    // local time with its offset: readable, and exact for other programs
    QDateTime l = t.toLocalTime();
    return l.toOffsetFromUtc(l.offsetFromUtc()).toString(Qt::ISODate);
}

QDateTime readTime(const QString &s)
{
    if (s.isEmpty()) return {};
    QDateTime t = QDateTime::fromString(s, Qt::ISODate);
    if (!t.isValid()) t = QDateTime::fromString(s, Qt::ISODateWithMs);
    if (!t.isValid()) t = QDateTime::fromString(s, u"yyyy-MM-dd HH:mm:ss"_s);
    if (!t.isValid()) t = QDateTime::fromString(s, u"yyyy-MM-dd"_s);
    return t;
}

bool readBool(const QString &s, bool fallback = false)
{
    const QString v = s.trimmed().toLower();
    if (v == u"true" || v == u"yes" || v == u"1") return true;
    if (v == u"false" || v == u"no" || v == u"0") return false;
    return fallback;
}

int readInt(const QString &s, int fallback)
{
    bool ok = false;
    const int v = s.trimmed().toInt(&ok);
    return ok ? v : fallback;
}

// plain text as Markdown: each line a paragraph, the marks escaped
QString plainToMarkdown(const QString &text)
{
    QTextDocument doc;
    doc.setPlainText(text);
    return Markdown::fromDocument(&doc);
}

QString htmlToMarkdown(const QString &html)
{
    QTextDocument doc;
    doc.setHtml(html);
    return Markdown::fromDocument(&doc);
}

// ---- KNotes: mail files (Akonadi's maildir) and the old notes.ics ---------------------

QByteArray decodeQuotedPrintable(const QByteArray &in)
{
    QByteArray out;
    for (int i = 0; i < in.size(); ++i) {
        const char c = in[i];
        if (c == '=' && i + 1 < in.size() && (in[i + 1] == '\n' || in[i + 1] == '\r')) {
            i += in[i + 1] == '\r' && i + 2 < in.size() && in[i + 2] == '\n' ? 2 : 1;
        } else if (c == '=' && i + 2 < in.size()) {
            bool ok = false;
            const int v = in.mid(i + 1, 2).toInt(&ok, 16);
            if (ok) {
                out += char(v);
                i += 2;
            } else {
                out += c;
            }
        } else {
            out += c;
        }
    }
    return out;
}

QString decodeCharset(const QByteArray &bytes, const QString &charset)
{
    QStringDecoder dec(charset.isEmpty() ? "utf-8" : charset.toLatin1().constData());
    if (!dec.isValid()) dec = QStringDecoder(QStringDecoder::Utf8);
    return dec(bytes);
}

// =?utf-8?b?…?= and =?utf-8?q?…?= in a header
QString decodeHeader(const QString &value)
{
    static const QRegularExpression word(u"=\\?([^?]+)\\?([bBqQ])\\?([^?]*)\\?="_s);
    QString out;
    int last = 0;
    auto it = word.globalMatch(value);
    while (it.hasNext()) {
        const auto m = it.next();
        QString between = value.mid(last, m.capturedStart() - last);
        if (last > 0 && between.trimmed().isEmpty()) between.clear();
        out += between;
        QByteArray raw = m.captured(3).toLatin1();
        if (m.captured(2).toLower() == u"b") {
            raw = QByteArray::fromBase64(raw);
        } else {
            raw.replace('_', ' ');
            raw = decodeQuotedPrintable(raw);
        }
        out += decodeCharset(raw, m.captured(1));
        last = m.capturedEnd();
    }
    out += value.mid(last);
    return out;
}

struct KNote {
    QString title;
    QString markdown;
    QString source;
};

bool readMail(const QString &path, KNote &note)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return false;
    QByteArray all = f.readAll();
    all.replace("\r\n", "\n");
    const int split = all.indexOf("\n\n");
    const QByteArray head = split < 0 ? all : all.left(split);
    QByteArray body = split < 0 ? QByteArray() : all.mid(split + 2);
    QHash<QString, QString> headers;
    QString lastKey;
    for (const QByteArray &line : head.split('\n')) {
        if ((line.startsWith(' ') || line.startsWith('\t')) && !lastKey.isEmpty()) {
            headers[lastKey] += u' ' + QString::fromUtf8(line.trimmed());
            continue;
        }
        const int colon = line.indexOf(':');
        if (colon <= 0) continue;
        lastKey = QString::fromLatin1(line.left(colon)).trimmed().toLower();
        headers[lastKey] = QString::fromUtf8(line.mid(colon + 1)).trimmed();
    }
    const QString type = headers.value(u"content-type"_s, u"text/plain"_s);
    static const QRegularExpression charsetRe(u"charset\\s*=\\s*\"?([^\";\\s]+)"_s, QRegularExpression::CaseInsensitiveOption);
    const QString charset = charsetRe.match(type).captured(1);
    const QString encoding = headers.value(u"content-transfer-encoding"_s).toLower();
    if (encoding == u"base64") body = QByteArray::fromBase64(body);
    else if (encoding == u"quoted-printable") body = decodeQuotedPrintable(body);
    const QString text = decodeCharset(body, charset);
    note.title = decodeHeader(headers.value(u"subject"_s));
    note.markdown = type.toLower().startsWith(u"text/html") ? htmlToMarkdown(text) : plainToMarkdown(text.trimmed());
    note.source = QFileInfo(path).fileName();
    return true;
}

QString icsUnescape(QString v)
{
    QString out;
    for (int i = 0; i < v.size(); ++i) {
        if (v[i] == u'\\' && i + 1 < v.size()) {
            const QChar n = v[++i];
            out += (n == u'n' || n == u'N') ? QChar(u'\n') : n;
        } else {
            out += v[i];
        }
    }
    return out;
}

QList<KNote> readIcs(const QString &path)
{
    QList<KNote> notes;
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return notes;
    QString all = QString::fromUtf8(f.readAll());
    all.replace(u"\r\n"_s, u"\n"_s);
    // folded lines go on with a space
    all.replace(u"\n "_s, QString()).replace(u"\n\t"_s, QString());
    KNote current;
    bool inJournal = false, rich = false;
    QString uid;
    for (const QString &line : all.split(u'\n')) {
        if (line == u"BEGIN:VJOURNAL") {
            inJournal = true;
            current = {};
            rich = false;
            uid.clear();
            continue;
        }
        if (line == u"END:VJOURNAL") {
            inJournal = false;
            if (rich) current.markdown = htmlToMarkdown(current.markdown);
            else current.markdown = plainToMarkdown(current.markdown.trimmed());
            current.source = u"ics:"_s + uid;
            notes << current;
            continue;
        }
        if (!inJournal) continue;
        const int colon = line.indexOf(u':');
        if (colon <= 0) continue;
        const QString key = line.left(colon).section(u';', 0, 0).toUpper();
        const QString value = icsUnescape(line.mid(colon + 1));
        if (key == u"SUMMARY") current.title = value;
        else if (key == u"DESCRIPTION") current.markdown = value;
        else if (key == u"UID") uid = value;
        else if (key == u"X-KDE-KNOTES-RICHTEXT") rich = value.trimmed().toLower() == u"true";
    }
    return notes;
}
}

// ---- the store ------------------------------------------------------------------------

NoteStore::NoteStore(const QString &folder, QObject *parent)
    : QAbstractListModel(parent)
{
    m_folder = folder;
    if (m_folder.isEmpty()) m_folder = qEnvironmentVariable("REBREEZE_NOTES_DIR");
    if (m_folder.isEmpty()) m_folder = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/rebreeze-notes"_s;
    QDir().mkpath(m_folder);
    QDir().mkpath(trashFolder());

    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(400);
    connect(&m_saveTimer, &QTimer::timeout, this, &NoteStore::flush);
    m_scanTimer.setSingleShot(true);
    m_scanTimer.setInterval(250);
    connect(&m_scanTimer, &QTimer::timeout, this, &NoteStore::scan);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &NoteStore::scheduleScan);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &NoteStore::scheduleScan);

    loadAll();
    purgeOld();
    // once a day for a program that runs for long
    auto *daily = new QTimer(this);
    daily->setInterval(6 * 3600 * 1000);
    connect(daily, &QTimer::timeout, this, &NoteStore::purgeOld);
    daily->start();
}

NoteStore::~NoteStore()
{
    flush();
}

int NoteStore::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_notes.size());
}

QVariant NoteStore::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_notes.size()) return {};
    const Note &n = m_notes[index.row()];
    switch (role) {
    case Qt::DisplayRole:
    case TitleRole: return n.title;
    case IdRole: return n.id;
    case PreviewRole: return n.preview;
    case ProgressRole: return n.progress;
    case MarkdownRole: return n.body;
    case ColorRole: return n.color;
    case XRole: return n.x;
    case YRole: return n.y;
    case WidthRole: return n.width;
    case HeightRole: return n.height;
    case CreatedRole: return n.created.toMSecsSinceEpoch();
    case ModifiedRole: return n.modified.toMSecsSinceEpoch();
    case DeletedRole: return n.deleted.isValid() ? n.deleted.toMSecsSinceEpoch() : 0;
    case PinnedRole: return n.pinned;
    case ArchivedRole: return n.archived;
    case OpenRole: return n.open;
    case CollapsedRole: return n.collapsed;
    case AboveRole: return n.above;
    case SearchRole: return n.search;
    }
    return {};
}

QHash<int, QByteArray> NoteStore::roleNames() const
{
    return {
        {IdRole, "noteId"},         {TitleRole, "noteTitle"},         {PreviewRole, "preview"},     {ProgressRole, "progress"},
        {MarkdownRole, "markdown"}, {ColorRole, "noteColor"},     {XRole, "noteX"},             {YRole, "noteY"},
        {WidthRole, "noteWidth"},   {HeightRole, "noteHeight"},   {CreatedRole, "created"},     {ModifiedRole, "modified"},
        {DeletedRole, "deleted"},   {PinnedRole, "pinned"},       {ArchivedRole, "archived"},   {OpenRole, "open"},
        {CollapsedRole, "collapsed"}, {AboveRole, "above"},       {SearchRole, "searchText"},
    };
}

int NoteStore::activeCount() const
{
    return int(std::count_if(m_notes.begin(), m_notes.end(), [](const Note &n) { return !n.deleted.isValid() && !n.archived; }));
}

int NoteStore::trashCount() const
{
    return int(std::count_if(m_notes.begin(), m_notes.end(), [](const Note &n) { return n.deleted.isValid(); }));
}

int NoteStore::openCount() const
{
    return int(std::count_if(m_notes.begin(), m_notes.end(), [](const Note &n) { return !n.deleted.isValid() && !n.archived && n.open; }));
}

QStringList NoteStore::colors() const
{
    return kColors;
}

int NoteStore::indexOf(const QString &id) const
{
    for (int i = 0; i < m_notes.size(); ++i)
        if (m_notes[i].id == id) return i;
    return -1;
}

const Note *NoteStore::note(const QString &id) const
{
    const int i = indexOf(id);
    return i < 0 ? nullptr : &m_notes[i];
}

Note *NoteStore::find(const QString &id)
{
    const int i = indexOf(id);
    return i < 0 ? nullptr : &m_notes[i];
}

QString NoteStore::newId() const
{
    for (;;) {
        const QString id = u"note-"_s + QDateTime::currentDateTime().toString(u"yyyyMMdd-HHmmss"_s) + u'-'
            + QString::number(QRandomGenerator::global()->bounded(0x10000), 16).rightJustified(4, u'0');
        if (indexOf(id) < 0 && !QFile::exists(m_folder + u'/' + id + u".md"_s)) return id;
    }
}

// ---- reading --------------------------------------------------------------------------

void NoteStore::apply(Note &n, const Markdown::File &f)
{
    n.file = f;
    n.body = f.body;
    const QString c = f.value(u"color"_s);
    n.color = kColors.contains(c) ? c : kColors.first();
    n.x = readInt(f.value(u"x"_s), -1);
    n.y = readInt(f.value(u"y"_s), -1);
    n.width = readInt(f.value(u"width"_s), 0);
    n.height = readInt(f.value(u"height"_s), 0);
    const QDateTime fileTime = QFileInfo(n.path).lastModified();
    n.created = readTime(f.value(u"created"_s));
    if (!n.created.isValid()) n.created = QFileInfo(n.path).birthTime().isValid() ? QFileInfo(n.path).birthTime() : fileTime;
    n.modified = readTime(f.value(u"modified"_s));
    if (!n.modified.isValid()) n.modified = fileTime;
    n.deleted = readTime(f.value(u"deleted"_s));
    n.pinned = readBool(f.value(u"pinned"_s));
    n.archived = readBool(f.value(u"archived"_s));
    // a file without front matter (made elsewhere) shows on the desktop
    n.open = readBool(f.value(u"open"_s), !f.hasFrontMatter);
    n.collapsed = readBool(f.value(u"collapsed"_s));
    n.above = readBool(f.value(u"on-top"_s));
    refreshText(n);
}

void NoteStore::refreshText(Note &n)
{
    n.title = Markdown::titleOf(n.body);
    n.preview = Markdown::plainText(n.body).left(600);
    n.progress = Markdown::progress(n.body);
    n.search = (n.title + u'\n' + Markdown::plainText(n.body)).toLower();
}

bool NoteStore::readFile(const QString &path, Note &n)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return false;
    const QByteArray bytes = f.readAll();
    n.path = path;
    n.id = QFileInfo(path).completeBaseName();
    n.written = bytes;
    const QFileInfo info(path);
    n.fileTime = info.lastModified();
    n.fileSize = info.size();
    apply(n, Markdown::parse(QString::fromUtf8(bytes)));
    // a note in the trash without a date (moved there by hand): from now
    if (path.startsWith(trashFolder() + u'/') && !n.deleted.isValid()) n.deleted = QDateTime::currentDateTime();
    if (!path.startsWith(trashFolder() + u'/')) n.deleted = QDateTime();
    return true;
}

void NoteStore::loadAll()
{
    beginResetModel();
    m_notes.clear();
    for (const QString &dir : {m_folder, trashFolder()}) {
        const QStringList files = QDir(dir).entryList({u"*.md"_s}, QDir::Files, QDir::Name);
        for (const QString &name : files) {
            Note n;
            if (!readFile(dir + u'/' + name, n)) continue;
                if (indexOf(n.id) >= 0) continue;  // in both folders: the note itself wins
            m_notes.append(n);
        }
    }
    endResetModel();
    watch();
    Q_EMIT countsChanged();
}

void NoteStore::watch()
{
    QStringList paths = {m_folder, trashFolder()};
    for (const Note &n : m_notes) paths << n.path;
    const QStringList now = m_watcher.files() + m_watcher.directories();
    QStringList add;
    for (const QString &p : paths)
        if (!now.contains(p) && QFile::exists(p)) add << p;
    if (!add.isEmpty()) m_watcher.addPaths(add);
}

void NoteStore::scheduleScan()
{
    m_scanTimer.start();
}

void NoteStore::rescan()
{
    m_scanTimer.stop();
    scan();
}

// what changed in the folder: from other programs (own writes are known)
void NoteStore::scan()
{
    QHash<QString, QString> files;  // id → path
    for (const QString &dir : {trashFolder(), m_folder}) {
        for (const QString &name : QDir(dir).entryList({u"*.md"_s}, QDir::Files)) files[QFileInfo(name).completeBaseName()] = dir + u'/' + name;
    }
    bool counts = false;
    // gone
    for (int i = int(m_notes.size()) - 1; i >= 0; --i) {
        if (!files.contains(m_notes[i].id) && !m_dirty.contains(m_notes[i].id)) {
            removeRow(i);
            counts = true;
        }
    }
    for (auto it = files.cbegin(); it != files.cend(); ++it) {
        const int row = indexOf(it.key());
        if (row < 0) {
            Note n;
            if (readFile(it.value(), n)) {
                addNote(n);
                counts = true;
            }
            continue;
        }
        Note &n = m_notes[row];
        const QFileInfo info(it.value());
        if (n.path == it.value() && info.lastModified() == n.fileTime && info.size() == n.fileSize) continue;
        QFile f(it.value());
        if (!f.open(QIODevice::ReadOnly)) continue;
        const QByteArray bytes = f.readAll();
        n.fileTime = info.lastModified();
        n.fileSize = info.size();
        if (bytes == n.written && n.path == it.value()) continue;
        // changed elsewhere (or moved between the note folder and the trash)
        const QString oldBody = n.body;
        const bool wasDeleted = n.deleted.isValid();
        n.path = it.value();
        n.written = bytes;
        m_dirty.remove(n.id);
        apply(n, Markdown::parse(QString::fromUtf8(bytes)));
        if (n.path.startsWith(trashFolder() + u'/')) {
            if (!n.deleted.isValid()) n.deleted = QDateTime::currentDateTime();
        } else {
            n.deleted = QDateTime();
        }
        counts = counts || wasDeleted != n.deleted.isValid();
        const QString id = n.id;
        touch(row);
        if (oldBody != n.body) Q_EMIT bodyReplaced(id);
        Q_EMIT noteChanged(id);
    }
    watch();
    if (counts) Q_EMIT countsChanged();
}

int NoteStore::addNote(Note n)
{
    const int row = int(m_notes.size());
    beginInsertRows({}, row, row);
    m_notes.append(n);
    endInsertRows();
    Q_EMIT added(n.id);
    return row;
}

void NoteStore::removeRow(int row)
{
    beginRemoveRows({}, row, row);
    m_notes.removeAt(row);
    endRemoveRows();
}

void NoteStore::touch(int row, const QList<int> &roles)
{
    const QModelIndex i = index(row);
    Q_EMIT dataChanged(i, i, roles);
}

// ---- writing --------------------------------------------------------------------------

void NoteStore::schedule(const QString &id)
{
    m_dirty.insert(id);
    m_saveTimer.start();
}

void NoteStore::flush()
{
    m_saveTimer.stop();
    const QSet<QString> dirty = m_dirty;
    m_dirty.clear();
    for (const QString &id : dirty)
        if (Note *n = find(id)) save(*n);
    watch();
}

void NoteStore::save(Note &n)
{
    Markdown::File &f = n.file;
    f.body = n.body;
    f.setValue(u"color"_s, n.color);
    if (!(n.x == -1 && n.y == -1)) {
        f.setValue(u"x"_s, QString::number(n.x));
        f.setValue(u"y"_s, QString::number(n.y));
    } else {
        f.remove(u"x"_s);
        f.remove(u"y"_s);
    }
    if (n.width > 0 && n.height > 0) {
        f.setValue(u"width"_s, QString::number(n.width));
        f.setValue(u"height"_s, QString::number(n.height));
    }
    f.setValue(u"open"_s, n.open ? u"true"_s : u"false"_s);
    auto flag = [&](const QString &key, bool on) {
        if (on) f.setValue(key, u"true"_s);
        else f.remove(key);
    };
    flag(u"pinned"_s, n.pinned);
    flag(u"archived"_s, n.archived);
    flag(u"collapsed"_s, n.collapsed);
    flag(u"on-top"_s, n.above);
    f.setValue(u"created"_s, isoNow(n.created));
    f.setValue(u"modified"_s, isoNow(n.modified));
    if (n.deleted.isValid()) f.setValue(u"deleted"_s, isoNow(n.deleted));
    else f.remove(u"deleted"_s);
    f.hasFrontMatter = true;
    // the notes' own keys first, in one order; other programs' keys after
    static const QStringList order = {u"color"_s, u"x"_s, u"y"_s, u"width"_s, u"height"_s, u"open"_s, u"pinned"_s, u"archived"_s,
                                      u"collapsed"_s, u"on-top"_s, u"created"_s, u"modified"_s, u"deleted"_s};
    std::stable_sort(f.meta.begin(), f.meta.end(), [](const auto &a, const auto &b) {
        const qsizetype ia = order.indexOf(a.first), ib = order.indexOf(b.first);
        return (ia < 0 ? order.size() : ia) < (ib < 0 ? order.size() : ib);
    });

    const QString path = (n.deleted.isValid() ? trashFolder() : m_folder) + u'/' + n.id + u".md"_s;
    const QByteArray bytes = Markdown::write(f).toUtf8();
    if (path == n.path && bytes == n.written && QFile::exists(path)) return;
    QSaveFile out(path);
    if (!out.open(QIODevice::WriteOnly)) {
        qWarning("rebreeze-notes: cannot write %s", qPrintable(path));
        return;
    }
    out.write(bytes);
    if (!out.commit()) return;
    // moved between the folder and the trash
    if (!n.path.isEmpty() && n.path != path) QFile::remove(n.path);
    n.path = path;
    n.written = bytes;
    const QFileInfo info(path);
    n.fileTime = info.lastModified();
    n.fileSize = info.size();
}

// ---- notes ----------------------------------------------------------------------------

QString NoteStore::create(const QString &color, const QString &markdown, int x, int y)
{
    Note n;
    n.x = x;
    n.y = y;
    n.id = newId();
    n.color = kColors.contains(color) ? color : kColors.first();
    n.body = markdown;
    n.created = n.modified = QDateTime::currentDateTime();
    n.open = true;
    n.width = 280;
    n.height = 280;
    refreshText(n);
    const int row = addNote(n);
    // written at once: the file exists from the start
    save(m_notes[row]);
    watch();
    Q_EMIT countsChanged();
    return n.id;
}

QVariantMap NoteStore::get(const QString &id) const
{
    QVariantMap m;
    const int row = indexOf(id);
    if (row < 0) return m;
    const auto roles = roleNames();
    for (auto it = roles.cbegin(); it != roles.cend(); ++it) m[QString::fromLatin1(it.value())] = data(index(row), it.key());
    m[u"path"_s] = m_notes[row].path;
    return m;
}

QString NoteStore::markdown(const QString &id) const
{
    const Note *n = note(id);
    return n ? n->body : QString();
}

QString NoteStore::path(const QString &id) const
{
    const Note *n = note(id);
    return n ? n->path : QString();
}

QString NoteStore::title(const QString &id) const
{
    const Note *n = note(id);
    return n ? n->title : QString();
}

void NoteStore::setMarkdown(const QString &id, const QString &markdown)
{
    const int row = indexOf(id);
    if (row < 0 || m_notes[row].body == markdown) return;
    Note &n = m_notes[row];
    n.body = markdown;
    n.modified = QDateTime::currentDateTime();
    refreshText(n);
    touch(row, {TitleRole, PreviewRole, ProgressRole, MarkdownRole, ModifiedRole, SearchRole, Qt::DisplayRole});
    schedule(id);
}

void NoteStore::setColor(const QString &id, const QString &color)
{
    const int row = indexOf(id);
    if (row < 0 || !kColors.contains(color) || m_notes[row].color == color) return;
    m_notes[row].color = color;
    m_notes[row].modified = QDateTime::currentDateTime();
    touch(row, {ColorRole, ModifiedRole});
    schedule(id);
    Q_EMIT noteChanged(id);
}

void NoteStore::setPosition(const QString &id, int x, int y)
{
    const int row = indexOf(id);
    if (row < 0 || (m_notes[row].x == x && m_notes[row].y == y)) return;
    m_notes[row].x = x;
    m_notes[row].y = y;
    touch(row, {XRole, YRole});
    schedule(id);
}

void NoteStore::setSize(const QString &id, int width, int height)
{
    const int row = indexOf(id);
    if (row < 0 || width <= 0 || height <= 0 || (m_notes[row].width == width && m_notes[row].height == height)) return;
    m_notes[row].width = width;
    m_notes[row].height = height;
    touch(row, {WidthRole, HeightRole});
    schedule(id);
}

#define NOTE_FLAG(setter, member, role)                                                                                                     \
    void NoteStore::setter(const QString &id, bool v)                                                                                       \
    {                                                                                                                                       \
        const int row = indexOf(id);                                                                                                        \
        if (row < 0 || m_notes[row].member == v) return;                                                                                    \
        m_notes[row].member = v;                                                                                                            \
        touch(row, {role});                                                                                                                 \
        schedule(id);                                                                                                                       \
        Q_EMIT noteChanged(id);                                                                                                             \
        Q_EMIT countsChanged();                                                                                                             \
    }
NOTE_FLAG(setPinned, pinned, PinnedRole)
NOTE_FLAG(setOpen, open, OpenRole)
NOTE_FLAG(setCollapsed, collapsed, CollapsedRole)
NOTE_FLAG(setAbove, above, AboveRole)
#undef NOTE_FLAG

void NoteStore::setArchived(const QString &id, bool archived)
{
    const int row = indexOf(id);
    if (row < 0 || m_notes[row].archived == archived) return;
    m_notes[row].archived = archived;
    // an archived note leaves the desktop
    if (archived) m_notes[row].open = false;
    touch(row, {ArchivedRole, OpenRole});
    schedule(id);
    Q_EMIT noteChanged(id);
    Q_EMIT countsChanged();
}

void NoteStore::showAll()
{
    for (int row = 0; row < m_notes.size(); ++row) {
        Note &n = m_notes[row];
        if (n.deleted.isValid() || n.archived || n.open) continue;
        n.open = true;
        touch(row, {OpenRole});
        schedule(n.id);
    }
    Q_EMIT countsChanged();
}

void NoteStore::hideAll()
{
    for (int row = 0; row < m_notes.size(); ++row) {
        Note &n = m_notes[row];
        if (!n.open) continue;
        n.open = false;
        touch(row, {OpenRole});
        schedule(n.id);
    }
    Q_EMIT countsChanged();
}

// ---- recently deleted -----------------------------------------------------------------

void NoteStore::remove(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0 || m_notes[row].deleted.isValid()) return;
    Note &n = m_notes[row];
    n.deleted = QDateTime::currentDateTime();
    n.open = false;
    save(n);
    touch(row, {DeletedRole, OpenRole});
    watch();
    Q_EMIT noteChanged(id);
    Q_EMIT countsChanged();
}

void NoteStore::restore(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0 || !m_notes[row].deleted.isValid()) return;
    Note &n = m_notes[row];
    n.deleted = QDateTime();
    n.open = !n.archived;
    save(n);
    touch(row, {DeletedRole, OpenRole});
    watch();
    Q_EMIT noteChanged(id);
    Q_EMIT countsChanged();
}

void NoteStore::purge(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    const Note n = m_notes[row];
    m_dirty.remove(id);
    QFile::remove(n.path);
    // its pictures, unless another note shows them too
    QStringList others;
    for (const Note &o : std::as_const(m_notes))
        if (o.id != id) others << Markdown::images(o.body);
    for (const QString &img : Markdown::images(n.body)) {
        if (others.contains(img) || img.contains(u"..")) continue;
        if (img.startsWith(u"images/"_s)) QFile::remove(m_folder + u'/' + img);
    }
    removeRow(row);
    Q_EMIT countsChanged();
}

void NoteStore::emptyTrash()
{
    QStringList ids;
    for (const Note &n : std::as_const(m_notes))
        if (n.deleted.isValid()) ids << n.id;
    for (const QString &id : ids) purge(id);
}

int NoteStore::purgeOld()
{
    const QDateTime limit = QDateTime::currentDateTime().addDays(-TrashDays);
    QStringList ids;
    for (const Note &n : std::as_const(m_notes))
        if (n.deleted.isValid() && n.deleted < limit) ids << n.id;
    for (const QString &id : ids) purge(id);
    return int(ids.size());
}

int NoteStore::daysLeft(const QString &id) const
{
    const Note *n = note(id);
    if (!n || !n->deleted.isValid()) return -1;
    return std::max<qint64>(0, TrashDays - n->deleted.daysTo(QDateTime::currentDateTime()));
}

// ---- pictures -------------------------------------------------------------------------

QString NoteStore::saveImage(const QString &id, const QImage &image)
{
    if (image.isNull()) return {};
    QDir().mkpath(m_folder + u"/images"_s);
    QString name;
    do {
        name = u"images/"_s + id + u'-' + QString::number(QRandomGenerator::global()->generate(), 16) + u".png"_s;
    } while (QFile::exists(m_folder + u'/' + name));
    if (!image.save(m_folder + u'/' + name, "PNG")) return {};
    return name;
}

QString NoteStore::imagePath(const QString &name) const
{
    if (QDir::isAbsolutePath(name)) return name;
    if (name.startsWith(u"file:"_s)) return QUrl(name).toLocalFile();
    return QDir::cleanPath(m_folder + u'/' + name);
}

// ---- export and import ----------------------------------------------------------------

bool NoteStore::exportNote(const QString &id, const QUrl &url)
{
    const Note *n = note(id);
    const QString target = url.isLocalFile() ? url.toLocalFile() : url.toString();
    if (!n || target.isEmpty()) return false;
    QString body = n->body;
    // the pictures in a folder beside the file, the links pointing there
    const QStringList imgs = Markdown::images(body);
    if (!imgs.isEmpty()) {
        const QFileInfo info(target);
        const QString dirName = info.completeBaseName() + u"-images"_s;
        const QString dir = info.absolutePath() + u'/' + dirName;
        QDir().mkpath(dir);
        for (const QString &img : imgs) {
            const QString src = imagePath(img);
            if (!QFile::exists(src)) continue;
            const QString name = QFileInfo(src).fileName();
            QFile::remove(dir + u'/' + name);
            QFile::copy(src, dir + u'/' + name);
            body.replace(u"](" + img + u')', u"](" + dirName + u'/' + name + u')');
            body.replace(u"](<" + img + u">)", u"](<" + dirName + u'/' + name + u">)");
        }
    }
    QSaveFile f(target);
    if (!f.open(QIODevice::WriteOnly)) return false;
    // the front matter too: imported again, the note keeps its colour
    Markdown::File out;
    out.meta = {{u"color"_s, n->color}, {u"created"_s, isoNow(n->created)}, {u"modified"_s, isoNow(n->modified)}};
    out.body = body;
    f.write(Markdown::write(out).toUtf8());
    return f.commit();
}

QString NoteStore::importMarkdown(const QString &body, const QString &baseDir, const QString &color, const QList<QPair<QString, QString>> &extra)
{
    const QString id = create(color);
    QString text = body;
    // pictures beside the file come along into the note folder
    if (!baseDir.isEmpty()) {
        for (const QString &img : Markdown::images(text)) {
            if (img.contains(u"://"_s) && !img.startsWith(u"file:"_s)) continue;
            const QString src = img.startsWith(u"file:"_s) ? QUrl(img).toLocalFile() : QDir::isAbsolutePath(img) ? img : QDir::cleanPath(baseDir + u'/' + QUrl::fromPercentEncoding(img.toUtf8()));
            const QImage image(src);
            if (image.isNull()) continue;
            const QString name = saveImage(id, image);
            text.replace(u"](" + img + u')', u"](" + name + u')');
            text.replace(u"](<" + img + u">)", u"](" + name + u')');
        }
    }
    Note *n = find(id);
    n->body = text;
    for (const auto &kv : extra) n->file.setValue(kv.first, kv.second);
    refreshText(*n);
    touch(indexOf(id));
    save(*n);
    return id;
}

QString NoteStore::importFile(const QUrl &url)
{
    const QString path = url.isLocalFile() ? url.toLocalFile() : url.toString();
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QString text = QString::fromUtf8(f.readAll());
    const Markdown::File file = Markdown::parse(text);
    QString body = file.body;
    const QString suffix = QFileInfo(path).suffix().toLower();
    if (suffix == u"txt") body = plainToMarkdown(text);
    else if (suffix == u"html" || suffix == u"htm") body = htmlToMarkdown(text);
    // a note without a title line gets the file's name
    if (Markdown::titleOf(body).isEmpty()) body = QFileInfo(path).completeBaseName() + u"\n\n"_s + body;
    return importMarkdown(body, QFileInfo(path).absolutePath(), file.value(u"color"_s), {});
}

QStringList NoteStore::knotesFiles() const
{
    QStringList out;
    const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    // Akonadi's notes resource: a mail folder per resource
    QDirIterator it(data + u"/notes"_s, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString p = it.next();
        const QString parent = QFileInfo(p).dir().dirName();
        if (parent == u"cur" || parent == u"new") out << p;
    }
    // KNotes before Akonadi
    for (const QString &ics : {data + u"/knotes/notes.ics"_s, QDir::homePath() + u"/.kde/share/apps/knotes/notes.ics"_s,
                               QDir::homePath() + u"/.kde4/share/apps/knotes/notes.ics"_s})
        if (QFile::exists(ics)) out << ics;
    return out;
}

bool NoteStore::knotesAvailable() const
{
    return !knotesFiles().isEmpty();
}

int NoteStore::importKNotes()
{
    QSet<QString> seen;
    for (const Note &n : std::as_const(m_notes)) {
        const QString s = n.file.value(u"knotes"_s);
        if (!s.isEmpty()) seen.insert(s);
    }
    QList<KNote> found;
    for (const QString &p : knotesFiles()) {
        if (p.endsWith(u".ics"_s)) {
            found << readIcs(p);
        } else {
            KNote k;
            if (readMail(p, k)) found << k;
        }
    }
    int count = 0;
    for (const KNote &k : std::as_const(found)) {
        if (k.source.isEmpty() || seen.contains(k.source)) continue;
        seen.insert(k.source);
        QString body = k.markdown;
        // the title on the first line, unless the text starts with it
        if (!k.title.trimmed().isEmpty() && Markdown::titleOf(body) != k.title.trimmed())
            body = plainToMarkdown(k.title.trimmed()) + (body.isEmpty() ? QString() : u"\n"_s + body);
        const QString id = importMarkdown(body, QString(), QString(), {{u"knotes"_s, k.source}});
        setOpen(id, false);
        ++count;
    }
    flush();
    return count;
}

// ---- the views ------------------------------------------------------------------------

NoteFilter::NoteFilter(QObject *parent)
    : QSortFilterProxyModel(parent)
{
    setDynamicSortFilter(true);
    connect(this, &QAbstractItemModel::rowsInserted, this, &NoteFilter::countChanged);
    connect(this, &QAbstractItemModel::rowsRemoved, this, &NoteFilter::countChanged);
    connect(this, &QAbstractItemModel::modelReset, this, &NoteFilter::countChanged);
    connect(this, &QAbstractItemModel::layoutChanged, this, &NoteFilter::countChanged);
}

void NoteFilter::setStore(QObject *store)
{
    auto *model = qobject_cast<QAbstractItemModel *>(store);
    if (model == sourceModel()) return;
    setSourceModel(model);
    refilter();
    Q_EMIT storeChanged();
}

void NoteFilter::refilter()
{
    // the desktop's windows keep their order: no sorting there
    if (m_mode == u"desktop") sort(-1);
    else sort(0);
    invalidate();
    Q_EMIT countChanged();
}

void NoteFilter::setMode(const QString &mode)
{
    if (m_mode == mode) return;
    m_mode = mode;
    refilter();
    Q_EMIT modeChanged();
}

void NoteFilter::setSearch(const QString &search)
{
    if (m_search == search) return;
    m_search = search;
    refilter();
    Q_EMIT searchChanged();
}

void NoteFilter::setColor(const QString &color)
{
    if (m_color == color) return;
    m_color = color;
    refilter();
    Q_EMIT colorChanged();
}

bool NoteFilter::filterAcceptsRow(int row, const QModelIndex &parent) const
{
    const QModelIndex i = sourceModel()->index(row, 0, parent);
    const bool deleted = i.data(NoteStore::DeletedRole).toLongLong() > 0;
    const bool archived = i.data(NoteStore::ArchivedRole).toBool();
    if (m_mode == u"desktop") return !deleted && !archived && i.data(NoteStore::OpenRole).toBool();
    if (m_mode == u"trash") {
        if (!deleted) return false;
    } else if (deleted || archived != (m_mode == u"archive")) {
        return false;
    }
    if (!m_color.isEmpty() && i.data(NoteStore::ColorRole).toString() != m_color) return false;
    if (!m_search.trimmed().isEmpty()) {
        const QString text = i.data(NoteStore::SearchRole).toString();
        // every word somewhere in the note
        for (const QString &w : m_search.toLower().split(u' ', Qt::SkipEmptyParts))
            if (!text.contains(w)) return false;
    }
    return true;
}

bool NoteFilter::lessThan(const QModelIndex &a, const QModelIndex &b) const
{
    if (m_mode == u"trash") return a.data(NoteStore::DeletedRole).toLongLong() > b.data(NoteStore::DeletedRole).toLongLong();
    const bool pa = a.data(NoteStore::PinnedRole).toBool(), pb = b.data(NoteStore::PinnedRole).toBool();
    if (pa != pb) return pa;
    return a.data(NoteStore::ModifiedRole).toLongLong() > b.data(NoteStore::ModifiedRole).toLongLong();
}

QString NoteFilter::idAt(int row) const
{
    return index(row, 0).data(NoteStore::IdRole).toString();
}

QStringList NoteFilter::ids() const
{
    QStringList out;
    for (int r = 0; r < rowCount(); ++r) out << idAt(r);
    return out;
}
