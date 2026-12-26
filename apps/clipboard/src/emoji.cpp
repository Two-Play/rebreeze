/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "emoji.h"

#include <KLocalizedString>

#include <QFile>
#include <QtEndian>

using namespace Qt::StringLiterals;

namespace
{
// a sane upper limit for one dictionary (the real ones are about 0.6 MB)
constexpr qsizetype MaxDictionary = 16 * 1024 * 1024;

struct Reader {
    const QByteArray &data;
    qsizetype pos = 0;
    bool ok = true;
    quint32 number()
    {
        if (!ok || data.size() - pos < 4) {
            ok = false;
            return 0;
        }
        const quint32 v = qFromLittleEndian<quint32>(data.constData() + pos);
        pos += 4;
        return v;
    }
    QString text()
    {
        const quint32 n = number();
        if (!ok || n > quint32(data.size() - pos)) {
            ok = false;
            return {};
        }
        const QString s = QString::fromUtf8(data.constData() + pos, n);
        pos += n;
        return s;
    }
};

bool isTone(char32_t c)
{
    return c >= 0x1F3FB && c <= 0x1F3FF;
}
// the emoji without skin tones and without the "as emoji" selector, to
// find the plain emoji of a variant
QString plainKey(const QString &emoji, int *tone = nullptr, bool *mixed = nullptr)
{
    QString out;
    int found = 0;
    bool differ = false;
    for (const char32_t c : emoji.toUcs4()) {
        if (isTone(c)) {
            const int t = int(c - 0x1F3FB) + 1;
            if (found && found != t) differ = true;
            found = t;
            continue;
        }
        if (c == 0xFE0F) continue;
        out += QString::fromUcs4(&c, 1);
    }
    if (tone) *tone = found;
    if (mixed) *mixed = differ;
    return out;
}

// the program's own lists
const char *const symbolRows[] = {
    "← ↑ → ↓ ↔ ↕ ↖ ↗ ↘ ↙ ⇐ ⇑ ⇒ ⇓ ⇔ ➜ ➔ ↩ ↪ ↻ ↺",
    "± × ÷ ≠ ≈ ≤ ≥ ∞ √ ∑ ∏ ∫ ∂ ∆ ∇ π µ ‰ ° ′ ″ ∈ ∉ ∩ ∪ ⊂ ⊃ ∅ ∧ ∨ ¬",
    "€ £ ¥ ¢ $ ₹ ₽ ₩ ₿ ¤",
    "© ® ™ § ¶ † ‡ • · … – — ‹ › « » „ “ ” ‚ ‘ ’ ¡ ¿ ¦ ¨ ¯",
    "½ ⅓ ⅔ ¼ ¾ ⅛ ¹ ² ³ ⁴ ⁿ ₀ ₁ ₂ ₃",
    "α β γ δ ε θ λ μ σ φ ω Γ Δ Θ Λ Σ Φ Ψ Ω",
    "✓ ✔ ✗ ✘ ★ ☆ ♠ ♣ ♥ ♦ ♪ ♫ ☐ ☑ ☒ ⌘ ⌥ ⇧ ⏎ ⌫ ␣",
};
const char *const kaomoji[] = {
    "(^_^)", "(＾▽＾)", "(*^‿^*)", "(｡◕‿◕｡)", "(≧◡≦)", "ヽ(・∀・)ﾉ", "\\(^o^)/", "(づ｡◕‿‿◕｡)づ", "(っ˘ω˘ς)", "(♥‿♥)",
    "(¬‿¬)", "(•_•)", "( •_•)>⌐■-■", "(⌐■_■)", "(ಠ_ಠ)", "(；一_一)", "(・_・;)", "(>_<)", "(╥﹏╥)", "(T_T)",
    "(；´Д｀)", "(╯°□°)╯︵ ┻━┻", "┬─┬ノ( º _ ºノ)", "¯\\_(ツ)_/¯", "(ノ_<。)", "(＃`Д´)", "(°o°)", "(⊙_⊙)", "(・o・)", "ʕ•ᴥ•ʔ",
    "(=^･ω･^=)", "(´・ω・`)", "(-_-) zzZ", "(＾＾)ｂ", "m(_ _)m", "( ˘ ³˘)♥", "(｀・ω・´)ゞ", "٩(◕‿◕)۶", "(☞ﾟヮﾟ)☞", "ヾ(＾∇＾)",
};
}

