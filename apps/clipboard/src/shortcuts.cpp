/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "shortcuts.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeySequence>
#include <QTextStream>
#include <QThread>

using namespace Qt::StringLiterals;

namespace
{
const QString Component = u"org.kde.rebreeze.clipboard.desktop"_s;
struct Wanted {
    QString action;
    int key;
};
// "_launch" is the desktop file's own Exec, "emoji" its action
const Wanted wanted[] = {{u"_launch"_s, int(Qt::META) | int(Qt::Key_V)}, {u"emoji"_s, int(Qt::META) | int(Qt::Key_Period)}};

struct Holder {
    QString component, action, componentName, actionName;
    QList<int> keys;
};

QDBusMessage call(const QString &method, const QVariantList &arguments)
{
    QDBusMessage m = QDBusMessage::createMethodCall(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s, method);
    m.setArguments(arguments);
    return QDBusConnection::sessionBus().call(m, QDBus::Block, 5000);
}

// who has a key: a(ssssssaiai): action (name, text), component (name, text), context (name, text), keys, default keys
bool holders(int key, QList<Holder> *out)
{
    const QDBusMessage reply = call(u"getGlobalShortcutsByKey"_s, {key});
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return false;
    const auto argument = reply.arguments().constFirst().value<QDBusArgument>();
    argument.beginArray();
    while (!argument.atEnd()) {
        Holder h;
        QString context, contextName;
        QList<int> defaults;
        argument.beginStructure();
        argument >> h.action >> h.actionName >> h.component >> h.componentName >> context >> contextName >> h.keys >> defaults;
        argument.endStructure();
        out->append(h);
    }
    argument.endArray();
    return true;
}

bool setKeys(const Holder &h, const QList<int> &keys)
{
    const QStringList id{h.component, h.action, h.componentName, h.actionName};
    return call(u"setForeignShortcut"_s, {id, QVariant::fromValue(keys)}).type() == QDBusMessage::ReplyMessage;
}

QString name(int key)
{
    return QKeySequence(key).toString(QKeySequence::PortableText);
}

QJsonArray readBackup(const QString &file)
{
    QFile f(file);
    return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).array() : QJsonArray();
}
}

int Shortcuts::run(const QString &verb, const QString &backup)
{
    QTextStream out(stdout), err(stderr);
    if (!QDBusConnection::sessionBus().isConnected() || call(u"allComponents"_s, {}).type() != QDBusMessage::ReplyMessage) {
        err << "rebreeze-clipboard: KGlobalAccel (org.kde.kglobalaccel) does not answer; no shortcut was changed.\n";
        return 2;
    }

    if (verb == "status"_L1) {
        for (const Wanted &w : wanted) {
            QList<Holder> list;
            holders(w.key, &list);
            out << name(w.key) << ": ";
            if (list.isEmpty()) out << "free\n";
            for (const Holder &h : std::as_const(list)) out << h.component << " / " << h.action << "\n";
        }
        return 0;
    }

    if (verb == "enable"_L1) {
        QJsonArray saved = readBackup(backup);
        bool changed = false;
        int failed = 0;
        for (const Wanted &w : wanted) {
            QList<Holder> list;
            if (!holders(w.key, &list)) ++failed;
            for (const Holder &h : std::as_const(list)) {
                if (h.component == Component) continue;
                // remember the former owner once, with the key it loses
                const bool known = std::any_of(saved.cbegin(), saved.cend(), [&](const QJsonValue &v) {
                    const QJsonObject o = v.toObject();
                    return o.value("component"_L1).toString() == h.component && o.value("action"_L1).toString() == h.action
                        && o.value("key"_L1).toInt() == w.key;
                });
                if (known) continue;
                saved.append(QJsonObject{{"component"_L1, h.component}, {"action"_L1, h.action}, {"componentName"_L1, h.componentName},
                                         {"actionName"_L1, h.actionName}, {"key"_L1, w.key}});
                changed = true;
            }
        }
        if (changed) {
            QDir().mkpath(QFileInfo(backup).absolutePath());
            QFile f(backup);
            if (!f.open(QIODevice::WriteOnly) || f.write(QJsonDocument(saved).toJson()) < 0) {
                err << "rebreeze-clipboard: cannot write the backup " << backup << "; no shortcut was changed.\n";
                return 1;
            }
        }
        for (const Wanted &w : wanted) {
            QList<Holder> list;
            holders(w.key, &list);
            for (const Holder &h : std::as_const(list)) {
                if (h.component == Component) continue;
                QList<int> rest = h.keys;
                rest.removeAll(w.key);
                if (setKeys(h, rest)) out << "• " << name(w.key) << " taken from " << h.component << " / " << h.action << "\n";
                else ++failed;
            }
            // KGlobalAccel learns of the desktop file a moment after it was written
            // (it follows the application database): try for a few seconds
            const Holder mine{Component, w.action, u"ReBreeze Clipboard"_s, w.action == "emoji"_L1 ? u"Emoji picker"_s : u"Clipboard history"_s, {}};
            bool ours = false;
            for (int attempt = 0; attempt < 32 && !ours; ++attempt) {
                if (attempt) QThread::msleep(250);
                setKeys(mine, {w.key});
                list.clear();
                holders(w.key, &list);
                ours = std::any_of(list.cbegin(), list.cend(), [&](const Holder &h) { return h.component == Component && h.action == w.action; });
            }
            if (ours) out << "• " << name(w.key) << " opens " << (w.action == "emoji"_L1 ? "the emoji picker" : "the clipboard history") << "\n";
            else {
                err << "rebreeze-clipboard: " << name(w.key) << " could not be given to " << Component << " / " << w.action << "\n";
                ++failed;
            }
        }
        return failed ? 1 : 0;
    }

    if (verb == "disable"_L1) {
        int failed = 0;
        for (const Wanted &w : wanted)
            if (!setKeys({Component, w.action, u"ReBreeze Clipboard"_s, w.action, {}}, {})) ++failed;
        const QJsonArray saved = readBackup(backup);
        for (const QJsonValue &v : saved) {
            const QJsonObject o = v.toObject();
            const int key = o.value("key"_L1).toInt();
            Holder h{o.value("component"_L1).toString(), o.value("action"_L1).toString(), o.value("componentName"_L1).toString(),
                     o.value("actionName"_L1).toString(), {}};
            if (!key || h.component.isEmpty()) continue;
            QList<Holder> now;
            holders(key, &now);
            if (!now.isEmpty()) {
                // already back, or something else has taken the key meanwhile: that stays
                const bool back = std::any_of(now.cbegin(), now.cend(), [&](const Holder &n) { return n.component == h.component && n.action == h.action; });
                if (!back) out << "• " << name(key) << " is used by " << now.constFirst().component << " now; not given back to " << h.component << "\n";
                continue;
            }
            // what the former owner has now, plus the key
            const QDBusMessage reply = call(u"shortcut"_s, {QStringList{h.component, h.action, h.componentName, h.actionName}});
            QList<int> keys;
            if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
                const QVariant value = reply.arguments().constFirst();
                if (value.canConvert<QDBusArgument>()) value.value<QDBusArgument>() >> keys;
                else keys = value.value<QList<int>>();
            }
            keys.removeAll(0);
            keys << key;
            if (setKeys(h, keys)) out << "• " << name(key) << " given back to " << h.component << " / " << h.action << "\n";
            else ++failed;
        }
        if (!failed) QFile::remove(backup);
        return failed ? 1 : 0;
    }

    err << "rebreeze-clipboard --shortcuts enable|disable|status\n";
    return 64;
}
