/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "inputkeyboard.h"
#include "registry.h"

#include <KLocalizedString>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QKeySequence>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(InputKeyboard)

namespace
{
const QString component = u"KDE Keyboard Layout Switcher"_s;

QStringList actionId(const QString &longName)
{
    // unique names first, then the names shown in the shortcut settings
    return {component, u"Switch keyboard layout to %1"_s.arg(longName), i18n("Keyboard Layout Switcher"), i18n("Switch keyboard layout to %1", longName)};
}
}

InputKeyboard::InputKeyboard(QObject *parent)
    : QObject(parent)
{
}

QString InputKeyboard::layoutShortcut(const QString &longName) const
{
    QDBusInterface accel(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s);
    const QDBusReply<QList<int>> reply = accel.call(u"shortcut"_s, actionId(longName));
    if (!reply.isValid() || reply.value().isEmpty() || reply.value().first() == 0) {
        return {};
    }
    return QKeySequence(reply.value().first()).toString(QKeySequence::PortableText);
}

void InputKeyboard::setLayoutShortcut(const QString &longName, const QString &keys)
{
    QDBusInterface accel(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s);
    const QStringList id = actionId(longName);
    const QKeySequence seq = QKeySequence::fromString(keys, QKeySequence::PortableText);
    QList<int> ints;
    if (!seq.isEmpty()) {
        ints << seq[0].toCombined();
    }
    if (ints.isEmpty()) {
        // no keys: forget the action, so KWin does not create it again
        accel.call(u"unRegister"_s, id);
    } else {
        accel.call(u"doRegister"_s, id);
        // 4 = NoAutoloading: store exactly these keys
        accel.call(u"setShortcut"_s, id, QVariant::fromValue(ints), uint(4));
    }
    // KWin re-reads its layouts and their shortcuts
    QDBusConnection::sessionBus().send(QDBusMessage::createSignal(u"/Layouts"_s, u"org.kde.keyboard"_s, u"reloadConfig"_s));
}
