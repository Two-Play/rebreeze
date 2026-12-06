/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "kwintools.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedString>
#include <QCollator>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <QXmlStreamReader>

using namespace Qt::Literals::StringLiterals;

REBREEZE_SINGLETON(KWinTools)

KWinTools::KWinTools(QObject *parent)
    : QObject(parent)
{
}

namespace
{
// the KPlugin part of a package's metadata.json and the whole object
struct Package {
    QString id;
    QString dir;
    QJsonObject root;
    QJsonObject plugin;
    bool user = false;
};

QString local(const QJsonObject &plugin, const QString &key)
{
    const QString lang = QLocale().name().section(u'_', 0, 0);
    const QString full = QLocale().name();
    return plugin.value(key + u'[' + full + u']').toString(plugin.value(key + u'[' + lang + u']').toString(plugin.value(key).toString()));
}

// packages below <data>/<sub>/<id>/metadata.json, the user's first (it wins)
QList<Package> packages(const QString &sub)
{
    QList<Package> out;
    QSet<QString> seen;
    const QString userBase = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u'/' + sub;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, sub, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            QFile meta(fi.absoluteFilePath() + u"/metadata.json"_s);
            if (!meta.open(QIODevice::ReadOnly)) {
                continue;
            }
            Package p;
            p.root = QJsonDocument::fromJson(meta.readAll()).object();
            p.plugin = p.root.value(u"KPlugin"_s).toObject();
            p.id = p.plugin.value(u"Id"_s).toString(fi.fileName());
            if (seen.contains(p.id)) {
                continue;
            }
            seen.insert(p.id);
            p.dir = fi.absoluteFilePath();
            p.user = QDir(base).canonicalPath() == QDir(userBase).canonicalPath();
            out << p;
        }
    }
    return out;
}

// metadata values may be booleans or the text "true"
bool truthy(const QJsonValue &v)
{
    return v.isBool() ? v.toBool() : v.toString().compare(u"true"_s, Qt::CaseInsensitive) == 0;
}

QString name(const Package &p)
{
    const QString n = local(p.plugin, u"Name"_s);
    return n.isEmpty() ? p.id : n;
}

void sortByText(QVariantList &list, const QString &key)
{
    QCollator coll;
    coll.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(list.begin(), list.end(), [&](const QVariant &a, const QVariant &b) {
        return coll.compare(a.toMap().value(key).toString(), b.toMap().value(key).toString()) < 0;
    });
}

QString clean(QString label)
{
    label.remove(u'&');
    label = label.trimmed();
    if (label.endsWith(u':')) {
        label.chop(1);
    }
    return label;
}

// "WindowGap" → "Window gap"
QString fromKey(const QString &key)
{
    QString out;
    for (int i = 0; i < key.size(); ++i) {
        const QChar c = key.at(i);
        if (i > 0 && c.isUpper() && key.at(i - 1).isLower()) {
            out += u' ';
            out += c.toLower();
        } else {
            out += c;
        }
    }
    return out;
}

