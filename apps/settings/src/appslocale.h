/*
    Language & region helpers: examples of how a locale writes names,
    addresses, phone numbers and which paper it uses (from the C
    library's locale data, like KDE's region module shows them), and the
    spell checking settings of Sonnet (QSettings "KDE/Sonnet", which the
    KDE module and every KDE app use: default language, preferred
    languages, ignored words per language and the switches).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantMap>

class AppsLocale : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    Q_PROPERTY(bool packageKit READ packageKit CONSTANT)
    Q_PROPERTY(bool installing READ installing NOTIFY installingChanged)
public:
    explicit AppsLocale(QObject *parent = nullptr);
    int revision() const { return m_revision; }

    // examples for a locale ("de_DE.UTF-8"): {name, address, phone,
    // paper, paperName, measurement ("metric"/"imperial")}
    Q_INVOKABLE QVariantMap examples(const QString &locale) const;

    // Sonnet: a value of KDE/Sonnet.conf (top level)
    Q_INVOKABLE QVariant spell(const QString &key, const QVariant &fallback) const;
    Q_INVOKABLE void setSpell(const QString &key, const QVariant &value);
    Q_INVOKABLE QStringList ignored(const QString &language) const;
    Q_INVOKABLE void setIgnored(const QString &language, const QStringList &words);

    // ---- language support (like KDE's region module on distributions
    // with language packs: it installs the missing ones through PackageKit)
    bool packageKit() const;
    bool installing() const { return m_installing; }
    // whether the C library has the locale ("de_DE.UTF-8", "de_DE")
    Q_INVOKABLE bool localeInstalled(const QString &locale) const;
    // the packages that give a language or locale everything (Fedora:
    // glibc-langpack-xx for the formats, langpacks[-core]-xx for fonts,
    // dictionaries and translations)
    Q_INVOKABLE QStringList packNames(const QString &locale) const;
    // asks PackageKit which of them are missing (only a query, nothing is
    // installed); answers with packsFound(locales, [{id, name, summary}], error)
    Q_INVOKABLE void findPacks(const QStringList &locales);
    // installs packages by PackageKit id (asks for a password through
    // polkit); answers with installFinished
    Q_INVOKABLE void installPacks(const QStringList &ids);

Q_SIGNALS:
    void changed();
    void installingChanged();
    void packsFound(const QStringList &locales, const QVariantList &missing, const QString &error);
    void installFinished(bool ok, const QString &error);

private:
    int m_revision = 0;
    bool m_installing = false;
};
