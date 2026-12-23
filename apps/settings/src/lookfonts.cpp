/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "lookfonts.h"
#include "registry.h"

#include <KLocalizedString>

#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFont>
#include <QFontDatabase>
#include <QFontMetrics>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QPrintDialog>
#include <QPrinter>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>

#include <algorithm>
#include <cmath>
#include <memory>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(LookFonts)

static const auto Service = u"org.kde.fontinst"_s;
static const auto Path = u"/FontInst"_s;
static const auto Iface = u"org.kde.fontinst"_s;

LookFonts::LookFonts(QObject *parent)
    : QObject(parent)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(Service, Path, Iface, u"fontList"_s, this, SLOT(onFontList(QDBusMessage)));
    bus.connect(Service, Path, Iface, u"status"_s, this, SLOT(onStatus(QDBusMessage)));
    // fonts installed by another program (kfontview, Dolphin)
    bus.connect(Service, Path, Iface, u"fontsAdded"_s, this, SLOT(onChanged()));
    bus.connect(Service, Path, Iface, u"fontsRemoved"_s, this, SLOT(onChanged()));
}

// ---- font strings ---------------------------------------------------------

QVariantMap LookFonts::fontInfo(const QString &text) const
{
    QFont f;
    f.fromString(text);
    QString style = f.styleName();
    if (style.isEmpty()) {
        // old strings without a style name: the nearest one of the family
        style = QFontDatabase::styleString(f);
    }
    return {{u"family"_s, f.family()},
            {u"size"_s, f.pointSizeF() > 0 ? f.pointSizeF() : 10.0},
            {u"style"_s, style},
            {u"weight"_s, f.weight()},
            {u"italic"_s, f.italic()}};
}

QString LookFonts::fontString(const QString &family, double size, const QString &style) const
{
    QFont f(family);
    f.setPointSizeF(size);
    if (!style.isEmpty()) {
        // weight and slant from the style, so apps that ignore the style
        // name still get bold or italic
        f.setWeight(QFont::Weight(QFontDatabase::weight(family, style)));
        f.setItalic(QFontDatabase::italic(family, style));
        f.setStyleName(style);
    }
    return f.toString();
}

QStringList LookFonts::styles(const QString &family) const
{
    return QFontDatabase::styles(family);
}

// ---- fonts.conf -----------------------------------------------------------
// A small tree of the file, so rules KDE does not manage stay untouched.

namespace
{
struct Node {
    enum Kind { Element, Text, Comment, Other } kind = Element;
    QString name;
    QXmlStreamAttributes attrs;
    QString text;
    std::vector<std::unique_ptr<Node>> children;

    QList<Node *> elements(const QString &n = {}) const
    {
        QList<Node *> out;
        for (const auto &c : children) {
            if (c->kind == Element && (n.isEmpty() || c->name == n)) {
                out << c.get();
            }
        }
        return out;
    }
    QString innerText() const
    {
        QString t;
        for (const auto &c : children) {
            t += c->kind == Text ? c->text : c->innerText();
        }
        return t.trimmed();
    }
    Node *add(const QString &n, const QList<std::pair<QString, QString>> &a = {}, const QString &t = {})
    {
        auto c = std::make_unique<Node>();
        c->name = n;
        for (const auto &[k, v] : a) {
            c->attrs.append(k, v);
        }
        if (!t.isNull()) {
            auto tn = std::make_unique<Node>();
            tn->kind = Text;
            tn->text = t;
            c->children.push_back(std::move(tn));
        }
        children.push_back(std::move(c));
        return children.back().get();
    }
};

// ok (when given) is false if the file exists but cannot be read as XML
std::unique_ptr<Node> parse(const QString &path, bool *ok = nullptr)
{
    if (ok) *ok = true;
    auto root = std::make_unique<Node>();
    root->name = u"fontconfig"_s;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        if (ok && file.exists()) *ok = false;
        return root;
    }
    QXmlStreamReader xml(&file);
    QList<Node *> stack;
    while (!xml.atEnd()) {
        xml.readNext();
        if (xml.isStartElement()) {
            Node *n;
            if (stack.isEmpty()) {
                n = root.get();
                n->name = xml.name().toString();
            } else {
                stack.last()->children.push_back(std::make_unique<Node>());
                n = stack.last()->children.back().get();
                n->name = xml.name().toString();
            }
            n->attrs = xml.attributes();
            stack << n;
        } else if (xml.isEndElement()) {
            if (!stack.isEmpty()) {
                stack.removeLast();
            }
        } else if ((xml.isCharacters() && !xml.isWhitespace()) || xml.isComment()) {
            if (stack.isEmpty()) {
                continue;
            }
            auto c = std::make_unique<Node>();
            c->kind = xml.isComment() ? Node::Comment : Node::Text;
            c->text = xml.text().toString();
            stack.last()->children.push_back(std::move(c));
        }
    }
    if (xml.hasError() && ok) *ok = false;
    return root;
}