// labels of kcfg_ widgets in a Qt Designer file: the text of a check box,
// a label that is its buddy, or the label in the same row of a form
QVariantMap uiLabels(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    struct Widget {
        QString cls, name, text, tip, buddy;
        int layout = -1, row = -1, col = -1;
    };
    QList<Widget> widgets;
    QList<int> widgetStack;   // indexes into widgets
    QList<int> layoutStack;   // layout ids
    QList<QPair<int, int>> itemStack;   // row, column
    int layouts = 0;
    QString property;
    QXmlStreamReader xml(&file);
    while (!xml.atEnd()) {
        xml.readNext();
        const QString tag = xml.name().toString();
        if (xml.isStartElement()) {
            if (tag == u"layout") {
                layoutStack << layouts++;
            } else if (tag == u"item") {
                const auto a = xml.attributes();
                itemStack << qMakePair(a.hasAttribute(u"row"_s) ? a.value(u"row"_s).toInt() : -1,
                                       a.hasAttribute(u"column"_s) ? a.value(u"column"_s).toInt() : -1);
            } else if (tag == u"widget") {
                Widget w;
                w.cls = xml.attributes().value(u"class"_s).toString();
                w.name = xml.attributes().value(u"name"_s).toString();
                w.layout = layoutStack.isEmpty() ? -1 : layoutStack.last();
                if (!itemStack.isEmpty()) {
                    w.row = itemStack.last().first;
                    w.col = itemStack.last().second;
                }
                widgets << w;
                widgetStack << widgets.size() - 1;
            } else if (tag == u"property") {
                property = xml.attributes().value(u"name"_s).toString();
            } else if ((tag == u"string" || tag == u"cstring") && !widgetStack.isEmpty() && !property.isEmpty()) {
                const QString text = xml.readElementText();
                Widget &w = widgets[widgetStack.last()];
                if (property == u"text" || property == u"title") {
                    w.text = text;
                } else if (property == u"toolTip" || property == u"whatsThis" || property == u"placeholderText") {
                    if (w.tip.isEmpty()) {
                        w.tip = text;
                    }
                } else if (property == u"buddy") {
                    w.buddy = text;
                }
            }
        } else if (xml.isEndElement()) {
            if (tag == u"layout" && !layoutStack.isEmpty()) {
                layoutStack.removeLast();
            } else if (tag == u"item" && !itemStack.isEmpty()) {
                itemStack.removeLast();
            } else if (tag == u"widget" && !widgetStack.isEmpty()) {
                widgetStack.removeLast();
            } else if (tag == u"property") {
                property.clear();
            }
        }
    }
    QVariantMap out;
    for (const Widget &w : std::as_const(widgets)) {
        if (!w.name.startsWith(u"kcfg_"_s)) {
            continue;
        }
        const QString key = w.name.mid(5);
        QString label;
        if (!w.text.isEmpty() && (w.cls == u"QCheckBox" || w.cls == u"QRadioButton" || w.cls == u"QGroupBox")) {
            label = w.text;
        }
        for (const Widget &l : std::as_const(widgets)) {
            if (!label.isEmpty()) {
                break;
            }
            if (l.cls == u"QLabel" && l.buddy == w.name) {
                label = l.text;
            }
        }
        for (const Widget &l : std::as_const(widgets)) {
            if (!label.isEmpty()) {
                break;
            }
            if (l.cls == u"QLabel" && w.row >= 0 && l.layout == w.layout && l.row == w.row && l.col == 0 && w.col > 0) {
                label = l.text;
            }
        }
        out.insert(key, QVariantMap{{u"label"_s, clean(label)}, {u"hint"_s, w.tip}});
    }
    return out;
}

QString packageDir(const QString &sub, const QString &id)
{
    for (const Package &p : packages(sub)) {
        if (p.id == id) {
            return p.dir;
        }
    }
    return {};
}
}

QVariantList KWinTools::tabboxLayouts() const
{
    QVariantList out;
    for (const Package &p : packages(u"kwin/tabbox"_s)) {
        out << QVariantMap{{u"value"_s, p.id}, {u"text"_s, name(p)}, {u"path"_s, p.dir}};
    }
    // global themes may bring a switcher of their own
    for (const Package &p : packages(u"plasma/look-and-feel"_s)) {
        const QString path = p.dir + u"/contents/windowswitcher"_s;
        if (QFile::exists(path + u"/WindowSwitcher.qml"_s)) {
            out << QVariantMap{{u"value"_s, p.id}, {u"text"_s, name(p)}, {u"path"_s, path}};
        }
    }
    sortByText(out, u"text"_s);
    return out;
}

