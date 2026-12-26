/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "devicesprinters.h"
#include "registry.h"

#include <KLocalizedString>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusArgument>
#include <QDBusMetaType>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QTemporaryFile>
#include <QTimer>
#include <QUrl>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DevicesPrinters)

namespace
{
const QString helperService = u"org.opensuse.CupsPkHelper.Mechanism"_s;

// a CUPS tool in the C locale (stable words to parse), at most a few seconds
QString tool(const QString &program, const QStringList &args, int timeout = 5000)
{
    QProcess p;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C"_s);
    p.setProcessEnvironment(env);
    p.start(program, args);
    if (!p.waitForFinished(timeout)) {
        p.kill();
        p.waitForFinished(500);
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}

// "a=1 b='x y' c" (lpoptions -p) → {a: "1", b: "x y", c: ""}
QVariantMap parseOptions(const QString &line)
{
    QVariantMap out;
    int i = 0;
    const int n = line.size();
    while (i < n) {
        while (i < n && line[i].isSpace()) ++i;
        if (i >= n) break;
        QString key;
        while (i < n && line[i] != u'=' && !line[i].isSpace()) key += line[i++];
        QString value;
        if (i < n && line[i] == u'=') {
            ++i;
            QChar quote;
            while (i < n && (!quote.isNull() || !line[i].isSpace())) {
                const QChar c = line[i++];
                if (c == u'\\' && i < n) { value += line[i++]; continue; }
                if (quote.isNull() && (c == u'\'' || c == u'"')) { quote = c; continue; }
                if (!quote.isNull() && c == quote) { quote = QChar(); continue; }
                value += c;
            }
        }
        out.insert(key, value);
    }
    return out;
}

QString userName()
{
    return qEnvironmentVariable("USER");
}
}

DevicesPrinters::DevicesPrinters(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<QMap<QString, QString>>();
    refresh();
}

void DevicesPrinters::refresh()
{
    const QString names = tool(u"lpstat"_s, {u"-e"_s});
    QStringList list;
    for (const QString &l : names.split(u'\n')) {
        if (!l.trimmed().isEmpty()) list << l.trimmed();
    }
    // a working CUPS answers "lpstat -r" with "scheduler is running"
    m_available = tool(u"lpstat"_s, {u"-r"_s}).contains(u"is running"_s);

    // members of classes
    QHash<QString, QStringList> members;
    QString cls;
    for (const QString &l : tool(u"lpstat"_s, {u"-c"_s}).split(u'\n')) {
        static const QRegularExpression head(u"^members of class (\\S+):"_s);
        const auto m = head.match(l);
        if (m.hasMatch()) { cls = m.captured(1); members[cls]; continue; }
        if (!cls.isEmpty() && l.startsWith(u'\t')) members[cls] << l.trimmed();
    }
    // waiting jobs per printer
    QHash<QString, int> waiting;
    for (const QString &l : tool(u"lpstat"_s, {u"-o"_s}).split(u'\n')) {
        static const QRegularExpression job(u"^(\\S+)-\\d+\\s"_s);
        const auto m = job.match(l);
        if (m.hasMatch()) waiting[m.captured(1)]++;
    }
    const auto d = QRegularExpression(u"destination: (\\S+)"_s).match(tool(u"lpstat"_s, {u"-d"_s}));
    m_default = d.hasMatch() ? d.captured(1) : QString();

    QVariantList out;
    for (const QString &name : std::as_const(list)) {
        const QVariantMap o = parseOptions(tool(u"lpoptions"_s, {u"-p"_s, name}).trimmed());
        const int type = o.value(u"printer-type"_s).toInt();
        const int state = o.value(u"printer-state"_s).toInt();
        QVariantList markers;
        const QStringList levels = o.value(u"marker-levels"_s).toString().split(u',', Qt::SkipEmptyParts);
        const QStringList types = o.value(u"marker-types"_s).toString().split(u',', Qt::SkipEmptyParts);
        const QStringList mnames = o.value(u"marker-names"_s).toString().split(u',', Qt::SkipEmptyParts);
        const QStringList lows = o.value(u"marker-low-levels"_s).toString().split(u',', Qt::SkipEmptyParts);
        for (int i = 0; i < levels.size(); ++i) {
            markers << QVariantMap{{u"level"_s, levels[i].toInt()},
                                   {u"type"_s, types.value(i)},
                                   {u"name"_s, mnames.value(i)},
                                   {u"low"_s, lows.value(i, u"10"_s).toInt()}};
        }
        QString reasons = o.value(u"printer-state-reasons"_s).toString();
        if (reasons == u"none") reasons.clear();
        QString commands = o.value(u"printer-commands"_s).toString();
        if (commands == u"none") commands.clear();
        out << QVariantMap{{u"name"_s, name},
                           {u"description"_s, o.value(u"printer-info"_s).toString()},
                           {u"location"_s, o.value(u"printer-location"_s).toString()},
                           {u"makeModel"_s, o.value(u"printer-make-and-model"_s).toString()},
                           {u"uri"_s, o.value(u"device-uri"_s).toString()},
                           {u"state"_s, state == 4 ? u"printing"_s : state == 5 ? u"stopped"_s : u"idle"_s},
                           {u"stateReasons"_s, reasons},
                           {u"accepting"_s, o.value(u"printer-is-accepting-jobs"_s).toString() != u"false"},
                           {u"shared"_s, o.value(u"printer-is-shared"_s).toString() == u"true"},
                           {u"temporary"_s, o.value(u"printer-is-temporary"_s).toString() == u"true"},
                           {u"isClass"_s, (type & 1) != 0 || members.contains(name)},
                           {u"members"_s, members.value(name)},
                           {u"isDefault"_s, name == m_default},
                           {u"jobs"_s, waiting.value(name)},
                           {u"commands"_s, commands.split(u',', Qt::SkipEmptyParts)},
                           {u"markers"_s, markers}};
    }
    m_printers = out;
    Q_EMIT printersChanged();
}

QVariantList DevicesPrinters::jobs(const QString &printer, const QString &which) const
{
    QStringList args{u"-l"_s, u"-W"_s, which == u"completed"_s ? u"completed"_s : u"not-completed"_s, u"-o"_s};
    if (!printer.isEmpty()) args << printer;
    QVariantList out;
    QVariantMap cur;
    static const QRegularExpression head(u"^(\\S+)-(\\d+)\\s+(\\S+)\\s+(\\d+)\\s+(.+?)\\s*$"_s);
    auto flush = [&] {
        if (!cur.isEmpty()) out << cur;
        cur.clear();
    };
    for (const QString &l : tool(u"lpstat"_s, args).split(u'\n')) {
        const auto m = head.match(l);
        if (m.hasMatch()) {
            flush();
            cur = {{u"printer"_s, m.captured(1)}, {u"id"_s, m.captured(2).toInt()}, {u"user"_s, m.captured(3)},
                   {u"size"_s, m.captured(4).toLongLong()}, {u"time"_s, m.captured(5)}, {u"status"_s, QString()},
                   {u"held"_s, false}, {u"completed"_s, which == u"completed"_s}, {u"own"_s, m.captured(3) == userName()}};
            continue;
        }
        if (cur.isEmpty()) continue;
        const QString t = l.trimmed();
        if (t.startsWith(u"Status:"_s)) cur[u"status"_s] = t.mid(7).trimmed();
        else if (t.startsWith(u"Alerts:"_s) && t.contains(u"job-hold"_s)) cur[u"held"_s] = true;
    }
    flush();
    return out;
}

QVariantList DevicesPrinters::options(const QString &printer) const
{
    QVariantList out;
    // the PPD with the readable texts of each choice, from the local CUPS
    // web server (the copy in /etc/cups/ppd is not readable for users)
    const QString ppd = tool(u"curl"_s, {u"-sf"_s, u"--max-time"_s, u"4"_s,
                                         u"http://localhost:631/printers/"_s + QString::fromUtf8(QUrl::toPercentEncoding(printer)) + u".ppd"_s});
    if (!ppd.isEmpty()) {
        QString group;
        QVariantMap cur;
        QVariantList values;
        QHash<QString, QString> defaults;
        static const QRegularExpression openGroup(u"^\\*OpenGroup:\\s*([^/\\n]+)(?:/(.*))?$"_s);
        static const QRegularExpression openUi(u"^\\*OpenUI\\s+\\*([^/:\\s]+)(?:/([^:]*))?:\\s*(\\S+)"_s);
        static const QRegularExpression def(u"^\\*Default([^:\\s]+):\\s*(\\S+)"_s);
        for (const QString &raw : ppd.split(u'\n')) {
            const QString l = raw.trimmed();
            auto m = def.match(l);
            if (m.hasMatch()) defaults[m.captured(1)] = m.captured(2);
            m = openGroup.match(l);
            if (m.hasMatch()) { group = m.captured(2).isEmpty() ? m.captured(1) : m.captured(2); continue; }
            if (l.startsWith(u"*CloseGroup"_s)) { group.clear(); continue; }
            m = openUi.match(l);
            if (m.hasMatch()) {
                cur = {{u"key"_s, m.captured(1)}, {u"label"_s, m.captured(2).isEmpty() ? m.captured(1) : m.captured(2).trimmed()}, {u"group"_s, group}};
                values.clear();
                continue;
            }
            if (l.startsWith(u"*CloseUI"_s)) {
                const QString key = cur.value(u"key"_s).toString();
                // PageRegion repeats PageSize; options with one choice are no choice
                if (!cur.isEmpty() && key != u"PageRegion"_s && values.size() > 1) {
                    cur[u"values"_s] = values;
                    out << cur;
                }
                cur.clear();
                continue;
            }
            if (!cur.isEmpty() && l.startsWith(u'*' + cur.value(u"key"_s).toString() + u' ')) {
                QString choice = l.mid(cur.value(u"key"_s).toString().size() + 2);
                choice = choice.left(choice.indexOf(u':'));
                const int slash = choice.indexOf(u'/');
                const QString value = (slash >= 0 ? choice.left(slash) : choice).trimmed();
                const QString text = (slash >= 0 ? choice.mid(slash + 1) : choice).trimmed();
                values << QVariantMap{{u"value"_s, value}, {u"text"_s, text}};
            }
        }
        for (QVariant &v : out) {
            QVariantMap m = v.toMap();
            m[u"current"_s] = defaults.value(m.value(u"key"_s).toString());
            v = m;
        }
        return out;
    }
    // no PPD from the server: the choices without readable texts
    for (const QString &l : tool(u"lpoptions"_s, {u"-p"_s, printer, u"-l"_s}).split(u'\n')) {
        const int colon = l.indexOf(u':');
        if (colon < 0) continue;
        const QString head = l.left(colon);
        const int slash = head.indexOf(u'/');
        QVariantList values;
        QString current;
        for (QString c : l.mid(colon + 1).split(u' ', Qt::SkipEmptyParts)) {
            if (c.startsWith(u'*')) { c = c.mid(1); current = c; }
            if (c.startsWith(u"Custom."_s)) continue;
            values << QVariantMap{{u"value"_s, c}, {u"text"_s, c}};
        }
        if (values.size() < 2) continue;
        out << QVariantMap{{u"key"_s, slash >= 0 ? head.left(slash) : head}, {u"label"_s, slash >= 0 ? head.mid(slash + 1) : head},
                           {u"group"_s, QString()}, {u"values"_s, values}, {u"current"_s, current}};
    }
    return out;
}

QVariantMap DevicesPrinters::serverSettings() const
{
    QVariantMap out;
    for (const QString &l : tool(u"cupsctl"_s, {}).split(u'\n')) {
        const int eq = l.indexOf(u'=');
        if (eq > 0) out.insert(l.left(eq), l.mid(eq + 1));
    }
    return out;
}

QVariantList DevicesPrinters::drivers()
{
    if (!m_drivers.isEmpty()) return m_drivers;
    for (const QString &l : tool(u"lpinfo"_s, {u"-m"_s}, 30000).split(u'\n')) {
        const int space = l.indexOf(u' ');
        if (space <= 0) continue;
        const QString ppd = l.left(space);
        const QString text = l.mid(space + 1).trimmed();
        // "everywhere" is offered as its own choice
        if (ppd == u"everywhere"_s) continue;
        m_drivers << QVariantMap{{u"ppd"_s, ppd}, {u"text"_s, text}, {u"make"_s, text.section(u' ', 0, 0)}};
    }
    return m_drivers;
}

QStringList DevicesPrinters::makes()
{
    QSet<QString> seen;
    QStringList out;
    for (const QVariant &d : drivers()) {
        const QString make = d.toMap().value(u"make"_s).toString();
        if (!seen.contains(make.toLower())) { seen.insert(make.toLower()); out << make; }
    }
    out.sort(Qt::CaseInsensitive);
    return out;
}

bool DevicesPrinters::validName(const QString &name) const
{
    // CUPS: up to 127 printable characters without space, / and #
    static const QRegularExpression ok(u"^[^\\s/#\\\\'\"]{1,127}$"_s);
    if (!ok.match(name).hasMatch()) return false;
    for (const QVariant &p : m_printers) {
        if (p.toMap().value(u"name"_s).toString().compare(name, Qt::CaseInsensitive) == 0) return false;
    }
    return true;
}

QString DevicesPrinters::suggestName(const QString &text) const
{
    QString base = text;
    base.replace(QRegularExpression(u"[\\s/#\\\\'\"]+"_s), u"_"_s);
    base.remove(QRegularExpression(u"[^A-Za-z0-9_.\\-]"_s));
    if (base.isEmpty()) base = u"Printer"_s;
    base = base.left(100);
    QString name = base;
    for (int i = 2; !validName(name); ++i) name = base + u'_' + QString::number(i);
    return name;
}

// ---- the user's own things ------------------------------------------------

QProcess *DevicesPrinters::own(const QString &action, const QString &program, const QStringList &args)
{
    auto *p = new QProcess(this);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C"_s);
    p->setProcessEnvironment(env);
    connect(p, &QProcess::finished, this, [this, p, action](int code) {
        const QString err = code == 0 ? QString() : QString::fromUtf8(p->readAllStandardError()).trimmed();
        p->deleteLater();
        refresh();
        Q_EMIT done(action, code == 0 ? QString() : (err.isEmpty() ? i18n("CUPS refused it.") : err));
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, action, program](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        p->deleteLater();
        Q_EMIT done(action, i18n("The program %1 could not be started.", program));
    });
    p->start(program, args);
    return p;
}

void DevicesPrinters::makeDefault(const QString &printer)
{
    // the user's own default (no password); the default for all users is
    // setSystemDefault
    own(u"default"_s, u"lpoptions"_s, {u"-d"_s, printer});
}

void DevicesPrinters::printTestPage(const QString &printer)
{
    QString page = u"/usr/share/cups/data/testprint"_s;
    if (!QFile::exists(page)) page = u"/usr/share/cups/data/default-testpage.pdf"_s;
    own(u"testpage"_s, u"lp"_s, {u"-d"_s, printer, u"-t"_s, i18n("Test page"), page});
}

void DevicesPrinters::printerCommand(const QString &printer, const QString &command)
{
    // a CUPS command file, sent like a document (what print-manager does)
    auto *file = new QTemporaryFile(QDir::tempPath() + u"/rebreeze-cups-XXXXXX"_s, this);
    if (!file->open()) {
        delete file;
        Q_EMIT done(command, i18n("Could not write the command."));
        return;
    }
    file->write("#CUPS-COMMAND\n" + command.toUtf8() + "\n");
    file->flush();
    QProcess *p = own(command, u"lp"_s, {u"-d"_s, printer, u"-o"_s, u"document-format=application/vnd.cups-command"_s, u"-t"_s, command, file->fileName()});
    // lp has read it once its own process is over (not when another action ends)
    connect(p, &QObject::destroyed, file, &QObject::deleteLater);
}

void DevicesPrinters::cancelJob(int id, bool mine)
{
    if (mine) own(u"cancel"_s, u"cancel"_s, {QString::number(id)});
    else admin(u"cancel"_s, u"JobCancelPurge"_s, {id, false});
}

void DevicesPrinters::holdJob(int id, bool hold, bool mine)
{
    if (mine) own(hold ? u"hold"_s : u"release"_s, u"lp"_s, {u"-i"_s, QString::number(id), u"-H"_s, hold ? u"hold"_s : u"resume"_s});
    else admin(hold ? u"hold"_s : u"release"_s, u"JobSetHoldUntil"_s, {id, hold ? u"indefinite"_s : u"no-hold"_s});
}

void DevicesPrinters::restartJob(int id, bool mine)
{
    if (mine) own(u"restart"_s, u"lp"_s, {u"-i"_s, QString::number(id), u"-H"_s, u"restart"_s});
    else admin(u"restart"_s, u"JobRestart"_s, {id});
}

// ---- through cups-pk-helper -----------------------------------------------

void DevicesPrinters::admin(const QString &action, const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(helperService, u"/"_s, helperService, method);
    msg.setArguments(args);
    msg.setInteractiveAuthorizationAllowed(true);
    ++m_busy;
    Q_EMIT busyChanged();
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, action] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        QString err;
        if (reply.type() == QDBusMessage::ErrorMessage) {
            err = reply.errorName().contains(u"NotAuthorized"_s) || reply.errorName().contains(u"AccessDenied"_s)
                ? i18n("Not allowed.") : reply.errorMessage();
        } else if (!reply.arguments().isEmpty()) {
            err = reply.arguments().first().toString();
        }
        --m_busy;
        Q_EMIT busyChanged();
        refresh();
        Q_EMIT done(action, err);
    });
}