void writeNode(QXmlStreamWriter &w, const Node &n)
{
    if (n.kind == Node::Text) {
        w.writeCharacters(n.text);
        return;
    }
    if (n.kind == Node::Comment) {
        w.writeComment(n.text);
        return;
    }
    // short elements with only text on one line (<bool>true</bool>)
    if (n.children.size() == 1 && n.children.front()->kind == Node::Text) {
        w.writeStartElement(n.name);
        w.writeAttributes(n.attrs);
        w.writeCharacters(n.children.front()->text);
        w.writeEndElement();
        return;
    }
    w.writeStartElement(n.name);
    w.writeAttributes(n.attrs);
    for (const auto &c : n.children) {
        writeNode(w, *c);
    }
    w.writeEndElement();
}

const QStringList ManagedEdits{u"antialias"_s, u"rgba"_s, u"hintstyle"_s, u"hinting"_s};

// what kind of rule KDE's module writes this match is: the edited name,
// "exclude" for a size range without anti-aliasing, "" for any other
QString managedKind(const Node *match)
{
    if (match->name != u"match"_s || match->attrs.value(u"target"_s) != u"font"_s) {
        return {};
    }
    const auto edits = match->elements(u"edit"_s);
    const auto tests = match->elements(u"test"_s);
    if (edits.size() != 1 || match->elements().size() != edits.size() + tests.size()) {
        return {};
    }
    const QString name = edits.first()->attrs.value(u"name"_s).toString();
    if (tests.isEmpty()) {
        return ManagedEdits.contains(name) ? name : QString();
    }
    if (name != u"antialias"_s) {
        return {};
    }
    for (const Node *t : tests) {
        const QString tn = t->attrs.value(u"name"_s).toString();
        if (tn != u"size"_s && tn != u"pixelsize"_s) {
            return {};
        }
    }
    return u"exclude"_s;
}
}

QString LookFonts::fontsConfPath() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/fontconfig/fonts.conf"_s;
}

QVariantMap LookFonts::rendering() const
{
    QVariantMap out{{u"antialias"_s, QString()},
                    {u"subPixel"_s, QString()},
                    {u"hintStyle"_s, QString()},
                    {u"exclude"_s, false},
                    {u"excludeFrom"_s, 8},
                    {u"excludeTo"_s, 15}};
    const auto root = parse(fontsConfPath());
    for (const Node *m : root->elements(u"match"_s)) {
        const QString kind = managedKind(m);
        if (kind.isEmpty()) {
            continue;
        }
        const Node *edit = m->elements(u"edit"_s).first();
        const QString value = edit->innerText();
        if (kind == u"antialias"_s) {
            out[u"antialias"_s] = value;
        } else if (kind == u"rgba"_s) {
            out[u"subPixel"_s] = value;
        } else if (kind == u"hintstyle"_s) {
            out[u"hintStyle"_s] = value;
        } else if (kind == u"exclude"_s) {
            // the point range (the pixel one is derived from it)
            bool points = false;
            for (const Node *t : m->elements(u"test"_s)) {
                if (t->attrs.value(u"name"_s) != u"size"_s) {
                    continue;
                }
                points = true;
                const QString cmp = t->attrs.value(u"compare"_s).toString();
                const double v = t->innerText().toDouble();
                if (cmp.startsWith(u"more"_s)) {
                    out[u"excludeFrom"_s] = qRound(v);
                } else if (cmp.startsWith(u"less"_s)) {
                    out[u"excludeTo"_s] = qRound(v);
                }
            }
            if (points) {
                out[u"exclude"_s] = true;
            }
        }
    }
    return out;
}

