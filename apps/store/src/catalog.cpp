/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "catalog.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QXmlStreamReader>

#include <zlib.h>

using namespace Qt::StringLiterals;

QDataStream &operator<<(QDataStream &s, const Offer &o)
{
    return s << o.kind << o.origin << o.ref << o.version;
}
QDataStream &operator>>(QDataStream &s, Offer &o)
{
    return s >> o.kind >> o.origin >> o.ref >> o.version;
}
QDataStream &operator<<(QDataStream &s, const App &a)
{
    return s << a.id << a.name << a.summary << a.description << a.developer << a.icon << a.license << a.homepage << a.desktopId << a.categories
             << a.keywords << a.screenshots << a.screenshotsFull << a.released << a.offers;
}
QDataStream &operator>>(QDataStream &s, App &a)
{
    return s >> a.id >> a.name >> a.summary >> a.description >> a.developer >> a.icon >> a.license >> a.homepage >> a.desktopId >> a.categories
        >> a.keywords >> a.screenshots >> a.screenshotsFull >> a.released >> a.offers;
}

namespace
{
constexpr int kCacheVersion = 3;

QByteArray readFile(const QString &path)
{
    if (!path.endsWith(".gz"_L1)) {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }
    QByteArray out;
    gzFile gz = gzopen(QFile::encodeName(path).constData(), "rb");
    if (!gz) return out;
    char buf[1 << 16];
    int n;
    while ((n = gzread(gz, buf, sizeof buf)) > 0) out.append(buf, n);
    gzclose(gz);
    return out;
}

// how well a xml:lang fits: 0 = first wanted language, 1000 = no language
// given (the original), -1 = another language
int langScore(const QString &lang, const QStringList &languages)
{
    if (lang.isEmpty()) return 1000;
    const int i = languages.indexOf(lang);
    return i;
}

QString escape(const QString &s)
{
    return s.toHtmlEscaped();
}

// a <description>: the paragraphs and lists as simple rich text; where the
// paragraphs themselves carry xml:lang, only the fitting ones
void readDescription(QXmlStreamReader &xml, const QStringList &languages, QString &base, QString &local)
{
    int depth = 1;
    // -1 skip, 0 base, 1 local – decided per top-level child
    int target = 0;
    while (depth > 0 && !xml.atEnd()) {
        const auto t = xml.readNext();
        if (t == QXmlStreamReader::StartElement) {
            ++depth;
            const QString name = xml.name().toString();
            if (depth == 2) {
                const int score = langScore(xml.attributes().value("xml:lang"_L1).toString(), languages);
                target = score < 0 ? -1 : (score == 1000 ? 0 : 1);
            }
            if (target < 0) continue;
            QString &out = target ? local : base;
            if (name == "p"_L1) out += "<p>"_L1;
            else if (name == "ul"_L1 || name == "ol"_L1) out += "<ul>"_L1;
            else if (name == "li"_L1) out += "<li>"_L1;
            else if (name == "em"_L1) out += "<i>"_L1;
            else if (name == "code"_L1) out += "<code>"_L1;
        } else if (t == QXmlStreamReader::EndElement) {
            --depth;
            if (depth == 0 || target < 0) continue;
            QString &out = target ? local : base;
            const QString name = xml.name().toString();
            if (name == "p"_L1) out += "</p>"_L1;
            else if (name == "ul"_L1 || name == "ol"_L1) out += "</ul>"_L1;
            else if (name == "li"_L1) out += "</li>"_L1;
            else if (name == "em"_L1) out += "</i>"_L1;
            else if (name == "code"_L1) out += "</code>"_L1;
        } else if (t == QXmlStreamReader::Characters && target >= 0 && depth > 1) {
            QString &out = target ? local : base;
            out += escape(xml.text().toString().simplified().isEmpty() ? QString() : xml.text().toString());
        }
    }
}

// a field that may come in several languages: keeps the best fitting one
struct Localized {
    QString text;
    int score = -1;
    void offer(const QString &value, int s)
    {
        if (s < 0) return;
        if (score < 0 || (s < score && s != 1000) || (score == 1000 && s != 1000)) {
            text = value;
            score = s;
        }
    }
};

QString pickIcon(const QList<std::pair<int, QString>> &cached, const QString &stock, const QString &remote, const QString &iconDir)
{
    // the largest cached picture that exists, up to 128 px
    int best = -1;
    QString file;
    for (const auto &[size, name] : cached) {
        const QString p = iconDir + u"/%1x%1/"_s.arg(size) + name;
        if (size <= 128 && size > best && QFile::exists(p)) {
            best = size;
            file = p;
        }
    }
    if (!file.isEmpty()) return file;
    if (!stock.isEmpty()) return stock;
    return remote;
}

void parseComponents(const QByteArray &data, const Catalog::Source &source, const QStringList &languages, QList<App> &out)
{
    QXmlStreamReader xml(data);
    QString origin;
    QString iconDir = source.iconDir;
    while (!xml.atEnd()) {
        if (xml.readNext() != QXmlStreamReader::StartElement) continue;
        if (xml.name() == "components"_L1) {
            origin = xml.attributes().value("origin"_L1).toString();
            if (source.kind == "package"_L1) iconDir = source.iconDir + u'/' + origin;
            continue;
        }
        if (xml.name() != "component"_L1) continue;
        const QString type = xml.attributes().value("type"_L1).toString();
        if (type != "desktop-application"_L1 && type != "desktop"_L1) {
            xml.skipCurrentElement();
            continue;
        }

        App app;
        Localized name, summary, developer;
        QString descBase, descLocal;
        QList<std::pair<int, QString>> cachedIcons;
        QString stockIcon, remoteIcon, pkgname, bundle, version;
        int depth = 1;
        while (depth > 0 && !xml.atEnd()) {
            const auto t = xml.readNext();
            if (t == QXmlStreamReader::EndElement) {
                --depth;
                continue;
            }
            if (t != QXmlStreamReader::StartElement) continue;
            ++depth;
            const auto tag = xml.name();
            const auto attrs = xml.attributes();
            const int score = langScore(attrs.value("xml:lang"_L1).toString(), languages);
            if (tag == "id"_L1 && depth == 2) {
                app.id = xml.readElementText().trimmed();
                --depth;
            } else if (tag == "name"_L1 && depth == 2) {
                name.offer(xml.readElementText().trimmed(), score);
                --depth;
            } else if (tag == "summary"_L1) {
                summary.offer(xml.readElementText().trimmed(), score);
                --depth;
            } else if (tag == "description"_L1 && depth == 2) {
                if (score < 0) {
                    xml.skipCurrentElement();
                } else if (score == 1000) {
                    readDescription(xml, languages, descBase, descLocal);
                } else {
                    QString ignored;
                    readDescription(xml, languages, descLocal, ignored);
                }
                --depth;
            } else if (tag == "developer_name"_L1) {
                developer.offer(xml.readElementText().trimmed(), score);
                --depth;
            } else if (tag == "developer"_L1) {
                // <developer><name>…</name></developer>
                int d = 1;
                while (d > 0 && !xml.atEnd()) {
                    const auto tt = xml.readNext();
                    if (tt == QXmlStreamReader::StartElement) {
                        if (xml.name() == "name"_L1) {
                            const int s = langScore(xml.attributes().value("xml:lang"_L1).toString(), languages);
                            developer.offer(xml.readElementText().trimmed(), s);
                        } else {
                            ++d;
                        }
                    } else if (tt == QXmlStreamReader::EndElement) {
                        --d;
                    }
                }
                --depth;
            } else if (tag == "icon"_L1) {
                const QString kind = attrs.value("type"_L1).toString();
                const int size = attrs.value("width"_L1).toInt();
                const bool scaled = attrs.value("scale"_L1).toInt() > 1;
                const QString v = xml.readElementText().trimmed();
                --depth;
                if (kind == "cached"_L1 && !scaled) cachedIcons.append({size, v});
                else if (kind == "stock"_L1) stockIcon = v;
                else if (kind == "remote"_L1 && remoteIcon.isEmpty()) remoteIcon = v;
            } else if (tag == "project_license"_L1) {
                app.license = xml.readElementText().trimmed();
                --depth;
            } else if (tag == "url"_L1) {
                const bool home = attrs.value("type"_L1) == "homepage"_L1;
                const QString v = xml.readElementText().trimmed();
                --depth;
                if (home) app.homepage = v;
            } else if (tag == "launchable"_L1) {
                const bool desktop = attrs.value("type"_L1) == "desktop-id"_L1;
                const QString v = xml.readElementText().trimmed();
                --depth;
                if (desktop && app.desktopId.isEmpty()) app.desktopId = v;
            } else if (tag == "category"_L1) {
                app.categories.append(xml.readElementText().trimmed());
                --depth;
            } else if (tag == "keyword"_L1) {
                const QString v = xml.readElementText().trimmed();
                --depth;
                if (score >= 0) app.keywords.append(v);
            } else if (tag == "pkgname"_L1) {
                pkgname = xml.readElementText().trimmed();
                --depth;
            } else if (tag == "bundle"_L1) {
                const bool flatpak = attrs.value("type"_L1) == "flatpak"_L1;
                const QString v = xml.readElementText().trimmed();
                --depth;
                if (flatpak) bundle = v;
            } else if (tag == "release"_L1) {
                qint64 ts = attrs.value("timestamp"_L1).toLongLong();
                if (!ts && attrs.hasAttribute("date"_L1)) {
                    ts = QDateTime::fromString(attrs.value("date"_L1).toString(), Qt::ISODate).toSecsSinceEpoch();
                }
                if (ts >= app.released) {
                    app.released = ts;
                    version = attrs.value("version"_L1).toString();
                }
            } else if (tag == "screenshot"_L1) {
                // the thumbnail closest to 752 px wide, and the source
                QString thumb, full;
                int thumbWidth = 0;
                int d = 1;
                while (d > 0 && !xml.atEnd()) {
                    const auto tt = xml.readNext();
                    if (tt == QXmlStreamReader::StartElement) {
                        if (xml.name() == "image"_L1) {
                            const auto a = xml.attributes();
                            const bool src = a.value("type"_L1) == "source"_L1;
                            const int w = a.value("width"_L1).toInt();
                            if (a.hasAttribute("xml:lang"_L1) && langScore(a.value("xml:lang"_L1).toString(), languages) < 0) {
                                xml.skipCurrentElement();
                                continue;
                            }
                            const QString v = xml.readElementText().trimmed();
                            if (src) full = v;
                            else if (!thumbWidth || std::abs(w - 752) < std::abs(thumbWidth - 752)) {
                                thumb = v;
                                thumbWidth = w;
                            }
                        } else {
                            ++d;
                        }
                    } else if (tt == QXmlStreamReader::EndElement) {
                        --d;
                    }
                }
                --depth;
                if (!full.isEmpty() || !thumb.isEmpty()) {
                    app.screenshots.append(thumb.isEmpty() ? full : thumb);
                    app.screenshotsFull.append(full.isEmpty() ? thumb : full);
                }
            }
        }

        if (app.id.isEmpty()) continue;
        if (app.id.endsWith(".desktop"_L1)) app.id.chop(8);
        app.name = name.text;
        app.summary = summary.text;
        app.developer = developer.text;
        app.description = descLocal.isEmpty() ? descBase : descLocal;
        app.icon = pickIcon(cachedIcons, stockIcon, remoteIcon, iconDir);
        if (app.name.isEmpty()) continue;

        Offer offer;
        offer.kind = source.kind;
        offer.version = version;
        if (source.kind == "flatpak"_L1) {
            // app/<id>/<arch>/<branch>
            const QStringList parts = bundle.split(u'/');
            offer.ref = parts.size() >= 2 ? parts.at(1) : app.id;
            offer.origin = QFileInfo(source.path).dir().path().section(u'/', -3, -3);
        } else {
            if (pkgname.isEmpty()) continue;
            offer.ref = pkgname;
            offer.origin = origin;
        }
        app.offers.append(offer);
        out.append(app);
    }
}

QString cacheFile()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/rebreeze-store/catalog.bin"_s;
}