void DevicesPrinters::setEnabled(const QString &printer, bool enabled)
{
    admin(u"enabled"_s, u"PrinterSetEnabled"_s, {printer, enabled});
}

void DevicesPrinters::setAccepting(const QString &printer, bool accepting)
{
    admin(u"accepting"_s, u"PrinterSetAcceptJobs"_s, {printer, accepting, QString()});
}

void DevicesPrinters::setShared(const QString &printer, bool shared)
{
    admin(u"shared"_s, u"PrinterSetShared"_s, {printer, shared});
}

void DevicesPrinters::setDescription(const QString &printer, const QString &text)
{
    admin(u"description"_s, u"PrinterSetInfo"_s, {printer, text});
}

void DevicesPrinters::setLocation(const QString &printer, const QString &text)
{
    admin(u"location"_s, u"PrinterSetLocation"_s, {printer, text});
}

void DevicesPrinters::setDevice(const QString &printer, const QString &uri)
{
    admin(u"device"_s, u"PrinterSetDevice"_s, {printer, uri});
}

void DevicesPrinters::setOption(const QString &printer, const QString &key, const QString &value)
{
    admin(u"option"_s, u"PrinterAddOptionDefault"_s, {printer, key, QStringList{value}});
}

void DevicesPrinters::setSystemDefault(const QString &printer)
{
    admin(u"systemdefault"_s, u"PrinterSetDefault"_s, {printer});
}