void LookFonts::setRendering(const QVariantMap &changes)
{
    QVariantMap s = rendering();
    for (auto it = changes.cbegin(); it != changes.cend(); ++it) {
        s[it.key()] = it.value();
    }
    const QString path = fontsConfPath();
    bool readable = true;
    auto root = parse(path, &readable);
    // a file we cannot read completely would lose the user's own rules
    if (!readable) {
        return;
    }
    if (QFile::exists(path)) {
        // one copy of the file as it was before the first change of this kind
        const QString backup = path + u".rebreeze-backup"_s;
        if (!QFile::exists(backup)) QFile::copy(path, backup);
    }
    // drop the rules KDE manages, then write them again from s
    std::erase_if(root->children, [](const std::unique_ptr<Node> &c) {
        return c->kind == Node::Element && !managedKind(c.get()).isEmpty();
    });
    const auto assign = [&](const QString &name, const QString &type, const QString &value) {
        Node *m = root->add(u"match"_s, {{u"target"_s, u"font"_s}});
        Node *e = m->add(u"edit"_s, {{u"name"_s, name}, {u"mode"_s, u"assign"_s}});
        e->add(type, {}, value);
    };
    const QString subPixel = s.value(u"subPixel"_s).toString();
    if (!subPixel.isEmpty()) {
        assign(u"rgba"_s, u"const"_s, subPixel);
    }
    const QString hint = s.value(u"hintStyle"_s).toString();
    if (!hint.isEmpty()) {
        // like KXftConfig: no hinting at all for "hintnone"
        assign(u"hintstyle"_s, u"const"_s, hint);
        assign(u"hinting"_s, u"bool"_s, hint == u"hintnone"_s ? u"false"_s : u"true"_s);
    }
    const QString aa = s.value(u"antialias"_s).toString();
    if (!aa.isEmpty()) {
        assign(u"antialias"_s, u"bool"_s, aa);
    }
    if (s.value(u"exclude"_s).toBool()) {
        const double from = s.value(u"excludeFrom"_s).toDouble();
        const double to = s.value(u"excludeTo"_s).toDouble();
        // in points, and in pixels at 96 DPI for fonts that only know those
        for (const auto &[name, factor] : {std::pair{u"size"_s, 1.0}, std::pair{u"pixelsize"_s, 96.0 / 72.0}}) {
            Node *m = root->add(u"match"_s, {{u"target"_s, u"font"_s}});
            m->add(u"test"_s, {{u"qual"_s, u"any"_s}, {u"name"_s, name}, {u"compare"_s, u"more_eq"_s}})->add(u"double"_s, {}, QString::number(qRound(from * factor)));
            m->add(u"test"_s, {{u"qual"_s, u"any"_s}, {u"name"_s, name}, {u"compare"_s, u"less_eq"_s}})->add(u"double"_s, {}, QString::number(qRound(to * factor)));
            m->add(u"edit"_s, {{u"name"_s, u"antialias"_s}, {u"mode"_s, u"assign"_s}})->add(u"bool"_s, {}, u"false"_s);
        }
    }
    if (root->children.empty() && !QFile::exists(path)) {
        return;
    }
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        return;
    }
    QXmlStreamWriter w(&file);
    w.setAutoFormatting(true);
    w.setAutoFormattingIndent(1);
    w.writeStartDocument();
    w.writeDTD(u"<!DOCTYPE fontconfig SYSTEM \"fonts.dtd\">"_s);
    writeNode(w, *root);
    w.writeEndDocument();
    file.commit();
}

// ---- installed fonts ------------------------------------------------------

namespace
{
// fontconfig's weight, width and slant packed into one number by kfontinst
QString styleName(quint32 value, int *weight, bool *italic)
{
    const int fcWeight = (value >> 16) & 0xff;
    const int fcWidth = (value >> 8) & 0xff;
    const int fcSlant = value & 0xff;
    struct W {
        int fc;
        int qt;
        QString name;
    };
    const QList<W> weights{{0, 100, i18n("Thin")},      {40, 200, i18n("Extra Light")}, {50, 300, i18n("Light")},
                           {55, 350, i18n("Semi Light")}, {75, 380, i18n("Book")},       {80, 400, i18n("Regular")},
                           {100, 500, i18n("Medium")},  {180, 600, i18n("Semi Bold")},  {200, 700, i18n("Bold")},
                           {205, 800, i18n("Extra Bold")}, {210, 900, i18n("Black")}};
    W best = weights[5];
    for (const W &w : weights) {
        if (std::abs(w.fc - fcWeight) < std::abs(best.fc - fcWeight)) {
            best = w;
        }
    }
    *weight = best.qt;
    *italic = fcSlant != 0;
    QStringList parts;
    static const QHash<int, QString> widths{{50, i18n("Ultra Condensed")}, {63, i18n("Extra Condensed")}, {75, i18n("Condensed")},
                                            {87, i18n("Semi Condensed")},  {113, i18n("Semi Expanded")},  {125, i18n("Expanded")},
                                            {150, i18n("Extra Expanded")}, {200, i18n("Ultra Expanded")}};
    if (widths.contains(fcWidth)) {
        parts << widths.value(fcWidth);
    }
    if (best.fc != 80 || fcSlant == 0) {
        parts << best.name;
    }
    if (fcSlant >= 110) {
        parts << i18n("Oblique");
    } else if (fcSlant > 0) {
        parts << i18n("Italic");
    }
    return parts.join(u' ');
}
}

