/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appslocale.h"
#include "registry.h"

#include <KLocalizedString>

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QHash>
#include <functional>
#include <QProcess>
#include <QProcessEnvironment>
#include <QSettings>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsLocale)

namespace
{
// "key=value" lines of `locale -k …` for one locale
QHash<QString, QString> localeData(const QString &locale)
{
    QProcess p;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, locale);
    p.setProcessEnvironment(env);
    p.start(u"locale"_s, {u"-k"_s, u"LC_ADDRESS"_s, u"LC_NAME"_s, u"LC_TELEPHONE"_s, u"LC_PAPER"_s, u"LC_MEASUREMENT"_s});
    QHash<QString, QString> out;
    if (!p.waitForFinished(3000)) return out;
    for (const QString &line : QString::fromUtf8(p.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts)) {
        const int i = line.indexOf(u'=');
        if (i <= 0) continue;
        QString v = line.mid(i + 1);
        if (v.startsWith(u'"') && v.endsWith(u'"')) v = v.mid(1, v.size() - 2);
        out.insert(line.left(i), v);
    }
    return out;
}

// fills a glibc format (%x fields, %N new line, %t a space after a
// non-empty field) with sample values
QString fill(const QString &format, const QHash<QChar, QString> &values)
{
    QString out;
    bool lastEmpty = true;
    for (int i = 0; i < format.size(); ++i) {
        const QChar c = format.at(i);
        if (c != u'%' || i + 1 >= format.size()) {
            out += c;
            lastEmpty = false;
            continue;
        }
        const QChar f = format.at(++i);
        if (f == u'N') {
            if (!out.isEmpty() && !out.endsWith(u'\n')) out += u'\n';
            lastEmpty = true;
        } else if (f == u't') {
            if (!lastEmpty) out += u' ';
        } else if (f == u'%') {
            out += u'%';
        } else {
            const QString v = values.value(f);
            out += v;
            lastEmpty = v.isEmpty();
        }
    }
    // empty lines and spaces left by empty fields
    QStringList lines;
    for (const QString &l : out.split(u'\n')) {
        const QString t = l.simplified();
        if (!t.isEmpty() && t != u",") lines << t;
    }
    return lines.join(u'\n');
}

QString paperName(int w, int h)
{
    if (w == 210 && h == 297) return u"A4"_s;
    if (w == 216 && h == 279) return u"Letter"_s;
    if (w == 216 && h == 356) return u"Legal"_s;
    if (w == 148 && h == 210) return u"A5"_s;
    if (w == 297 && h == 420) return u"A3"_s;
    return QString();
}
}

AppsLocale::AppsLocale(QObject *parent)
    : QObject(parent)
{
}

QVariantMap AppsLocale::examples(const QString &locale) const
{
    const QHash<QString, QString> d = localeData(locale.isEmpty() ? u"C.UTF-8"_s : locale);
    // sample person and address; the order and the separators come from the locale
    const QString title = d.value(u"name_mr"_s);
    const QString name = fill(d.value(u"name_fmt"_s, u"%g%t%f"_s), {{u'f', u"Doe"_s}, {u'F', u"DOE"_s}, {u'g', u"John"_s}, {u'G', u"J."_s},
                                                                      {u'l', u"John"_s}, {u'd', title}, {u's', title}, {u'S', title}});
    QString postal = d.value(u"postal_fmt"_s, u"%a%N%f%N%d%N%b%N%s %h %e %r%N%z %T%N%c%N"_s);
    // most formats leave the person out: put it on top
    if (!postal.contains(u"%n"_s)) postal = u"%n%N"_s + postal;
    const QString address = fill(postal, {{u'n', name}, {u's', u"Main Street"_s}, {u'h', u"12"_s}, {u'z', u"12345"_s}, {u'T', u"Springfield"_s},
                                          {u'S', d.value(u"country_ab2"_s) == u"US" ? u"IL"_s : QString()},
                                          {u'c', d.value(u"country_name"_s)}, {u'C', d.value(u"country_post"_s)}});
    const QString prefix = d.value(u"int_prefix"_s);
    const QString phone = fill(d.value(u"tel_int_fmt"_s, u"+%c %a %l"_s), {{u'c', prefix.isEmpty() ? u"1"_s : prefix}, {u'a', u"30"_s}, {u'A', u"030"_s}, {u'l', u"1234567"_s}});
    const int w = d.value(u"width"_s).toInt();
    const int h = d.value(u"height"_s).toInt();
    const QString paper = paperName(w, h);
    return {{u"name"_s, name},
            {u"address"_s, address},
            {u"phone"_s, phone},
            {u"paperName"_s, paper},
            {u"paper"_s, w > 0 ? (paper.isEmpty() ? QString() : paper + u" · "_s) + QString::number(w) + u" × "_s + QString::number(h) + u" mm"_s : QString()},
            {u"measurement"_s, d.value(u"measurement"_s) == u"2" ? u"imperial"_s : u"metric"_s}};
}

