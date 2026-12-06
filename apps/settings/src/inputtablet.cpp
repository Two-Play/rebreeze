/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "inputtablet.h"
#include "registry.h"

#include <QPointingDevice>
#include <QTabletEvent>
#include <QWindow>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(InputTablet)

InputTablet::InputTablet(QObject *parent)
    : QObject(parent)
{
}

void InputTablet::watch(QWindow *window)
{
    if (m_window)
        m_window->removeEventFilter(this);
    m_window = window;
    if (m_window)
        m_window->installEventFilter(this);
}

bool InputTablet::eventFilter(QObject *watched, QEvent *event)
{
    QString kind;
    switch (event->type()) {
    case QEvent::TabletPress:
        kind = u"press"_s;
        break;
    case QEvent::TabletMove:
        kind = u"move"_s;
        break;
    case QEvent::TabletRelease:
        kind = u"release"_s;
        break;
    case QEvent::TabletEnterProximity:
        kind = u"enter"_s;
        break;
    case QEvent::TabletLeaveProximity:
        kind = u"leave"_s;
        break;
    default:
        return QObject::eventFilter(watched, event);
    }
    const auto *te = static_cast<QTabletEvent *>(event);
    QString tool = u"pen"_s;
    switch (te->pointerType()) {
    case QPointingDevice::PointerType::Eraser:
        tool = u"eraser"_s;
        break;
    case QPointingDevice::PointerType::Cursor:
        tool = u"cursor"_s;
        break;
    default:
        break;
    }
    Q_EMIT penEvent({
        {u"kind"_s, kind},
        {u"x"_s, te->position().x()},
        {u"y"_s, te->position().y()},
        {u"pressure"_s, te->pressure()},
        {u"xTilt"_s, te->xTilt()},
        {u"yTilt"_s, te->yTilt()},
        {u"rotation"_s, te->rotation()},
        {u"tangentialPressure"_s, te->tangentialPressure()},
        {u"z"_s, te->z()},
        {u"buttons"_s, int(te->buttons())},
        {u"tool"_s, tool},
        {u"device"_s, te->pointingDevice() ? te->pointingDevice()->name() : QString()},
    });
    return QObject::eventFilter(watched, event);
}
