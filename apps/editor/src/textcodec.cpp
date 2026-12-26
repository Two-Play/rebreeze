/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "textcodec.h"

#include <QStringDecoder>
#include <QStringEncoder>

using namespace Qt::StringLiterals;

namespace TextCodec
{
namespace
{
QStringConverter::Encoding converterFor(const QString &encoding)
{
    if (encoding == u"UTF-16LE") return QStringConverter::Utf16LE;
    if (encoding == u"UTF-16BE") return QStringConverter::Utf16BE;
    if (encoding == u"ISO-8859-1") return QStringConverter::Latin1;
    return QStringConverter::Utf8;
}

// UTF-16 without a byte order mark: in text of mostly Latin letters every
// second byte is zero
QString guessUtf16(const QByteArray &bytes)
{
    const qsizetype n = std::min<qsizetype>(bytes.size(), 4096) & ~qsizetype(1);
    if (n < 4) return {};
    int evenZeros = 0, oddZeros = 0;
    for (qsizetype i = 0; i < n; i += 2) {
        if (bytes[i] == 0) ++evenZeros;
        if (bytes[i + 1] == 0) ++oddZeros;
    }
    const int pairs = int(n / 2);
    if (oddZeros > pairs * 0.3 && evenZeros < pairs * 0.05) return u"UTF-16LE"_s;
    if (evenZeros > pairs * 0.3 && oddZeros < pairs * 0.05) return u"UTF-16BE"_s;
    return {};
}
}

QStringList encodings()
{
    return {u"UTF-8"_s, u"UTF-8-BOM"_s, u"UTF-16LE"_s, u"UTF-16BE"_s, u"ISO-8859-1"_s};
}

QString detectEncoding(const QByteArray &bytes)
{
    if (bytes.startsWith("\xEF\xBB\xBF")) return u"UTF-8-BOM"_s;
    if (bytes.startsWith("\xFF\xFE")) return u"UTF-16LE"_s;
    if (bytes.startsWith("\xFE\xFF")) return u"UTF-16BE"_s;
    const QString utf16 = guessUtf16(bytes);
    if (!utf16.isEmpty()) return utf16;
    QStringDecoder utf8(QStringConverter::Utf8, QStringConverter::Flag::Stateless);
    (void)QString(utf8.decode(bytes));
    return utf8.hasError() ? u"ISO-8859-1"_s : u"UTF-8"_s;
}

bool looksBinary(const QByteArray &bytes, const QString &encoding)
{
    if (encoding.startsWith(u"UTF-16")) {
        // the text, not the bytes: zero bytes are normal here
        QStringDecoder d(converterFor(encoding));
        const QString text = d.decode(bytes.left(16384));
        int control = 0;
        for (QChar c : text) {
            const ushort u = c.unicode();
            if (u == 0) return true;
            if (u < 0x20 && u != '\t' && u != '\n' && u != '\r' && u != '\f' && u != '\v' && u != 0x1b) ++control;
        }
        return text.size() > 0 && control > text.size() / 20;
    }
    const qsizetype n = std::min<qsizetype>(bytes.size(), 65536);
    int control = 0;
    for (qsizetype i = 0; i < n; ++i) {
        const uchar c = uchar(bytes[i]);
        if (c == 0) return true;
        if (c < 0x20 && c != '\t' && c != '\n' && c != '\r' && c != '\f' && c != '\v' && c != 0x1b) ++control;
    }
    return n > 0 && control > n / 20;
}

Decoded decode(const QByteArray &bytes, const QString &forcedEncoding)
{
    Decoded r;
    r.encoding = forcedEncoding.isEmpty() ? detectEncoding(bytes) : forcedEncoding;
    r.binary = looksBinary(bytes, r.encoding);

    QByteArrayView data(bytes);
    // the byte order mark is not part of the text
    if (r.encoding == u"UTF-8-BOM" && data.startsWith("\xEF\xBB\xBF")) data = data.sliced(3);
    else if (r.encoding == u"UTF-16LE") { if (data.startsWith("\xFF\xFE")) data = data.sliced(2); else r.hadBom = false; }
    else if (r.encoding == u"UTF-16BE") { if (data.startsWith("\xFE\xFF")) data = data.sliced(2); else r.hadBom = false; }
    QStringDecoder decoder(converterFor(r.encoding), QStringConverter::Flag::Stateless);
    QString text = decoder.decode(data);

    // line endings: count each kind, then make them all \n
    qsizetype crlf = 0, lf = 0, cr = 0;
    QString out;
    out.reserve(text.size());
    const QChar *p = text.constData();
    const QChar *end = p + text.size();
    for (; p < end; ++p) {
        if (*p == u'\r') {
            if (p + 1 < end && p[1] == u'\n') {
                ++crlf;
                ++p;
            } else {
                ++cr;
            }
            out += u'\n';
        } else {
            if (*p == u'\n') ++lf;
            out += *p;
        }
    }
    r.text = std::move(out);
    if (crlf >= lf && crlf >= cr && crlf > 0) r.lineEnding = u"CRLF"_s;
    else if (cr > lf) r.lineEnding = u"CR"_s;
    else r.lineEnding = u"LF"_s;
    r.mixedLineEndings = (crlf > 0) + (lf > 0) + (cr > 0) > 1;
    return r;
}

QString lineEndingChars(const QString &lineEnding)
{
    if (lineEnding == u"CRLF") return u"\r\n"_s;
    if (lineEnding == u"CR") return u"\r"_s;
    return u"\n"_s;
}

QByteArray encode(const QString &text, const QString &encoding, const QString &lineEnding, bool *ok, bool bom)
{
    QString t = text;
    if (lineEnding != u"LF") t.replace(u'\n', lineEndingChars(lineEnding));
    // the byte order mark by hand: the encoder does not write one for every encoding
    QByteArray bytes;
    if (encoding == u"UTF-8-BOM") bytes = QByteArrayLiteral("\xEF\xBB\xBF");
    else if (encoding == u"UTF-16LE" && bom) bytes = QByteArrayLiteral("\xFF\xFE");
    else if (encoding == u"UTF-16BE" && bom) bytes = QByteArrayLiteral("\xFE\xFF");
    QStringEncoder encoder(converterFor(encoding), QStringConverter::Flag::Stateless);
    bytes += encoder.encode(t);
    if (ok) *ok = !encoder.hasError();
    return bytes;
}

bool canEncode(const QString &text, const QString &encoding)
{
    if (encoding != u"ISO-8859-1") return true;
    for (QChar c : text)
        if (c.unicode() > 0xff) return false;
    return true;
}
}