QVariantList KWinTools::desktopAnimations() const
{
    QVariantList out;
    auto add = [&](const QJsonObject &plugin, const QString &fallbackId) {
        if (plugin.value(u"Category"_s).toString() != u"Virtual Desktop Switching Animation") {
            return;
        }
        const QString id = plugin.value(u"Id"_s).toString(fallbackId);
        const QString n = local(plugin, u"Name"_s);
        out << QVariantMap{{u"id"_s, id}, {u"name"_s, n.isEmpty() ? id : n}, {u"byDefault"_s, truthy(plugin.value(u"EnabledByDefault"_s))}};
    };
    // effects built into KWin describe themselves in builtin-effects/*.json
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"kwin/builtin-effects"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList({u"*.json"_s}, QDir::Files, QDir::Name)) {
            QFile f(fi.absoluteFilePath());
            if (seen.contains(fi.baseName()) || !f.open(QIODevice::ReadOnly)) {
                continue;
            }
            seen.insert(fi.baseName());
            add(QJsonDocument::fromJson(f.readAll()).object().value(u"KPlugin"_s).toObject(), fi.baseName());
        }
    }
    for (const Package &p : packages(u"kwin/effects"_s)) {
        if (!seen.contains(p.id)) {
            add(p.plugin, p.id);
        }
    }
    sortByText(out, u"name"_s);
    return out;
}

QVariantList KWinTools::edgePackages() const
{
    QVariantList out;
    for (const Package &p : packages(u"kwin/scripts"_s)) {
        if (truthy(p.root.value(u"X-KWin-Border-Activate"_s))) {
            out << QVariantMap{{u"id"_s, p.id}, {u"name"_s, name(p)}, {u"kind"_s, u"script"_s}, {u"byDefault"_s, truthy(p.plugin.value(u"EnabledByDefault"_s))}};
        }
    }
    for (const Package &p : packages(u"kwin/effects"_s)) {
        if (truthy(p.root.value(u"X-KWin-Border-Activate"_s))) {
            out << QVariantMap{{u"id"_s, p.id}, {u"name"_s, name(p)}, {u"kind"_s, u"effect"_s}, {u"byDefault"_s, truthy(p.plugin.value(u"EnabledByDefault"_s))}};
        }
    }
    sortByText(out, u"name"_s);
    return out;
}

QVariantList KWinTools::scripts() const
{
    QVariantList out;
    for (const Package &p : packages(u"kwin/scripts"_s)) {
        QStringList authors;
        for (const QJsonValue &a : p.plugin.value(u"Authors"_s).toArray()) {
            const QString n = local(a.toObject(), u"Name"_s);
            if (!n.isEmpty()) {
                authors << n;
            }
        }
        out << QVariantMap{{u"id"_s, p.id},
                           {u"name"_s, name(p)},
                           {u"description"_s, local(p.plugin, u"Description"_s)},
                           {u"icon"_s, p.plugin.value(u"Icon"_s).toString()},
                           {u"byDefault"_s, truthy(p.plugin.value(u"EnabledByDefault"_s))},
                           {u"user"_s, p.user},
                           {u"hasConfig"_s, QFile::exists(p.dir + u"/contents/config/main.xml"_s)},
                           {u"version"_s, p.plugin.value(u"Version"_s).toString()},
                           {u"authors"_s, authors.join(u", "_s)},
                           {u"website"_s, p.plugin.value(u"Website"_s).toString()},
                           {u"license"_s, p.plugin.value(u"License"_s).toString()}};
    }
    sortByText(out, u"name"_s);
    return out;
}

QVariantList KWinTools::scriptOptions(const QString &id) const
{
    return packageOptions(packageDir(u"kwin/scripts"_s, id));
}

QVariantList KWinTools::effectOptions(const QString &id) const
{
    return packageOptions(packageDir(u"kwin/effects"_s, id));
}