QByteArray cacheKey(const QList<Catalog::Source> &sources, const QStringList &languages)
{
    QCryptographicHash h(QCryptographicHash::Sha1);
    h.addData(QByteArray::number(kCacheVersion));
    h.addData(languages.join(u',').toUtf8());
    for (const auto &s : sources) {
        const QFileInfo fi(s.path);
        h.addData(s.path.toUtf8());
        h.addData(QByteArray::number(fi.size()));
        h.addData(QByteArray::number(fi.lastModified().toMSecsSinceEpoch()));
    }
    return h.result();
}
}

QList<Catalog::Source> Catalog::sources()
{
    QList<Source> list;
    // Flatpak remotes, per user and system; a remote in both: the newer one
    QHash<QString, Source> remotes;
    const QStringList roots = {QDir::homePath() + u"/.local/share/flatpak/appstream"_s, u"/var/lib/flatpak/appstream"_s};
    for (const QString &root : roots) {
        const auto names = QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QString &remote : names) {
            const QString dir = root + u'/' + remote + u"/x86_64/active"_s;
            QString file = dir + u"/appstream.xml"_s;
            if (!QFile::exists(file)) file += u".gz"_s;
            if (!QFile::exists(file)) continue;
            const auto have = remotes.constFind(remote);
            if (have != remotes.constEnd() && QFileInfo(have->path).lastModified() >= QFileInfo(file).lastModified()) continue;
            remotes.insert(remote, {file, dir + u"/icons"_s, u"flatpak"_s});
        }
    }
    for (const auto &s : std::as_const(remotes)) list.append(s);
    // distribution packages
    const QDir xml(u"/usr/share/swcatalog/xml"_s);
    const auto files = xml.entryList({u"*.xml"_s, u"*.xml.gz"_s}, QDir::Files, QDir::Name);
    for (const QString &f : files) list.append({xml.filePath(f), u"/usr/share/swcatalog/icons"_s, u"package"_s});
    return list;
}