QVariant AppsLocale::spell(const QString &key, const QVariant &fallback) const
{
    QSettings s(u"KDE"_s, u"Sonnet"_s);
    const QVariant v = s.value(key, fallback);
    // QSettings gives "true"/"false" as text from the file
    if (fallback.typeId() == QMetaType::Bool) return v.toBool();
    return v;
}

void AppsLocale::setSpell(const QString &key, const QVariant &value)
{
    QSettings s(u"KDE"_s, u"Sonnet"_s);
    if (!value.isValid() || (value.typeId() == QMetaType::QString && value.toString().isEmpty())) s.remove(key);
    else s.setValue(key, value.typeId() == QMetaType::QVariantList ? QVariant(value.toStringList()) : value);
    s.sync();
    ++m_revision;
    Q_EMIT changed();
}

QStringList AppsLocale::ignored(const QString &language) const
{
    QSettings s(u"KDE"_s, u"Sonnet"_s);
    return s.value(u"ignore_"_s + language).toStringList();
}

void AppsLocale::setIgnored(const QString &language, const QStringList &words)
{
    QSettings s(u"KDE"_s, u"Sonnet"_s);
    if (words.isEmpty()) s.remove(u"ignore_"_s + language);
    else s.setValue(u"ignore_"_s + language, words);
    s.sync();
    ++m_revision;
    Q_EMIT changed();
}

// ---- Language packs through PackageKit -------------------------------------

namespace
{
const QString pkService = u"org.freedesktop.PackageKit"_s;
const QString pkTransaction = u"org.freedesktop.PackageKit.Transaction"_s;

// one PackageKit transaction: collects its Package signals until Finished
class PkTransaction : public QObject
{
    Q_OBJECT
public:
    struct Package {
        uint info;
        QString id;
        QString summary;
    };
    std::function<void(const QList<Package> &, const QString &)> done;

    // creates the transaction; false if PackageKit is not there
    bool create()
    {
        QDBusConnection bus = QDBusConnection::systemBus();
        const QDBusReply<QDBusObjectPath> reply = bus.call(QDBusMessage::createMethodCall(pkService, u"/org/freedesktop/PackageKit"_s, pkService, u"CreateTransaction"_s));
        if (!reply.isValid()) {
            m_error = reply.error().message();
            return false;
        }
        m_path = reply.value().path();
        bus.connect(pkService, m_path, pkTransaction, u"Package"_s, this, SLOT(onPackage(uint, QString, QString)));
        bus.connect(pkService, m_path, pkTransaction, u"ErrorCode"_s, this, SLOT(onError(uint, QString)));
        bus.connect(pkService, m_path, pkTransaction, u"Finished"_s, this, SLOT(onFinished(uint, uint)));
        bus.connect(pkService, m_path, pkTransaction, u"Destroy"_s, this, SLOT(onDestroy()));
        return true;
    }
    QString error() const { return m_error; }
    void call(const QString &method, const QVariantList &args)
    {
        QDBusMessage msg = QDBusMessage::createMethodCall(pkService, m_path, pkTransaction, method);
        msg.setArguments(args);
        msg.setInteractiveAuthorizationAllowed(true);
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
            w->deleteLater();
            if (w->isError()) {
                m_error = w->error().message();
                finish();
            }
        });
    }

private Q_SLOTS:
    void onPackage(uint info, const QString &id, const QString &summary) { m_packages.append({info, id, summary}); }
    void onError(uint, const QString &details) { m_error = details; }
    void onFinished(uint exit, uint)
    {
        // 1 = success
        if (exit != 1 && m_error.isEmpty()) m_error = u"failed"_s;
        finish();
    }
    void onDestroy() { finish(); }

private:
    void finish()
    {
        if (m_finished) return;
        m_finished = true;
        if (done) done(m_packages, m_error);
        deleteLater();
    }
    QString m_path;
    QString m_error;
    QList<Package> m_packages;
    bool m_finished = false;
};

// `locale -a`, lower case
QStringList installedLocales()
{
    QProcess p;
    p.start(u"locale"_s, {u"-a"_s});
    if (!p.waitForFinished(3000)) return {};
    return QString::fromUtf8(p.readAllStandardOutput()).toLower().split(u'\n', Qt::SkipEmptyParts);
}

