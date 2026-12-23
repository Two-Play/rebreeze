/*
    Reading and writing the bytes of a text file: which encoding and which
    line endings a file has, the text in it, and the bytes to save again.

    Encodings: "UTF-8", "UTF-8-BOM", "UTF-16LE", "UTF-16BE" (with a byte order mark when saved,
    unless the file had none) and "ISO-8859-1" (Latin-1).
    Line endings: "LF", "CRLF" and "CR".

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>

namespace TextCodec
{
struct Decoded {
    QString text;         // with \n line ends only
    QString encoding;
    QString lineEnding;   // the most common one; LF if there is none
    bool mixedLineEndings = false;
    bool binary = false;  // NUL bytes or many control characters: not text
    bool hadBom = true;   // UTF-16 only: false if the file had no byte order mark
};

// all known encodings, in the order of the menu
QStringList encodings();
// the encoding of these bytes: a byte order mark, else valid UTF-8, else
// UTF-16 without a mark (zero bytes in every second place), else Latin-1
QString detectEncoding(const QByteArray &bytes);
// whether the bytes look like a program or a picture rather than text
bool looksBinary(const QByteArray &bytes, const QString &encoding);
// decodes with the detected encoding, or with the given one
Decoded decode(const QByteArray &bytes, const QString &forcedEncoding = QString());
// the text (with \n) in this encoding and with these line endings; ok is
// false if a character cannot be written in it (Latin-1)
QByteArray encode(const QString &text, const QString &encoding, const QString &lineEnding, bool *ok = nullptr, bool bom = true);
// whether every character of the text can be written in the encoding
bool canEncode(const QString &text, const QString &encoding);
// "\n", "\r\n" or "\r"
QString lineEndingChars(const QString &lineEnding);
}