void DevicesPrinters::remove(const QString &printer, bool isClass)
{
    admin(u"remove"_s, isClass ? u"ClassDelete"_s : u"PrinterDelete"_s, {printer});
}

void DevicesPrinters::addPrinter(const QString &name, const QString &uri, const QString &ppd, const QString &description, const QString &location)
{
    if (ppd.startsWith(u'/')) admin(u"add"_s, u"PrinterAddWithPpdFile"_s, {name, uri, ppd, description, location});
    else admin(u"add"_s, u"PrinterAdd"_s, {name, uri, ppd, description, location});
}

void DevicesPrinters::setClassMembers(const QString &name, const QStringList &wanted)
{
    QStringList now;
    for (const QVariant &p : std::as_const(m_printers)) {
        const QVariantMap m = p.toMap();
        if (m.value(u"name"_s).toString() == name) now = m.value(u"members"_s).toStringList();
    }
    // add first: a class without members is deleted by CUPS
    for (const QString &p : wanted) {
        if (!now.contains(p)) admin(u"group"_s, u"ClassAddPrinter"_s, {name, p});
    }
    for (const QString &p : std::as_const(now)) {
        if (!wanted.contains(p)) admin(u"group"_s, u"ClassDeletePrinter"_s, {name, p});
    }
}