bool Emoji::readDictionary(const QString &file, QList<Entry> *out)
{
    QFile f(file);
    if (!f.open(QIODevice::ReadOnly) || f.size() > MaxDictionary) return false;
    const QByteArray packed = f.readAll();
    // qCompress: the unpacked size (big endian), then zlib
    if (packed.size() < 8 || qFromBigEndian<quint32>(packed.constData()) > quint32(MaxDictionary)) return false;
    const QByteArray data = qUncompress(packed);
    if (data.isEmpty()) return false;
    Reader r{data};
    const quint32 count = r.number();
    if (!r.ok || count > 100000) return false;
    QList<Entry> list;
    list.reserve(count);
    for (quint32 i = 0; i < count && r.ok; ++i) {
        Entry e;
        e.emoji = r.text();
        e.name = r.text();
        e.category = int(r.number());
        const quint32 words = r.number();
        if (words > 1000) r.ok = false;
        for (quint32 w = 0; w < words && r.ok; ++w) e.keywords << r.text();
        if (r.ok && !e.emoji.isEmpty()) list << e;
    }
    if (!r.ok) return false;
    *out = list;
    return true;
}

Emoji::Emoji(const QString &folder, const QStringList &languages, QObject *parent)
    : QAbstractListModel(parent)
{
    load(folder, languages);
    addOwn();
    refresh();
}

void Emoji::load(const QString &folder, const QStringList &languages)
{
    // the names shown: the first language that has a dictionary; the
    // search also knows German and English
    QStringList order;
    for (const QString &l : languages) {
        order << l;
        if (l.contains(u'_')) order << l.section(u'_', 0, 0);
    }
    order << u"en"_s << u"de"_s;
    order.removeDuplicates();
    bool named = false;
    QSet<QString> searched;
    for (const QString &language : std::as_const(order)) {
        const bool forSearch = language == "de"_L1 || language == "en"_L1;
        if (named && (!forSearch || searched.contains(language))) continue;
        QList<Entry> entries;
        if (!readDictionary(u"%1/%2.dict"_s.arg(folder, language), &entries)) continue;
        const bool first = m_all.isEmpty();
        // the plain emoji first, then their variants
        for (const Entry &e : std::as_const(entries)) {
            int tone = 0;
            const QString key = plainKey(e.emoji, &tone);
            if (tone) continue;
            QString words = e.name.toLower();
            for (const QString &k : e.keywords) words += u' ' + k.toLower();
            if (first) {
                m_index.insert(key, m_all.size());
                m_all << Item{e.emoji, e.name, words, e.category, {}};
            } else if (const auto it = m_index.constFind(key); it != m_index.constEnd()) {
                Item &item = m_all[*it];
                if (!named) item.name = e.name;
                item.search += u' ' + words;
            }
        }
        if (first) {
            for (const Entry &e : std::as_const(entries)) {
                int tone = 0;
                bool mixed = false;
                const QString key = plainKey(e.emoji, &tone, &mixed);
                if (!tone || mixed) continue;
                const auto it = m_index.constFind(key);
                if (it == m_index.constEnd()) continue;
                Item &item = m_all[*it];
                if (item.tones.isEmpty()) item.tones = QStringList(5);
                item.tones[tone - 1] = e.emoji;
            }
            // only complete sets count
            for (Item &item : m_all)
                if (item.tones.contains(QString())) item.tones.clear();
        }
        named = true;
        searched << language;
    }
}

void Emoji::addOwn()
{
    for (const char *row : symbolRows) {
        for (const QString &s : QString::fromUtf8(row).split(u' ', Qt::SkipEmptyParts)) {
            m_index.insert(plainKey(s), m_all.size());
            m_all << Item{s, s, s, Symbols, {}};
        }
    }
    for (const char *k : kaomoji) {
        const QString s = QString::fromUtf8(k);
        m_index.insert(plainKey(s), m_all.size());
        m_all << Item{s, s, s, Kaomoji, {}};
    }
}

