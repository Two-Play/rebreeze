/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "markdown.h"

#include <QRegularExpression>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QTextList>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace Markdown
{

// ---- front matter -------------------------------------------------------------------

static QString unquote(QString v)
{
    v = v.trimmed();
    if (v.size() >= 2 && ((v.startsWith(u'"') && v.endsWith(u'"')) || (v.startsWith(u'\'') && v.endsWith(u'\''))))
        return v.mid(1, v.size() - 2);
    return v;
}

QString File::value(const QString &key, const QString &fallback) const
{
    for (const auto &kv : meta)
        if (kv.first == key) return unquote(kv.second);
    return fallback;
}

void File::setValue(const QString &key, const QString &value)
{
    for (auto &kv : meta) {
        if (kv.first == key) {
            kv.second = value;
            return;
        }
    }
    meta.append({key, value});
}

void File::remove(const QString &key)
{
    meta.erase(std::remove_if(meta.begin(), meta.end(), [&](const auto &kv) { return kv.first == key; }), meta.end());
}

File parse(const QString &input)
{
    File f;
    QString text = input;
    text.replace(u"\r\n"_s, u"\n"_s);
    if (text.startsWith(QChar(0xfeff))) text.remove(0, 1);
    if (!text.startsWith(u"---\n"_s)) {
        f.body = text;
        return f;
    }
    // the block ends at a line of "---" (or YAML's "...")
    int pos = 4;
    QList<QPair<QString, QString>> meta;
    while (pos <= text.size()) {
        int end = text.indexOf(u'\n', pos);
        if (end < 0) end = text.size();
        const QString line = text.mid(pos, end - pos);
        if (line.trimmed() == u"---" || line.trimmed() == u"...") {
            f.meta = meta;
            f.hasFrontMatter = true;
            f.body = end < text.size() ? text.mid(end + 1) : QString();
            return f;
        }
        const int colon = line.indexOf(u':');
        if (colon > 0 && !line.startsWith(u' ') && !line.startsWith(u'#')) meta.append({line.left(colon).trimmed(), line.mid(colon + 1).trimmed()});
        pos = end + 1;
    }
    // no end: not a front matter after all
    f.body = text;
    return f;
}

QString write(const File &file)
{
    QString out = u"---\n"_s;
    for (const auto &kv : file.meta) out += kv.first + u": "_s + kv.second + u'\n';
    out += u"---\n"_s;
    out += file.body;
    if (!out.endsWith(u'\n')) out += u'\n';
    return out;
}

// ---- document to Markdown -----------------------------------------------------------

namespace
{
enum Kind { Link, Bold, Italic, Strike, Underline, Code };

struct Mark {
    Kind kind;
    QString param;  // the link's address
    QString open;
    QString close;
    bool operator==(const Mark &o) const { return kind == o.kind && param == o.param; }
};

bool isMono(const QTextCharFormat &f)
{
    return f.fontFixedPitch() || f.fontFamilies().toStringList().contains(u"monospace"_s);
}

// headings are bold by themselves
QList<Mark> marksOf(const QTextCharFormat &f, bool heading)
{
    QList<Mark> m;
    if (f.isAnchor() && !f.anchorHref().isEmpty()) m.append({Link, f.anchorHref(), {}, {}});
    if (f.fontWeight() >= QFont::DemiBold && !heading) m.append({Bold, {}, {}, {}});
    if (f.fontItalic()) m.append({Italic, {}, {}, {}});
    if (f.fontStrikeOut()) m.append({Strike, {}, {}, {}});
    // links are underlined by themselves
    if (f.fontUnderline() && !(f.isAnchor() && !f.anchorHref().isEmpty())) m.append({Underline, {}, {}, {}});
    if (isMono(f)) m.append({Code, {}, {}, {}});
    return m;
}

QString linkTarget(QString href)
{
    if (href.contains(u' ') || href.contains(u'(') || href.contains(u')') || href.contains(u'<') || href.contains(u'>')) {
        href.replace(u'<', u"%3C"_s).replace(u'>', u"%3E"_s);
        return u'<' + href + u'>';
    }
    return href;
}

bool isWordChar(QChar c)
{
    return c.isLetterOrNumber();
}

// text with the characters escaped that Markdown would read as marks
QString escape(const QString &s, bool lineStart)
{
    static const QRegularExpression entity(u"^&(#?[A-Za-z0-9]+);"_s);
    QString out;
    out.reserve(s.size() + 8);
    for (int i = 0; i < s.size(); ++i) {
        const QChar c = s[i];
        const QChar prev = i > 0 ? s[i - 1] : QChar();
        const QChar next = i + 1 < s.size() ? s[i + 1] : QChar();
        bool esc = false;
        switch (c.unicode()) {
        case '\\': case '*': case '`': case '[': case ']': case '<': case '~': case '|':
            esc = true;
            break;
        case '_':
            esc = !(isWordChar(prev) && isWordChar(next));
            break;
        case '&':
            esc = entity.match(QStringView(s).mid(i)).hasMatch();
            break;
        case '#': case '>': case '-': case '+': case '=':
            esc = lineStart && i == 0;
            break;
        case '!':
            esc = next == u'[';
            break;
        default:
            break;
        }
        // "1." at the start of a line would start a numbered list
        if (lineStart && i > 0 && (c == u'.' || c == u')')) {
            bool digits = true;
            for (int j = 0; j < i; ++j) digits = digits && s[j].isDigit();
            esc = digits;
        }
        if (esc) out += u'\\';
        out += c;
    }
    return out;
}

QString codeSpan(const QString &s)
{
    if (!s.contains(u'`')) return u'`' + s + u'`';
    return u"`` "_s + s + u" ``"_s;
}

struct InlineWriter {
    QString out;
    QList<Mark> stack;
    QString pending;  // whitespace not yet written: it goes outside the marks
    QString indent;   // for the line after a line break
    bool lineStart = true;

    void writeRaw(const QString &s)
    {
        out += s;
        if (!s.isEmpty()) lineStart = false;
    }
    void flushPending()
    {
        out += pending;
        pending.clear();
    }
    void closeTo(int keep)
    {
        while (stack.size() > keep) {
            const Mark m = stack.takeLast();
            out += m.close;
        }
    }
    void open(Mark m)
    {
        const QChar last = out.isEmpty() ? QChar() : out.back();
        switch (m.kind) {
        case Link:
            m.open = u"["_s;
            m.close = u"]("_s + linkTarget(m.param) + u")"_s;
            break;
        case Bold:
            m.open = m.close = last == u'*' ? u"__"_s : u"**"_s;
            break;
        case Italic:
            m.open = m.close = last == u'*' ? u"_"_s : u"*"_s;
            break;
        case Strike:
            m.open = m.close = u"~~"_s;
            break;
        case Underline:
            m.open = u"<u>"_s;
            m.close = u"</u>"_s;
            break;
        case Code:
            m.open = m.close = QString();
            break;
        }
        out += m.open;
        stack.append(m);
    }
    // the marks wanted for this piece, in the order that keeps the ones
    // that last longest outside
    void apply(QList<Mark> wanted)
    {
        int keep = 0;
        while (keep < stack.size() && wanted.contains(stack[keep])) ++keep;
        if (keep < stack.size()) {
            closeTo(keep);
        }
        flushPending();
        for (const Mark &m : wanted)
            if (!stack.contains(m)) open(m);
    }
    void text(const QString &s, const QList<Mark> &wanted, bool code)
    {
        // whitespace at the edges stays outside the marks
        int a = 0, b = s.size();
        while (a < b && s[a].isSpace() && s[a] != QChar::Nbsp) ++a;
        while (b > a && s[b - 1].isSpace() && s[b - 1] != QChar::Nbsp) --b;
        if (a == b) {
            pending += s;
            return;
        }
        const QString lead = s.left(a), core = s.mid(a, b - a), trail = s.mid(b);
        if (!lead.isEmpty()) {
            // before the marks change, unless they stay the same
            bool same = stack.size() == wanted.size();
            for (int i = 0; same && i < stack.size(); ++i) same = wanted.contains(stack[i]);
            if (!same) {
                int keep = 0;
                while (keep < stack.size() && wanted.contains(stack[keep])) ++keep;
                closeTo(keep);
            }
            pending += lead;
        }
        apply(wanted);
        if (code) {
            out += codeSpan(core);
        } else {
            out += escape(core, lineStart);
        }
        lineStart = false;
        pending = trail;
    }
    void image(const QString &name, const QList<Mark> &wanted)
    {
        apply(wanted);
        // a picture needs a text: without one Qt does not read it back
        out += u"![picture]("_s + linkTarget(name) + u")"_s;
        lineStart = false;
    }
    void lineBreak()
    {
        pending.clear();
        closeTo(0);
        out += u"\\\n"_s + indent;
        lineStart = true;
    }
    QString finish()
    {
        pending.clear();
        closeTo(0);
        return out;
    }
};

QString blockInline(const QTextBlock &block, const QString &indent)
{
    const bool heading = block.blockFormat().headingLevel() > 0;
    InlineWriter w;
    w.indent = indent;
    // the pieces first: the order of the marks looks ahead
    struct Piece {
        QString text;
        QTextCharFormat format;
    };
    QList<Piece> pieces;
    for (auto it = block.begin(); !it.atEnd(); ++it) {
        const QTextFragment f = it.fragment();
        if (f.isValid()) pieces.append({f.text(), f.charFormat()});
    }
    for (int i = 0; i < pieces.size(); ++i) {
        const Piece &p = pieces[i];
        QList<Mark> wanted = marksOf(p.format, heading);
        const bool code = std::any_of(wanted.begin(), wanted.end(), [](const Mark &m) { return m.kind == Code; });
        // longest-lasting marks outermost (links always outside)
        auto lasts = [&](const Mark &m) {
            if (m.kind == Link) return 100000;
            if (m.kind == Code) return -1;
            if (w.stack.contains(m)) return 50000 - int(w.stack.indexOf(m));
            int n = 1;
            for (int j = i + 1; j < pieces.size(); ++j) {
                if (!marksOf(pieces[j].format, heading).contains(m)) break;
                ++n;
            }
            return n;
        };
        std::stable_sort(wanted.begin(), wanted.end(), [&](const Mark &a, const Mark &b) { return lasts(a) > lasts(b); });
        if (p.format.isImageFormat()) {
            w.image(p.format.toImageFormat().name(), wanted);
            continue;
        }
        // line breaks inside the paragraph (Shift+Return)
        const QStringList lines = QString(p.text).replace(QChar(QChar::ParagraphSeparator), QChar(QChar::LineSeparator)).split(QChar(QChar::LineSeparator));
        for (int l = 0; l < lines.size(); ++l) {
            if (l > 0) w.lineBreak();
            QString t = lines[l];
            t.remove(QChar(QChar::ObjectReplacementCharacter));
            if (!t.isEmpty()) w.text(t, wanted, code);
        }
    }
    return w.finish();
}

bool isOrdered(QTextListFormat::Style s)
{
    return s == QTextListFormat::ListDecimal || s == QTextListFormat::ListLowerAlpha || s == QTextListFormat::ListUpperAlpha
        || s == QTextListFormat::ListLowerRoman || s == QTextListFormat::ListUpperRoman;
}

bool blank(const QString &s)
{
    for (QChar c : s)
        if (!c.isSpace() && c != QChar::Nbsp && c != QChar(QChar::ObjectReplacementCharacter)) return false;
    return true;
}
}

QString fromDocument(const QTextDocument *doc)
{
    QString out;
    // the width of the list marks per level, for nested items
    QList<int> widths;
    bool prevList = false;
    bool first = true;
    for (QTextBlock b = doc->begin(); b.isValid(); b = b.next()) {
        const QTextList *list = b.textList();
        const QTextBlockFormat bf = b.blockFormat();
        const bool hasImage = b.text().contains(QChar(QChar::ObjectReplacementCharacter));
        if (!first) out += list && prevList ? u"\n"_s : u"\n\n"_s;
        first = false;
        if (list) {
            const int level = std::max(0, list->format().indent() - 1);
            while (widths.size() <= level) widths.append(2);
            QString indent;
            for (int l = 0; l < level; ++l) indent += QString(widths[l], u' ');
            QString mark = isOrdered(list->format().style()) ? QString::number(list->itemNumber(b) + 1) + u". "_s : u"- "_s;
            widths[level] = mark.size();
            widths.resize(level + 1);
            if (bf.marker() == QTextBlockFormat::MarkerType::Checked) mark += u"[x] "_s;
            else if (bf.marker() == QTextBlockFormat::MarkerType::Unchecked) mark += u"[ ] "_s;
            QString content = blockInline(b, indent + QString(widths[level], u' '));
            if (blank(content) && !hasImage) content = u"&nbsp;"_s;
            out += indent + mark + content;
            prevList = true;
            continue;
        }
        widths.clear();
        prevList = false;
        QString content = blockInline(b, QString());
        if (blank(b.text()) && !hasImage) {
            content = u"&nbsp;"_s;
        } else if (bf.headingLevel() > 0) {
            content = QString(bf.headingLevel(), u'#') + u' ' + content;
        } else if (bf.marker() != QTextBlockFormat::MarkerType::NoMarker) {
            // a check mark without a list (pasted)
            content = (bf.marker() == QTextBlockFormat::MarkerType::Checked ? u"- [x] "_s : u"- [ ] "_s) + content;
        }
        out += content;
    }
    // trailing empty lines of the note are not kept
    while (out.endsWith(u"\n\n&nbsp;"_s)) out.chop(8);
    if (out == u"&nbsp;"_s) out.clear();
    return out.isEmpty() ? out : out + u'\n';
}

// ---- Markdown to document -----------------------------------------------------------

namespace
{
// Qt reads "- [ ] &nbsp;" as the end of the list: the character itself
// keeps the item
QString forReading(const QString &markdown)
{
    static const QRegularExpression emptyItem(u"^(\\s*(?:[-*+]|\\d+[.)])\\s+(?:\\[[ xX]\\]\\s+)?)&nbsp;[ \\t]*$"_s,
                                              QRegularExpression::MultilineOption);
    QString md = markdown;
    md.replace(emptyItem, u"\\1"_s + QChar(QChar::Nbsp));
    return md;
}

// Qt gives a paragraph after a check list the list's last marker
QTextBlockFormat::MarkerType markerOf(const QTextBlock &b)
{
    return b.textList() ? b.blockFormat().marker() : QTextBlockFormat::MarkerType::NoMarker;
}

}

void toDocument(QTextDocument *doc, const QString &markdown)
{
    doc->setMarkdown(forReading(markdown), QTextDocument::MarkdownDialectGitHub);
    QTextCursor c(doc);
    c.beginEditBlock();
    for (QTextBlock b = doc->begin(); b.isValid(); b = b.next()) {
        QTextBlockFormat bf = b.blockFormat();
        bf.setTopMargin(0);
        bf.setBottomMargin(0);
        if (!b.textList()) bf.setMarker(QTextBlockFormat::MarkerType::NoMarker);
        QTextCursor bc(b);
        bc.setBlockFormat(bf);
        // the colours come from the note, not from the text
        bc.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor);
        QTextCharFormat clear;
        clear.clearForeground();
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment f = it.fragment();
            QTextCharFormat cf = f.charFormat();
            if (cf.hasProperty(QTextFormat::ForegroundBrush)) {
                cf.clearForeground();
                QTextCursor fc(doc);
                fc.setPosition(f.position());
                fc.setPosition(f.position() + f.length(), QTextCursor::KeepAnchor);
                fc.setCharFormat(cf);
            }
        }
        // an empty line of the note (written as &nbsp;)
        const QString t = b.text();
        if (!t.isEmpty() && blank(t) && !t.contains(QChar(QChar::ObjectReplacementCharacter))) {
            QTextCursor e(b);
            e.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor);
            e.removeSelectedText();
        }
    }
    c.endEditBlock();
}