QVariantList KWinTools::packageOptions(const QString &dir) const
{
    QFile file(dir + u"/contents/config/main.xml"_s);
    if (dir.isEmpty() || !file.open(QIODevice::ReadOnly)) {
        return {};
    }
    const QVariantMap labels = uiLabels(dir + u"/contents/ui/config.ui"_s);
    // a small KConfigXT reader (QtXml is not linked)
    QVariantList out;
    QXmlStreamReader xml(&file);
    QVariantMap entry;
    QVariantList choices;
    QString choiceName;
    while (!xml.atEnd()) {
        xml.readNext();
        const QString tag = xml.name().toString();
        if (xml.isStartElement()) {
            if (tag == u"entry") {
                entry.clear();
                choices.clear();
                const auto a = xml.attributes();
                const QString key = a.hasAttribute(u"key"_s) ? a.value(u"key"_s).toString() : a.value(u"name"_s).toString();
                QString type = a.value(u"type"_s).toString();
                if (!type.isEmpty()) {
                    type[0] = type[0].toUpper();   // "bool" → "Bool"
                }
                if (type == u"Stringlist") {
                    type = u"StringList"_s;
                }
                entry.insert(u"key"_s, key);
                entry.insert(u"type"_s, type);
            } else if (tag == u"choice") {
                choiceName = xml.attributes().value(u"name"_s).toString();
                choices << QVariantMap{{u"value"_s, choiceName}, {u"text"_s, choiceName}};
            } else if (tag == u"label" || tag == u"whatsthis" || tag == u"tooltip") {
                const QString text = xml.readElementText().simplified();
                if (!choiceName.isEmpty() && tag == u"label" && !choices.isEmpty()) {
                    QVariantMap c = choices.last().toMap();
                    c.insert(u"text"_s, text);
                    choices.last() = c;
                } else if (!entry.isEmpty()) {
                    entry.insert(tag == u"label" ? u"label"_s : u"hint"_s, text);
                }
            } else if ((tag == u"default" || tag == u"min" || tag == u"max") && !entry.isEmpty()) {
                entry.insert(tag == u"default" ? u"def"_s : tag, xml.readElementText().trimmed());
            }
        } else if (xml.isEndElement()) {
            if (tag == u"choice") {
                choiceName.clear();
            } else if (tag == u"entry" && !entry.isEmpty()) {
                if (!choices.isEmpty()) {
                    entry.insert(u"choices"_s, choices);
                }
                const QString key = entry.value(u"key"_s).toString();
                const QVariantMap ui = labels.value(key).toMap();
                if (!ui.value(u"label"_s).toString().isEmpty()) {
                    entry.insert(u"label"_s, ui.value(u"label"_s));
                }
                if (entry.value(u"hint"_s).toString().isEmpty() && !ui.value(u"hint"_s).toString().isEmpty()) {
                    entry.insert(u"hint"_s, ui.value(u"hint"_s));
                }
                if (entry.value(u"label"_s).toString().isEmpty()) {
                    entry.insert(u"label"_s, fromKey(key));
                }
                out << entry;
                entry.clear();
            }
        }
    }
    return out;
}

QString KWinTools::installScript(const QString &file)
{
    const QString path = file.startsWith(u"file:"_s) ? QUrl(file).toLocalFile() : file;
    if (!QFile::exists(path)) {
        return i18n("The file does not exist.");
    }
    QProcess p;
    p.setProcessChannelMode(QProcess::MergedChannels);
    // the same package tool KDE's module uses (KPackage), so the script
    // lands in ~/.local/share/kwin/scripts like there
    p.start(u"kpackagetool6"_s, {u"--type"_s, u"KWin/Script"_s, u"--install"_s, path});
    if (!p.waitForFinished(30000) || p.exitCode() != 0) {
        const QString msg = QString::fromUtf8(p.readAll()).trimmed();
        return msg.isEmpty() ? i18n("The script could not be installed.") : msg;
    }
    return {};
}

QString KWinTools::removeScript(const QString &id)
{
    QProcess p;
    p.setProcessChannelMode(QProcess::MergedChannels);
    p.start(u"kpackagetool6"_s, {u"--type"_s, u"KWin/Script"_s, u"--remove"_s, id});
    if (!p.waitForFinished(30000) || p.exitCode() != 0) {
        const QString msg = QString::fromUtf8(p.readAll()).trimmed();
        return msg.isEmpty() ? i18n("The script could not be removed.") : msg;
    }
    return {};
}

namespace
{
QVariantMap groupMap(const KConfigGroup &g)
{
    QVariantMap out;
    const QMap<QString, QString> entries = g.entryMap();
    for (auto it = entries.cbegin(); it != entries.cend(); ++it) {
        out.insert(it.key(), it.value());
    }
    return out;
}

void writeGroup(KConfigGroup &g, const QVariantMap &values)
{
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        const QVariant &v = it.value();
        if (!v.isValid() || v.isNull()) {
            continue;
        }
        if (v.typeId() == QMetaType::QVariantList || v.typeId() == QMetaType::QStringList) {
            g.writeEntry(it.key(), v.toStringList());
        } else if (v.typeId() == QMetaType::Double && v.toDouble() == qRound(v.toDouble())) {
            g.writeEntry(it.key(), qRound(v.toDouble()));
        } else {
            g.writeEntry(it.key(), v);
        }
    }
}
}