QList<App> Catalog::load(const QStringList &languages)
{
    const QList<Source> list = sources();
    const QByteArray key = cacheKey(list, languages);

    QFile cache(cacheFile());
    if (cache.open(QIODevice::ReadOnly)) {
        QDataStream in(&cache);
        QByteArray stored;
        in >> stored;
        if (stored == key) {
            QList<App> apps;
            in >> apps;
            if (in.status() == QDataStream::Ok) return apps;
        }
        cache.close();
    }

    // Flathub first: its texts and pictures are usually the richer ones
    QList<App> raw;
    for (const Source &s : list) {
        if (s.kind == "flatpak"_L1) parseComponents(readFile(s.path), s, languages, raw);
    }
    for (const Source &s : list) {
        if (s.kind == "package"_L1) parseComponents(readFile(s.path), s, languages, raw);
    }

    // one entry per app id, with all ways to get it
    QList<App> apps;
    QHash<QString, int> index;
    for (App &a : raw) {
        const auto it = index.constFind(a.id);
        if (it == index.constEnd()) {
            index.insert(a.id, apps.size());
            apps.append(std::move(a));
            continue;
        }
        App &have = apps[*it];
        for (const Offer &o : std::as_const(a.offers)) {
            bool dup = false;
            for (const Offer &h : std::as_const(have.offers))
                dup = dup || (h.kind == o.kind && h.origin == o.origin && h.ref == o.ref);
            if (!dup) have.offers.append(o);
        }
        auto fill = [](QString &mine, const QString &theirs) {
            if (mine.isEmpty()) mine = theirs;
        };
        fill(have.summary, a.summary);
        fill(have.description, a.description);
        fill(have.developer, a.developer);
        fill(have.license, a.license);
        fill(have.homepage, a.homepage);
        fill(have.desktopId, a.desktopId);
        if (have.icon.isEmpty() || (have.icon.startsWith("http"_L1) && !a.icon.startsWith("http"_L1))) have.icon = a.icon;
        if (have.categories.isEmpty()) have.categories = a.categories;
        if (have.screenshots.isEmpty()) {
            have.screenshots = a.screenshots;
            have.screenshotsFull = a.screenshotsFull;
        }
        have.released = std::max(have.released, a.released);
    }
    // the distribution package first: it fits the system best
    for (App &a : apps) {
        std::stable_sort(a.offers.begin(), a.offers.end(), [](const Offer &x, const Offer &y) {
            return x.kind == "package"_L1 && y.kind != "package"_L1;
        });
    }

    QDir().mkpath(QFileInfo(cacheFile()).path());
    if (cache.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        QDataStream outStream(&cache);
        outStream << key << apps;
    }
    return apps;
}

QString Catalog::mainCategory(const QString &c)
{
    static const QHash<QString, QString> map = {
        {u"AudioVideo"_s, u"multimedia"_s}, {u"Audio"_s, u"multimedia"_s},      {u"Video"_s, u"multimedia"_s},
        {u"Development"_s, u"development"_s}, {u"Education"_s, u"education"_s}, {u"Game"_s, u"games"_s},
        {u"Graphics"_s, u"graphics"_s},       {u"Network"_s, u"internet"_s},     {u"Office"_s, u"office"_s},
        {u"Science"_s, u"science"_s},         {u"System"_s, u"system"_s},        {u"Settings"_s, u"system"_s},
        {u"Utility"_s, u"utilities"_s},
    };
    return map.value(c);
}