QString normalize(const QString &markdown)
{
    QTextDocument doc;
    toDocument(&doc, markdown);
    return fromDocument(&doc);
}

// ---- for the overview ---------------------------------------------------------------

namespace
{
QStringList lines(const QString &markdown, bool marks)
{
    QTextDocument doc;
    doc.setMarkdown(forReading(markdown), QTextDocument::MarkdownDialectGitHub);
    QStringList out;
    for (QTextBlock b = doc.begin(); b.isValid(); b = b.next()) {
        QString t = b.text();
        t.remove(QChar(QChar::ObjectReplacementCharacter));
        t.replace(QChar(QChar::LineSeparator), u' ');
        t.replace(QChar::Nbsp, u' ');
        t = t.trimmed();
        if (marks) {
            const auto m = markerOf(b);
            if (m == QTextBlockFormat::MarkerType::Checked) t = u"☑ "_s + t;
            else if (m == QTextBlockFormat::MarkerType::Unchecked) t = u"☐ "_s + t;
            else if (b.textList() && !t.isEmpty()) t = u"• "_s + t;
        }
        out << t;
    }
    return out;
}
}

QString titleOf(const QString &markdown)
{
    for (const QString &l : lines(markdown, false))
        if (!l.isEmpty()) return l.left(80);
    return QString();
}