void LookFonts::reload()
{
    m_loading = true;
    Q_EMIT loadingChanged();
    QDBusMessage msg = QDBusMessage::createMethodCall(Service, Path, Iface, u"list"_s);
    msg << 3 << int(QCoreApplication::applicationPid());   // personal and system folder
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w]() {
        w->deleteLater();
        if (w->isError()) {
            m_loading = false;
            Q_EMIT loadingChanged();
        }
    });
}

void LookFonts::onFontList(const QDBusMessage &msg)
{
    const QVariantList args = msg.arguments();
    if (args.size() < 2 || args[0].toInt() != QCoreApplication::applicationPid()) {
        return;
    }
    // a(b a(s a(u b t a(s s i)))): per folder (system?) the families
    QVariantList out;
    const QDBusArgument folders = args[1].value<QDBusArgument>();
    folders.beginArray();
    while (!folders.atEnd()) {
        folders.beginStructure();
        bool system;
        folders >> system;
        folders.beginArray();
        while (!folders.atEnd()) {
            folders.beginStructure();
            QString family;
            folders >> family;
            QVariantList styles;
            int enabled = 0;
            folders.beginArray();
            while (!folders.atEnd()) {
                folders.beginStructure();
                quint32 value;
                bool scalable;
                qulonglong writingSystems;
                folders >> value >> scalable >> writingSystems;
                QStringList files;
                QString foundry;
                bool on = false;
                folders.beginArray();
                while (!folders.atEnd()) {
                    folders.beginStructure();
                    QString path;
                    QString fnd;
                    int index;
                    folders >> path >> fnd >> index;
                    folders.endStructure();
                    files << path;
                    foundry = fnd;
                    // kfontinst disables a font by hiding its file (".name")
                    if (!QFileInfo(path).fileName().startsWith(u'.')) {
                        on = true;
                    }
                }
                folders.endArray();
                folders.endStructure();
                int weight;
                bool italic;
                const QString name = styleName(value, &weight, &italic);
                enabled += on ? 1 : 0;
                styles << QVariantMap{{u"value"_s, value},
                                      {u"name"_s, name},
                                      {u"weight"_s, weight},
                                      {u"italic"_s, italic},
                                      {u"scalable"_s, scalable},
                                      {u"enabled"_s, on},
                                      {u"files"_s, files},
                                      {u"foundry"_s, foundry}};
            }
            folders.endArray();
            folders.endStructure();
            std::sort(styles.begin(), styles.end(), [](const QVariant &a, const QVariant &b) {
                return a.toMap().value(u"value"_s).toUInt() < b.toMap().value(u"value"_s).toUInt();
            });
            out << QVariantMap{{u"name"_s, family},
                               {u"system"_s, system},
                               {u"styles"_s, styles},
                               {u"enabled"_s, enabled == 0 ? 0 : enabled == styles.size() ? 2 : 1}};
        }
        folders.endArray();
        folders.endStructure();
    }
    folders.endArray();
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        const int c = QString::localeAwareCompare(a.toMap().value(u"name"_s).toString(), b.toMap().value(u"name"_s).toString());
        return c != 0 ? c < 0 : !a.toMap().value(u"system"_s).toBool();
    });
    m_fonts = out;
    m_loading = false;
    Q_EMIT fontsChanged();
    Q_EMIT loadingChanged();
}

void LookFonts::onStatus(const QDBusMessage &msg)
{
    const QVariantList args = msg.arguments();
    if (args.size() < 2 || args[0].toInt() != QCoreApplication::applicationPid()) {
        return;
    }
    const int status = args[1].toInt();
    if (m_pending > 0) {
        --m_pending;
        Q_EMIT pendingChanged();
    }
    // kfontinst's own codes (FontInst::EStatus), the rest are KIO errors
    QString text;
    switch (status) {
    case 0:
        break;
    case 1501:
        text = i18n("Bitmap fonts are turned off in the font settings of the system.");
        break;
    case 1502:
        text = i18n("This font is already installed.");
        break;
    case 1503:
        text = i18n("This is not a font file.");
        break;
    case 1504:
        text = i18n("Only some of the files could be removed.");
        break;
    case 1500:
    case 1505:
        text = i18n("The font installer stopped or could not reach the system.");
        break;
    default:
        text = i18n("The change failed (error %1). Perhaps the password was not given.", status);
    }
    Q_EMIT finished(status, text);
    if (m_pending == 0) {
        reload();
    }
}