void DevicesPrinters::setServerSetting(const QString &key, bool on)
{
    QMap<QString, QString> settings{{key, on ? u"1"_s : u"0"_s}};
    QDBusMessage msg = QDBusMessage::createMethodCall(helperService, u"/"_s, helperService, u"ServerSetSettings"_s);
    msg << QVariant::fromValue(settings);
    msg.setInteractiveAuthorizationAllowed(true);
    ++m_busy;
    Q_EMIT busyChanged();
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        const QString err = reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage()
                          : reply.arguments().isEmpty() ? QString() : reply.arguments().first().toString();
        --m_busy;
        Q_EMIT busyChanged();
        Q_EMIT done(u"server"_s, err);
    });
}

void DevicesPrinters::search()
{
    if (m_searching) return;
    m_searching = true;
    Q_EMIT searchingChanged();
    QDBusMessage msg = QDBusMessage::createMethodCall(helperService, u"/"_s, helperService, u"DevicesGet"_s);
    // timeout (s), no limit, all schemes
    msg << 10 << 0 << QStringList() << QStringList();
    msg.setInteractiveAuthorizationAllowed(true);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        QVariantList out;
        if (reply.type() == QDBusMessage::ReplyMessage && reply.arguments().size() >= 2) {
            // {"device-uri:0": …, "device-info:0": …}
            QMap<QString, QString> raw;
            const QDBusArgument arg = reply.arguments().at(1).value<QDBusArgument>();
            arg >> raw;
            QMap<int, QVariantMap> byIndex;
            for (auto it = raw.cbegin(); it != raw.cend(); ++it) {
                const int colon = it.key().lastIndexOf(u':');
                if (colon < 0) continue;
                byIndex[it.key().mid(colon + 1).toInt()][it.key().left(colon)] = it.value();
            }
            for (const QVariantMap &d : std::as_const(byIndex)) {
                const QString uri = d.value(u"device-uri"_s).toString();
                // bare schemes ("ipp", "socket") are the manual choices
                if (!uri.contains(u':') || uri.endsWith(u":/"_s) || uri.endsWith(u':')) continue;
                out << QVariantMap{{u"uri"_s, uri},
                                   {u"info"_s, d.value(u"device-info"_s)},
                                   {u"makeModel"_s, d.value(u"device-make-and-model"_s)},
                                   {u"cls"_s, d.value(u"device-class"_s)},
                                   {u"id"_s, d.value(u"device-id"_s)},
                                   {u"location"_s, d.value(u"device-location"_s)}};
            }
        }
        m_found = out;
        m_searching = false;
        Q_EMIT searchingChanged();
    });
}