QList<int> Emoji::categories() const
{
    QList<int> out;
    if (!m_recent.isEmpty()) out << Recent;
    if (available() && m_all.first().category < Symbols) out << Smileys << People << Animals << Food << Travel << Activities << Objects << EmojiSymbols << Flags;
    out << Symbols << Kaomoji;
    return out;
}

void Emoji::refresh()
{
    beginResetModel();
    m_rows.clear();
    const QStringList words = m_filter.toLower().split(u' ', Qt::SkipEmptyParts);
    if (!words.isEmpty()) {
        // names that start with the text first, then the rest
        QList<int> later;
        for (int i = 0; i < m_all.size(); ++i) {
            const Item &item = m_all[i];
            bool all = true;
            for (const QString &w : words) all = all && item.search.contains(w);
            if (!all) continue;
            (item.search.startsWith(words.first()) ? m_rows : later) << i;
        }
        m_rows << later;
    } else if (m_category == Recent) {
        for (const QString &r : std::as_const(m_recent))
            if (const auto it = m_index.constFind(plainKey(r)); it != m_index.constEnd()) m_rows << *it;
    } else {
        for (int i = 0; i < m_all.size(); ++i)
            if (m_all[i].category == m_category) m_rows << i;
    }
    endResetModel();
    Q_EMIT countChanged();
}

void Emoji::setCategory(int category)
{
    if (m_category == category) return;
    m_category = category;
    Q_EMIT categoryChanged();
    refresh();
}

void Emoji::setFilter(const QString &filter)
{
    if (m_filter == filter) return;
    m_filter = filter;
    Q_EMIT filterChanged();
    refresh();
}

void Emoji::setTone(int tone)
{
    tone = qBound(0, tone, 5);
    if (m_tone == tone) return;
    m_tone = tone;
    Q_EMIT toneChanged();
    if (!m_rows.isEmpty()) Q_EMIT dataChanged(index(0), index(m_rows.size() - 1), {EmojiRole});
}

void Emoji::setRecent(const QStringList &recent)
{
    m_recent.clear();
    for (const QString &r : recent)
        if (m_index.contains(plainKey(r)) && !m_recent.contains(r)) m_recent << r;
    Q_EMIT recentChanged();
    if (m_category == Recent) refresh();
}

int Emoji::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QHash<int, QByteArray> Emoji::roleNames() const
{
    return {{EmojiRole, "emoji"}, {NameRole, "name"}, {BaseRole, "base"}, {TonesRole, "hasTones"}};
}

QVariant Emoji::data(const QModelIndex &index, int role) const
{
    if (index.row() < 0 || index.row() >= m_rows.size()) return {};
    const Item &item = m_all[m_rows[index.row()]];
    switch (role) {
    case EmojiRole:
        return m_tone && !item.tones.isEmpty() ? item.tones[m_tone - 1] : item.emoji;
    case NameRole:
        return item.name;
    case BaseRole:
        return item.emoji;
    case TonesRole:
        return !item.tones.isEmpty();
    }
    return {};
}

QString Emoji::emojiAt(int row) const
{
    return data(index(row), EmojiRole).toString();
}

QString Emoji::nameAt(int row) const
{
    return data(index(row), NameRole).toString();
}

QString Emoji::toned(const QString &base, int tone) const
{
    const auto it = m_index.constFind(plainKey(base));
    if (it == m_index.constEnd()) return base;
    const Item &item = m_all[*it];
    return tone >= 1 && tone <= 5 && !item.tones.isEmpty() ? item.tones[tone - 1] : item.emoji;
}

void Emoji::used(int row)
{
    if (row < 0 || row >= m_rows.size()) return;
    const QString base = m_all[m_rows[row]].emoji;
    m_recent.removeAll(base);
    m_recent.prepend(base);
    while (m_recent.size() > 32) m_recent.removeLast();
    // the tab that is open does not reorder under the pointer: the list
    // is read again when the tab is opened the next time
    Q_EMIT recentChanged();
}