void LookFonts::onChanged()
{
    if (m_pending == 0) {
        reload();
    }
}

void LookFonts::send(const QString &method, const QVariantList &args)
{
    ++m_pending;
    if (m_dryRun) {
        m_lastCall = QVariantList{method} + args;
        --m_pending;
        Q_EMIT pendingChanged();
        return;
    }
    Q_EMIT pendingChanged();
    QDBusMessage msg = QDBusMessage::createMethodCall(Service, Path, Iface, method);
    msg.setArguments(args);
    // system changes wait for the password dialog
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 10 * 60 * 1000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w]() {
        w->deleteLater();
        if (w->isError() && m_pending > 0) {
            --m_pending;
            Q_EMIT pendingChanged();
            Q_EMIT finished(-1, i18n("The font installer could not be reached: %1", w->error().message()));
        }
    });
}

void LookFonts::install(const QStringList &files, bool system)
{
    const int pid = QCoreApplication::applicationPid();
    for (int i = 0; i < files.size(); ++i) {
        QString f = files[i];
        if (f.startsWith(u"file://"_s)) {
            f = QUrl(f).toLocalFile();
        }
        // createAfm: no; checkConfig (rebuild the cache) after the last one
        send(u"install"_s, {f, false, system, pid, i == files.size() - 1});
    }
}

void LookFonts::remove(const QString &family, int style, bool system)
{
    const int pid = QCoreApplication::applicationPid();
    QList<quint32> values;
    if (style >= 0) {
        values << quint32(style);
    } else {
        for (const QVariant &f : std::as_const(m_fonts)) {
            const QVariantMap m = f.toMap();
            if (m.value(u"name"_s) == family && m.value(u"system"_s).toBool() == system) {
                for (const QVariant &s : m.value(u"styles"_s).toList()) {
                    values << s.toMap().value(u"value"_s).toUInt();
                }
            }
        }
    }
    for (int i = 0; i < values.size(); ++i) {
        send(u"uninstall"_s, {family, values[i], system, pid, i == values.size() - 1});
    }
}

void LookFonts::setEnabled(const QString &family, int style, bool system, bool on)
{
    const int pid = QCoreApplication::applicationPid();
    QList<quint32> values;
    if (style >= 0) {
        values << quint32(style);
    } else {
        for (const QVariant &f : std::as_const(m_fonts)) {
            const QVariantMap m = f.toMap();
            if (m.value(u"name"_s) == family && m.value(u"system"_s).toBool() == system) {
                for (const QVariant &s : m.value(u"styles"_s).toList()) {
                    if (s.toMap().value(u"enabled"_s).toBool() != on) {
                        values << s.toMap().value(u"value"_s).toUInt();
                    }
                }
            }
        }
    }
    for (int i = 0; i < values.size(); ++i) {
        send(on ? u"enable"_s : u"disable"_s, {family, values[i], system, pid, i == values.size() - 1});
    }
}

void LookFonts::move(const QString &family, int style, bool toSystem)
{
    const int pid = QCoreApplication::applicationPid();
    QList<quint32> values;
    if (style >= 0) {
        values << quint32(style);
    } else {
        for (const QVariant &f : std::as_const(m_fonts)) {
            const QVariantMap m = f.toMap();
            if (m.value(u"name"_s) == family && m.value(u"system"_s).toBool() != toSystem) {
                for (const QVariant &s : m.value(u"styles"_s).toList()) {
                    values << s.toMap().value(u"value"_s).toUInt();
                }
            }
        }
    }
    for (int i = 0; i < values.size(); ++i) {
        send(u"move"_s, {family, values[i], toSystem, pid, i == values.size() - 1});
    }
}

QString LookFonts::previewFamily(const QString &file)
{
    QString path = file.startsWith(u"file://"_s) ? QUrl(file).toLocalFile() : file;
    if (m_previews.contains(path)) {
        return m_previews.value(path);
    }
    const int id = QFontDatabase::addApplicationFont(path);
    const QStringList families = id >= 0 ? QFontDatabase::applicationFontFamilies(id) : QStringList();
    const QString family = families.value(0);
    m_previews.insert(path, family);
    return family;
}