// "de_DE.UTF-8@euro" → {"de", "de_DE"}
QPair<QString, QString> languageOf(const QString &locale)
{
    QString full = locale.section(u'.', 0, 0).section(u'@', 0, 0);
    return {full.section(u'_', 0, 0), full};
}
}

bool AppsLocale::packageKit() const
{
    QDBusConnectionInterface *bus = QDBusConnection::systemBus().interface();
    return bus && (bus->isServiceRegistered(pkService).value() || bus->activatableServiceNames().value().contains(pkService));
}

bool AppsLocale::localeInstalled(const QString &locale) const
{
    const QStringList installed = installedLocales();
    // "de_DE.UTF-8" is listed as "de_DE.utf8"
    QString want = locale.toLower().replace(u"utf-8"_s, u"utf8"_s);
    if (want.isEmpty() || want == u"c"_s || want.startsWith(u"c."_s) || want == u"posix"_s) return true;
    if (installed.contains(want)) return true;
    if (!want.contains(u'.')) {
        for (const QString &l : std::as_const(installed)) {
            if (l == want || l.startsWith(want + u'.')) return true;
        }
    }
    return installed.isEmpty();   // without `locale -a` nothing is known
}

QStringList AppsLocale::packNames(const QString &locale) const
{
    const auto [lang, full] = languageOf(locale);
    if (lang.isEmpty() || lang == u"C"_s || lang == u"POSIX"_s) return {};
    QStringList names;
    // the formats only when the C library lacks the locale (glibc-all-langpacks has them all)
    if (full.contains(u'_') && !localeInstalled(locale)) names << u"glibc-langpack-"_s + lang;
    else if (!full.contains(u'_')) {
        const QStringList installed = installedLocales();
        const QString low = lang.toLower();
        const bool any = installed.isEmpty() || std::any_of(installed.cbegin(), installed.cend(), [&low](const QString &l) {
            return l == low || l.startsWith(low + u'_') || l.startsWith(low + u'.');
        });
        if (!any) names << u"glibc-langpack-"_s + lang;
    }
    names << u"langpacks-core-"_s + lang << u"langpacks-"_s + lang;
    if (full != lang) names << u"langpacks-core-"_s + full << u"langpacks-"_s + full;
    return names;
}

void AppsLocale::findPacks(const QStringList &locales)
{
    QStringList names;
    for (const QString &l : locales) {
        for (const QString &n : packNames(l)) {
            if (!names.contains(n)) names << n;
        }
    }
    auto *t = new PkTransaction;
    t->setParent(this);
    if (names.isEmpty() || !t->create()) {
        const QString error = names.isEmpty() ? QString() : t->error();
        delete t;
        Q_EMIT packsFound(locales, {}, error);
        return;
    }
    t->done = [this, locales](const QList<PkTransaction::Package> &packages, const QString &error) {
        // newest of each name; one that is installed (info 1) in any
        // version is not missing
        QHash<QString, PkTransaction::Package> byName;
        QStringList installed;
        for (const auto &p : packages) {
            const QString name = p.id.section(u';', 0, 0);
            if (p.info == 1) installed << name;
            else byName.insert(name, p);
        }
        QVariantList missing;
        for (auto it = byName.cbegin(); it != byName.cend(); ++it) {
            if (installed.contains(it.key())) continue;
            missing.append(QVariantMap{{u"id"_s, it->id}, {u"name"_s, it.key()}, {u"summary"_s, it->summary}});
        }
        std::sort(missing.begin(), missing.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value(u"name"_s).toString() < b.toMap().value(u"name"_s).toString();
        });
        // no package of any known name (the names are those of Fedora): say so instead of nothing
        Q_EMIT packsFound(locales, missing, error.isEmpty() && packages.isEmpty() ? i18n("No language packages known to this system were found.") : error);
    };
    // filter: newest (1 << 16); installed and available ones both come
    t->call(u"Resolve"_s, {QVariant::fromValue<qulonglong>(1ull << 16), names});
}

void AppsLocale::installPacks(const QStringList &ids)
{
    if (ids.isEmpty() || m_installing) return;
    auto *t = new PkTransaction;
    t->setParent(this);
    if (!t->create()) {
        const QString error = t->error();
        delete t;
        Q_EMIT installFinished(false, error);
        return;
    }
    m_installing = true;
    Q_EMIT installingChanged();
    t->done = [this](const QList<PkTransaction::Package> &, const QString &error) {
        m_installing = false;
        Q_EMIT installingChanged();
        ++m_revision;
        Q_EMIT changed();
        Q_EMIT installFinished(error.isEmpty(), error);
    };
    // only trusted packages (1 << 1), like Discover
    t->call(u"InstallPackages"_s, {QVariant::fromValue<qulonglong>(1ull << 1), ids});
}

#include "appslocale.moc"