QString plainText(const QString &markdown)
{
    QStringList all = lines(markdown, true);
    // without the title, and without empty lines at the start and the end
    bool titleSkipped = false;
    QStringList out;
    for (const QString &l : all) {
        if (!titleSkipped) {
            if (!l.isEmpty()) titleSkipped = true;
            continue;
        }
        if (out.isEmpty() && l.isEmpty()) continue;
        out << l;
    }
    while (!out.isEmpty() && out.last().isEmpty()) out.removeLast();
    return out.join(u'\n');
}

QString progress(const QString &markdown)
{
    static const QRegularExpression item(u"^\\s*(?:[-*+]|\\d+[.)])\\s+\\[([ xX])\\]"_s, QRegularExpression::MultilineOption);
    int done = 0, all = 0;
    auto it = item.globalMatch(markdown);
    while (it.hasNext()) {
        const auto m = it.next();
        ++all;
        if (m.captured(1) != u" ") ++done;
    }
    return all > 0 ? u"%1/%2"_s.arg(done).arg(all) : QString();
}

QStringList images(const QString &markdown)
{
    // ![alt](path) or ![alt](<path with spaces>)
    static const QRegularExpression img(u"!\\[[^\\]]*\\]\\(\\s*(?:<([^>]+)>|([^)\\s]+))"_s);
    QStringList out;
    auto it = img.globalMatch(markdown);
    while (it.hasNext()) {
        const auto m = it.next();
        out << (m.captured(1).isEmpty() ? m.captured(2) : m.captured(1));
    }
    return out;
}

}