// ---- forced font DPI ------------------------------------------------------

int LookFonts::xftDpi() const
{
    if (qEnvironmentVariableIsEmpty("DISPLAY")) {
        return 0;
    }
    QProcess p;
    p.start(u"xrdb"_s, {u"-query"_s});
    if (!p.waitForFinished(3000)) {
        return 0;
    }
    static const QRegularExpression re(u"^Xft\\.dpi:\\s*([0-9.]+)"_s, QRegularExpression::MultilineOption);
    const auto m = re.match(QString::fromUtf8(p.readAllStandardOutput()));
    return m.hasMatch() ? qRound(m.captured(1).toDouble()) : 0;
}

QString LookFonts::dpiAutostartPath() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/autostart/rebreeze-font-dpi.desktop"_s;
}

// on Wayland Plasma sets Xft.dpi again at every sign-in (from the scale):
// a hidden autostart entry merges the forced value after it
static void writeDpiAutostart(const QString &path, int dpi)
{
    if (dpi <= 0) {
        QFile::remove(path);
        return;
    }
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) {
        return;
    }
    const QString text = u"[Desktop Entry]\n"
                         u"Type=Application\n"
                         u"Name=Forced font DPI for X11 apps\n"
                         u"Comment=Written by ReBreeze Settings (Fonts); removed when the font DPI is no longer forced\n"
                         u"Exec=sh -c \"echo Xft.dpi: %1 | xrdb -quiet -merge -nocpp\"\n"
                         u"NoDisplay=true\n"
                         u"X-KDE-autostart-phase=2\n"
                         u"OnlyShowIn=KDE;\n"_s.arg(dpi);
    f.write(text.toUtf8());
    f.commit();
}

void LookFonts::applyXftDpi(int dpi)
{
    writeDpiAutostart(dpiAutostartPath(), dpi);
    const QStringList args = dpi > 0 ? QStringList{u"-quiet"_s, u"-merge"_s, u"-nocpp"_s}
                                     : QStringList{u"-quiet"_s, u"-remove"_s, u"-nocpp"_s};
    const QString input = dpi > 0 ? u"Xft.dpi: %1\n"_s.arg(dpi) : u"Xft.dpi\n"_s;
    // the libexec folders of the usual distributions
    const auto libexec = [](const QString &name) {
        const QStringList dirs{u"/usr/libexec"_s, u"/usr/lib/libexec"_s, u"/usr/lib64/libexec"_s, u"/usr/lib/x86_64-linux-gnu/libexec"_s,
                               u"/usr/lib/aarch64-linux-gnu/libexec"_s, u"/usr/local/libexec"_s};
        return QStandardPaths::findExecutable(name, dirs);
    };
    const QString setup = libexec(u"plasma-setup-xwayland"_s);
    if (m_dryRun) {
        m_lastCall = QVariantList{u"xrdb"_s, args, input};
        if (dpi <= 0 && QFile::exists(setup)) {
            m_lastCall.append(setup);
        }
        Q_EMIT pendingChanged();
        return;
    }
    if (qEnvironmentVariableIsEmpty("DISPLAY")) {
        return;   // no X server (Xwayland not started): read at its start
    }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [p, dpi, setup]() {
        p->deleteLater();
        if (dpi <= 0 && QFile::exists(setup)) {
            QProcess::startDetached(setup, {});
        }
    });
    p->start(u"xrdb"_s, args);
    p->write(input.toUtf8());
    p->closeWriteChannel();
}

// ---- duplicates, export, sample sheet ------------------------------------

static bool isPersonalFontPath(const QString &path)
{
    const QString file = QFileInfo(path).canonicalFilePath();
    const QString home = QDir::homePath() + u'/';
    const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u'/';
    return !file.isEmpty() && (file.startsWith(home) || file.startsWith(QFileInfo(data).canonicalFilePath() + u'/'));
}