QVariantMap KWinTools::readRules() const
{
    KConfig config(u"kwinrulesrc"_s, KConfig::NoGlobals);
    const KConfigGroup general = config.group(u"General"_s);
    // KWin 6.8 keeps the list as "Order", older versions as "rules"
    QStringList order = general.readEntry("Order", QStringList());
    if (order.isEmpty()) {
        order = general.readEntry("rules", QStringList());
    }
    if (order.isEmpty()) {
        // very old files: groups "1" … "count"
        const int count = general.readEntry("count", 0);
        for (int i = 1; i <= count; ++i) {
            order << QString::number(i);
        }
    }
    QVariantMap rules;
    QStringList existing;
    for (const QString &id : std::as_const(order)) {
        if (!id.isEmpty() && config.hasGroup(id)) {
            rules.insert(id, groupMap(config.group(id)));
            existing << id;
        }
    }
    return {{u"order"_s, existing}, {u"rules"_s, rules}};
}

void KWinTools::writeRules(const QStringList &order, const QVariantMap &rules)
{
    KConfig config(u"kwinrulesrc"_s, KConfig::NoGlobals);
    for (const QString &g : config.groupList()) {
        config.deleteGroup(g, KConfig::Notify);
    }
    KConfigGroup general = config.group(u"General"_s);
    general.writeEntry("Order", order, KConfig::Notify);
    general.writeEntry("rules", order, KConfig::Notify);
    general.writeEntry("count", order.size(), KConfig::Notify);
    for (const QString &id : order) {
        KConfigGroup g = config.group(id);
        writeGroup(g, rules.value(id).toMap());
    }
    config.sync();
}

QVariantList KWinTools::readRulesFile(const QString &file) const
{
    const QString path = file.startsWith(u"file:"_s) ? QUrl(file).toLocalFile() : file;
    QVariantList out;
    if (!QFile::exists(path)) {
        return out;
    }
    KConfig config(path, KConfig::SimpleConfig);
    for (const QString &g : config.groupList()) {
        if (g == u"General") {
            continue;
        }
        const QVariantMap rule = groupMap(config.group(g));
        if (!rule.isEmpty()) {
            out << rule;
        }
    }
    return out;
}

bool KWinTools::writeRulesFile(const QString &file, const QVariantList &rules) const
{
    const QString path = file.startsWith(u"file:"_s) ? QUrl(file).toLocalFile() : file;
    QFile::remove(path);
    KConfig config(path, KConfig::SimpleConfig);
    QSet<QString> used;
    for (const QVariant &r : rules) {
        const QVariantMap rule = r.toMap();
        // like KDE: one group per rule, named after its description
        QString name = rule.value(u"Description"_s).toString();
        if (name.isEmpty()) {
            name = u"Rule"_s;
        }
        QString unique = name;
        for (int i = 2; used.contains(unique); ++i) {
            unique = name + u' ' + QString::number(i);
        }
        used.insert(unique);
        KConfigGroup g = config.group(unique);
        writeGroup(g, rule);
    }
    return config.sync();
}

void KWinTools::queryWindow()
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.KWin"_s, u"/KWin"_s, u"org.kde.KWin"_s, u"queryWindowInfo"_s);
    // KWin answers once the user clicked a window: wait long enough
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 120000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        QDBusPendingReply<QVariantMap> reply = *watcher;
        if (reply.isError()) {
            Q_EMIT windowError(reply.error().name() == u"org.kde.KWin.Error.UserCancel" ? QString() : reply.error().message());
            return;
        }
        QVariantMap info = reply.value();
        for (auto it = info.begin(); it != info.end(); ++it) {
            if (it.value().canConvert<QDBusVariant>()) {
                it.value() = it.value().value<QDBusVariant>().variant();
            }
        }
        Q_EMIT windowInfo(info);
    });
}