void DevicesPrinters::recommend(const QString &deviceId, const QString &makeModel, const QString &uri)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.fedoraproject.Config.Printing"_s, u"/org/fedoraproject/Config/Printing"_s,
                                                      u"org.fedoraproject.Config.Printing"_s, u"GetBestDrivers"_s);
    msg << deviceId << makeModel << uri;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 60000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, uri] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        QVariantList out;
        if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
            const QDBusArgument arg = reply.arguments().first().value<QDBusArgument>();
            QHash<QString, QString> texts;
            for (const QVariant &d : drivers()) texts.insert(d.toMap().value(u"ppd"_s).toString(), d.toMap().value(u"text"_s).toString());
            arg.beginArray();
            while (!arg.atEnd()) {
                QString ppd, fit;
                arg.beginStructure();
                arg >> ppd >> fit;
                arg.endStructure();
                out << QVariantMap{{u"ppd"_s, ppd}, {u"text"_s, texts.value(ppd, ppd)}, {u"fit"_s, fit}};
            }
            arg.endArray();
        }
        Q_EMIT bestDrivers(uri, out);
    });
}

void DevicesPrinters::searchHost(const QString &address)
{
    // "ipps://host:631/whatever" → scheme ipps, server host:631
    static const QRegularExpression re(u"^(?:([a-z]+)://)?([^/@]*@)?([^/?#]+)"_s);
    const QRegularExpressionMatch m = re.match(address.trimmed());
    const QString server = m.hasMatch() ? m.captured(3) : QString();
    if (server.isEmpty()) {
        Q_EMIT remotePrinters(address, {}, i18n("Type the name or address of the computer."));
        return;
    }
    const QString scheme = m.captured(1) == u"ipps"_s || m.captured(1) == u"https"_s ? u"ipps"_s : u"ipp"_s;
    auto *p = new QProcess(this);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C"_s);
    p->setProcessEnvironment(env);
    // a host that does not answer would keep lpstat waiting for minutes
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, p, [p] { p->kill(); });
    connect(p, &QProcess::finished, this, [this, p, address, server, scheme](int code, QProcess::ExitStatus status) {
        p->deleteLater();
        const QString out = QString::fromUtf8(p->readAllStandardOutput());
        QVariantList list;
        QVariantMap current;
        auto flush = [&] { if (!current.isEmpty()) list << current; current.clear(); };
        const QString base = scheme + u"://"_s + (server.contains(u':') ? server : server + u":631"_s);
        static const QRegularExpression printerLine(u"^printer (\\S+) "_s);
        static const QRegularExpression classLine(u"^members of class (\\S+):"_s);
        for (const QString &line : out.split(u'\n')) {
            QRegularExpressionMatch pm = printerLine.match(line);
            if (pm.hasMatch()) {
                flush();
                current = {{u"name"_s, pm.captured(1)}, {u"uri"_s, base + u"/printers/"_s + pm.captured(1)},
                           {u"info"_s, pm.captured(1)}, {u"makeModel"_s, QString()}, {u"isClass"_s, false}};
                continue;
            }
            QRegularExpressionMatch cm = classLine.match(line);
            if (cm.hasMatch()) {
                flush();
                list << QVariantMap{{u"name"_s, cm.captured(1)}, {u"uri"_s, base + u"/classes/"_s + cm.captured(1)},
                                    {u"info"_s, cm.captured(1)}, {u"makeModel"_s, QString()}, {u"isClass"_s, true}};
                continue;
            }
            const QString t = line.trimmed();
            if (!current.isEmpty() && t.startsWith(u"Description: "_s) && t.size() > 13) current[u"info"_s] = t.mid(13);
        }
        flush();
        QString error;
        if (list.isEmpty()) {
            error = status != QProcess::NormalExit ? i18n("%1 does not answer.", server)
                  : code != 0 ? i18n("%1 does not share printers (%2).", server, QString::fromUtf8(p->readAllStandardError()).trimmed())
                              : i18n("No printers found at %1.", server);
        }
        Q_EMIT remotePrinters(address, list, error);
    });
    timer->start(15000);
    p->start(u"lpstat"_s, {u"-h"_s, server, u"-l"_s, u"-p"_s, u"-c"_s});
}