QVariantList LookFonts::duplicates() const
{
    QProcess p;
    p.start(u"fc-list"_s, {u"--format=%{family[0]}\t%{style[0]}\t%{file}\n"_s});
    QVariantList out;
    if (!p.waitForFinished(30000)) {
        return out;
    }
    // family + style → files (each real file once)
    QMap<QString, QStringList> byFont;
    QHash<QString, QPair<QString, QString>> names;
    const QStringList lines = QString::fromUtf8(p.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QStringList parts = line.split(u'\t');
        if (parts.size() < 3) {
            continue;
        }
        const QString key = parts[0].toLower() + u'\t' + parts[1].toLower();
        const QString file = QFileInfo(parts[2]).canonicalFilePath();
        if (file.isEmpty() || byFont[key].contains(file)) {
            continue;
        }
        byFont[key].append(file);
        names.insert(key, {parts[0], parts[1]});
    }
    for (auto it = byFont.cbegin(); it != byFont.cend(); ++it) {
        if (it.value().size() < 2) {
            continue;
        }
        QVariantList files;
        for (const QString &f : it.value()) {
            files.append(QVariantMap{{u"path"_s, f}, {u"personal"_s, isPersonalFontPath(f)}});
        }
        out.append(QVariantMap{{u"family"_s, names.value(it.key()).first}, {u"style"_s, names.value(it.key()).second}, {u"files"_s, files}});
    }
    return out;
}

bool LookFonts::trashFontFile(const QString &path)
{
    if (!isPersonalFontPath(path) || !QFile::exists(path)) {
        return false;
    }
    if (m_dryRun) {
        m_lastCall = QVariantList{u"trash"_s, path};
        Q_EMIT pendingChanged();
        return true;
    }
    if (!QFile::moveToTrash(path)) {
        return false;
    }
    // fontconfig and the font installer read the folder again
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p]() {
        p->deleteLater();
        reload();
    });
    p->start(u"fc-cache"_s, {QFileInfo(path).absolutePath()});
    return true;
}

static QString localPath(const QString &file)
{
    return file.startsWith(u"file:"_s) ? QUrl(file).toLocalFile() : file;
}

QString LookFonts::exportFonts(const QStringList &files, const QString &target)
{
    QString dest = localPath(target);
    if (dest.isEmpty() || files.isEmpty()) {
        return i18n("Nothing to export.");
    }
    if (!dest.endsWith(u".tar.gz"_s) && !dest.endsWith(u".tgz"_s)) {
        dest += u".tar.gz"_s;
    }
    QStringList args = {u"-czf"_s, dest};
    QSet<QString> seen;
    for (const QString &f : files) {
        const QFileInfo info(localPath(f));
        if (!info.exists() || seen.contains(info.fileName())) {
            continue;
        }
        seen.insert(info.fileName());
        // "./" so that a name with a leading "-" is not taken for an option
        args << u"-C"_s << info.absolutePath() << u"./"_s + info.fileName();
    }
    if (seen.isEmpty()) {
        return i18n("The font files were not found.");
    }
    QProcess p;
    p.start(u"tar"_s, args);
    if (!p.waitForFinished(120000) || p.exitStatus() != QProcess::NormalExit || p.exitCode() != 0) {
        const QString err = QString::fromUtf8(p.readAllStandardError()).trimmed();
        return err.isEmpty() ? i18n("The fonts could not be packed.") : err;
    }
    return {};
}

// draws the sample sheet on a PDF writer or a printer
static bool drawSamples(QPagedPaintDevice &dev, const QVariantList &families, const QString &text)
{
    QPainter painter;
    if (!painter.begin(&dev)) {
        return false;
    }
    const QRect page = painter.viewport();
    const int width = page.width();
    int y = 0;
    auto need = [&](int h) {
        if (y + h > page.height() && y > 0) {
            dev.newPage();
            y = 0;
        }
    };
    const QList<int> sizes = {10, 12, 16, 24};
    for (const QVariant &v : families) {
        const QVariantMap fam = v.toMap();
        const QString family = fam.value(u"family"_s).toString();
        QVariantList styles = fam.value(u"styles"_s).toList();
        if (styles.isEmpty()) {
            styles.append(QVariantMap{{u"name"_s, u"Regular"_s}, {u"weight"_s, 400}, {u"italic"_s, false}});
        }
        QFont head(QFontDatabase::systemFont(QFontDatabase::GeneralFont).family(), 14, QFont::Bold);
        painter.setFont(head);
        const int headHeight = QFontMetrics(head, &dev).height();
        need(headHeight * 4);
        painter.setPen(Qt::black);
        painter.drawText(QRect(0, y, width, headHeight), Qt::AlignLeft, family);
        y += headHeight + headHeight / 3;
        painter.drawLine(0, y, width, y);
        y += headHeight / 2;
        for (const QVariant &sv : styles) {
            const QVariantMap st = sv.toMap();
            QFont label(QFontDatabase::systemFont(QFontDatabase::GeneralFont).family(), 8);
            painter.setFont(label);
            const int lh = QFontMetrics(label, &dev).height();
            need(lh * 6);
            painter.setPen(Qt::darkGray);
            painter.drawText(QRect(0, y, width, lh), Qt::AlignLeft, st.value(u"name"_s).toString());
            y += lh;
            painter.setPen(Qt::black);
            for (int size : sizes) {
                QFont f(family, size);
                f.setWeight(QFont::Weight(st.value(u"weight"_s, 400).toInt()));
                f.setItalic(st.value(u"italic"_s).toBool());
                painter.setFont(f);
                const QFontMetrics fm(f, &dev);
                need(fm.height());
                painter.drawText(QRect(0, y, width, fm.height()), Qt::AlignLeft, fm.elidedText(u"%1 · "_s.arg(size) + text, Qt::ElideRight, width));
                y += fm.height();
            }
            y += lh;
        }
        y += headHeight;
    }
    painter.end();
    return true;
}

