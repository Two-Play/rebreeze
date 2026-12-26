/*
    The emoji of the picker, from the dictionaries Plasma's own emoji
    selector ships (/usr/share/plasma/emoji/<language>.dict, built from
    Unicode CLDR by plasma-desktop): the name in the language of the
    desktop, and names and keywords in German and English for the search.

    A dictionary is a qCompress()ed list, all numbers 32 bit little endian:
    count, then per emoji the emoji and its name (length and UTF-8 bytes
    each), the category (1 smileys … 10 flags) and a counted list of
    keywords. Skin-tone variants are entries of their own; the model shows
    the plain emoji and swaps in the variant of the chosen tone.

    Besides the emoji there are two small lists of the program's own:
    symbols and kaomoji.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QStringList>

class Emoji : public QAbstractListModel
{
    Q_OBJECT
    // which emoji are listed: one of the categories below
    Q_PROPERTY(int category READ category WRITE setCategory NOTIFY categoryChanged)
    // a search text: then every emoji whose name or keywords hold all its words
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    // 0: no skin tone, 1 (light) … 5 (dark)
    Q_PROPERTY(int tone READ tone WRITE setTone NOTIFY toneChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // false: no dictionary was found (the emoji tabs stay empty)
    Q_PROPERTY(bool available READ available CONSTANT)
    // the categories that have entries, in the order of the tabs
    Q_PROPERTY(QList<int> categories READ categories NOTIFY recentChanged)
public:
    enum Category { Recent = 0, Smileys = 1, People = 2, Animals = 4, Food = 5, Travel = 6, Activities = 7, Objects = 8, EmojiSymbols = 9, Flags = 10, Symbols = 100, Kaomoji = 101 };
    Q_ENUM(Category)
    enum Roles { EmojiRole = Qt::UserRole + 1, NameRole, BaseRole, TonesRole };

    // folder: where the dictionaries are; languages: the desktop's, best first
    explicit Emoji(const QString &folder, const QStringList &languages, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int category() const { return m_category; }
    void setCategory(int category);
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    int tone() const { return m_tone; }
    void setTone(int tone);
    int count() const { return m_rows.size(); }
    bool available() const { return !m_all.isEmpty(); }
    QList<int> categories() const;

    // what row shows, with the tone applied
    Q_INVOKABLE QString emojiAt(int row) const;
    Q_INVOKABLE QString nameAt(int row) const;
    // remembers a chosen one (the "recently used" tab); base is the plain emoji
    Q_INVOKABLE void used(int row);
    // the plain emoji in a tone (the one itself when it has none)
    Q_INVOKABLE QString toned(const QString &base, int tone) const;

    QStringList recent() const { return m_recent; }
    void setRecent(const QStringList &recent);

    // one dictionary file; false when it is missing or not in the known form
    struct Entry {
        QString emoji;
        QString name;
        int category = 0;
        QStringList keywords;
    };
    static bool readDictionary(const QString &file, QList<Entry> *out);

Q_SIGNALS:
    void categoryChanged();
    void filterChanged();
    void toneChanged();
    void countChanged();
    void recentChanged();

private:
    struct Item {
        QString emoji;   // the plain one
        QString name;    // in the desktop's language
        QString search;  // names and keywords, lower case, every language read
        int category = 0;
        QStringList tones;  // the five variants, or empty
    };
    void load(const QString &folder, const QStringList &languages);
    void addOwn();
    void refresh();

    QList<Item> m_all;
    QHash<QString, int> m_index;  // plain emoji -> place in m_all
    QList<int> m_rows;
    QStringList m_recent;
    int m_category = Smileys;
    QString m_filter;
    int m_tone = 0;
};
