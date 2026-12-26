/*
    Notes as files: Markdown with a front matter block, so other programs
    (editors, sync folders, phones) can read and change them.

        ---
        color: yellow
        x: 120
        y: 80
        width: 280
        height: 260
        created: 2026-12-22T10:00:00+01:00
        modified: 2026-12-22T10:05:00+01:00
        ---
        Shopping

        - [ ] milk
        - [x] **bread**

    The rich text of a note window (a QTextDocument) is written as
    CommonMark with the GitHub extensions: **bold**, *italic*, ~~struck
    out~~, <u>underlined</u>, - lists, - [ ] check lists, [links](…) and
    ![picture](images/….png). Each paragraph of the note is one paragraph
    of Markdown; an empty line of the note is written as &nbsp;.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QList>
#include <QPair>
#include <QString>

class QTextDocument;

namespace Markdown
{
// the front matter and the text after it
struct File {
    // the keys in their order, with their values as written
    QList<QPair<QString, QString>> meta;
    QString body;
    bool hasFrontMatter = false;

    QString value(const QString &key, const QString &fallback = QString()) const;
    void setValue(const QString &key, const QString &value);
    void remove(const QString &key);
};

File parse(const QString &text);
QString write(const File &file);

// a document as Markdown, and Markdown into a document: the formats the
// notes use, nothing else (no colours, no fonts, no paragraph spacing)
QString fromDocument(const QTextDocument *doc);
void toDocument(QTextDocument *doc, const QString &markdown);
// the same for a part of a document (pasted text)
QString normalize(const QString &markdown);

// the first line as the title, without Markdown marks
QString titleOf(const QString &markdown);
// the text as plain lines (check lists as ☐ and ☑), for the overview
QString plainText(const QString &markdown);
// "2/5": done and all items of the check lists, empty if there are none
QString progress(const QString &markdown);
// the pictures the note shows (paths as written)
QStringList images(const QString &markdown);
}