QString LookFonts::sampleSheet(const QVariantList &families, const QString &text, const QString &target)
{
    QString dest = localPath(target);
    if (dest.isEmpty() || families.isEmpty()) {
        return i18n("Nothing to print.");
    }
    if (!dest.endsWith(u".pdf"_s, Qt::CaseInsensitive)) {
        dest += u".pdf"_s;
    }
    QPdfWriter pdf(dest);
    pdf.setPageSize(QPageSize(QPageSize::A4));
    pdf.setResolution(150);
    pdf.setPageMargins(QMarginsF(15, 15, 15, 15), QPageLayout::Millimeter);
    pdf.setTitle(i18n("Font samples"));
    if (!drawSamples(pdf, families, text)) {
        return i18n("The file could not be written.");
    }
    return QFile::exists(dest) ? QString() : i18n("The file could not be written.");
}

QString LookFonts::printSamples(const QVariantList &families, const QString &text)
{
    if (families.isEmpty()) {
        return i18n("Nothing to print.");
    }
    if (m_dryRun) {
        m_lastCall = QVariantList{u"print"_s, families.size()};
        Q_EMIT pendingChanged();
        return {};
    }
    QPrinter printer(QPrinter::HighResolution);
    printer.setPageSize(QPageSize(QPageSize::A4));
    printer.setPageMargins(QMarginsF(15, 15, 15, 15), QPageLayout::Millimeter);
    printer.setDocName(i18n("Font samples"));
    QPrintDialog dialog(&printer);
    dialog.setWindowTitle(i18n("Print font samples"));
    if (dialog.exec() != QDialog::Accepted) {
        return u"cancelled"_s;
    }
    return drawSamples(printer, families, text) ? QString() : i18n("The fonts could not be printed.");
}

// ---- groups ---------------------------------------------------------------

QString LookFonts::groupsPath() const
{
    // tests (dryRun) keep their groups in the private config folder
    if (m_dryRun) {
        return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/rebreeze-test-fontgroups.xml"_s;
    }
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/kfontinst/fontgroups.xml"_s;
}

QVariantList LookFonts::groups() const
{
    QVariantList out;
    QFile file(groupsPath());
    if (!file.open(QIODevice::ReadOnly)) {
        return out;
    }
    QXmlStreamReader xml(&file);
    QVariantMap current;
    QStringList families;
    while (!xml.atEnd()) {
        xml.readNext();
        if (xml.isStartElement() && xml.name() == u"group"_s) {
            current = {{u"name"_s, xml.attributes().value(u"name"_s).toString()}};
            families.clear();
        } else if (xml.isStartElement() && xml.name() == u"family"_s) {
            families << xml.readElementText().trimmed();
        } else if (xml.isEndElement() && xml.name() == u"group"_s) {
            current[u"families"_s] = families;
            out << current;
        }
    }
    return out;
}

void LookFonts::saveGroups(const QVariantList &groups)
{
    const QString path = groupsPath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        return;
    }
    // the same layout kfontinst writes
    QXmlStreamWriter w(&file);
    w.setAutoFormatting(true);
    w.setAutoFormattingIndent(1);
    w.writeStartElement(u"groups"_s);
    for (const QVariant &g : groups) {
        const QVariantMap m = g.toMap();
        w.writeStartElement(u"group"_s);
        w.writeAttribute(u"name"_s, m.value(u"name"_s).toString());
        for (const QString &f : m.value(u"families"_s).toStringList()) {
            w.writeTextElement(u"family"_s, f);
        }
        w.writeEndElement();
    }
    w.writeEndElement();
    w.writeCharacters(u"\n"_s);
    file.commit();
}
