/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "nativemenu.h"
#include "glass.h"
#include "palette.h"

#include <KWindowEffects>

#include <QActionGroup>
#include <QApplication>
#include <QCursor>
#include <QEvent>
#include <QHBoxLayout>
#include <QHash>
#include <QIcon>
#include <QMenu>
#include <QPainterPath>
#include <QPalette>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QPainter>
#include <QPixmap>
#include <QStandardPaths>
#include <QQuickItem>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>
#include <QToolButton>
#include <QWidgetAction>
#include <QWindow>

#include <cmath>

using namespace Qt::StringLiterals;

static void registerTypes()
{
    qmlRegisterType<NativeMenu>("ReBreeze.Ui.Native", 1, 0, "NativeMenu");
}
Q_COREAPP_STARTUP_FUNCTION(registerTypes)

static QList<NativeMenu::EntryHandler> &entryHandlers()
{
    static QList<NativeMenu::EntryHandler> handlers;
    return handlers;
}

void NativeMenu::addEntryHandler(const EntryHandler &handler)
{
    entryHandlers().append(handler);
}

NativeMenu::NativeMenu(QObject *parent)
    : QObject(parent)
{
}

NativeMenu::~NativeMenu()
{
    if (m_menu) m_menu->deleteLater();
}

bool NativeMenu::saveImage(const QString &path, int submenu)
{
    QMenu *menu = m_menu;
    if (menu && submenu >= 0) {
        int n = 0;
        QMenu *found = nullptr;
        for (QAction *a : menu->actions()) {
            if (a->menu() && n++ == submenu) {
                found = a->menu();
                break;
            }
        }
        menu = found;
    }
    if (!menu) return false;
    menu->ensurePolished();
    menu->adjustSize();
    return menu->grab().save(path);
}

bool NativeMenu::translucent() const
{
    return m_translucentSet ? m_translucent : Glass::self()->blurActive();
}

void NativeMenu::setTranslucent(bool on)
{
    m_translucentSet = true;
    if (on == m_translucent) return;
    m_translucent = on;
    Q_EMIT translucentChanged();
}

bool NativeMenu::opened() const
{
    return m_menu && m_menu->isVisible();
}

void NativeMenu::close()
{
    if (m_menu) m_menu->close();
}

static QString rgba(QColor c, qreal alpha)
{
    return u"rgba(%1, %2, %3, %4)"_s.arg(c.red()).arg(c.green()).arg(c.blue()).arg(qRound(alpha * 255));
}

// the marks of check boxes and radio buttons, in the accent colour when
// on; the style sheet takes them only as files
enum class Mark { CheckOff, CheckOn, RadioOff, RadioOn };

static QString markImage(Mark mark, const QColor &fg, const QColor &accent, const QColor &onAccent)
{
    static const char *names[] = {"check-off", "check-on", "radio-off", "radio-on"};
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    const QString name = dir + u"/menu-%1-%2-%3-%4"_s.arg(QLatin1String(names[int(mark)]), fg.name().mid(1), accent.name().mid(1), onAccent.name().mid(1));
    if (!QFile::exists(name + u".png"_s)) {
        QDir().mkpath(dir);
        for (int scale : {1, 2}) {
            QPixmap pixmap(16 * scale, 16 * scale);
            pixmap.fill(Qt::transparent);
            QPainter painter(&pixmap);
            painter.setRenderHint(QPainter::Antialiasing);
            painter.scale(scale, scale);
            QColor outline = fg;
            outline.setAlphaF(0.55);
            const QRectF box(1.5, 1.5, 13, 13);
            switch (mark) {
            case Mark::CheckOff:
                painter.setPen(QPen(outline, 1));
                painter.drawRoundedRect(box, 3, 3);
                break;
            case Mark::CheckOn: {
                painter.setPen(Qt::NoPen);
                painter.setBrush(accent);
                painter.drawRoundedRect(box.adjusted(-0.5, -0.5, 0.5, 0.5), 3, 3);
                QPen pen(onAccent, 1.6);
                pen.setCapStyle(Qt::RoundCap);
                pen.setJoinStyle(Qt::RoundJoin);
                painter.setPen(pen);
                painter.setBrush(Qt::NoBrush);
                painter.drawPolyline(QPolygonF({QPointF(4.5, 8.2), QPointF(7, 10.6), QPointF(11.6, 5.6)}));
                break;
            }
            case Mark::RadioOff:
                painter.setPen(QPen(outline, 1));
                painter.drawEllipse(QPointF(8, 8), 6.5, 6.5);
                break;
            case Mark::RadioOn:
                painter.setPen(Qt::NoPen);
                painter.setBrush(accent);
                painter.drawEllipse(QPointF(8, 8), 7, 7);
                painter.setBrush(onAccent);
                painter.drawEllipse(QPointF(8, 8), 3, 3);
                break;
            }
            painter.end();
            pixmap.save(name + (scale == 2 ? u"@2x.png"_s : u".png"_s));
        }
    }
    return name + u".png"_s;
}

// light and roomy menus: round corners, more air,
// a soft hover instead of the strong highlight bar
void NativeMenu::style(QMenu *menu)
{
    const QPalette p = QApplication::palette();
    const QColor bg = p.color(QPalette::Window);
    const QColor fg = p.color(QPalette::WindowText);
    // the scheme's accent (Palette), the selection colour only without one
    const QColor accent = Palette::self()->valid() ? Palette::self()->accent() : p.color(QPalette::Highlight);
    // white or near black, whichever reads better on it
    auto lin = [](qreal v) { return v <= 0.03928 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4); };
    const qreal lum = 0.2126 * lin(accent.redF()) + 0.7152 * lin(accent.greenF()) + 0.0722 * lin(accent.blueF());
    const QColor onAccent = lum > 0.2 ? QColor(0x1a, 0x1a, 0x1a) : QColor(Qt::white);
    menu->setAttribute(Qt::WA_TranslucentBackground);
    menu->setWindowFlag(Qt::FramelessWindowHint);
    menu->setStyleSheet(uR"(
        QMenu { background: %1; border: 1px solid %2; border-radius: 8px; padding: 4px; }
        QMenu::item { padding: 7px 28px 7px 12px; margin: 1px 0; border-radius: 5px; background: transparent; }
        QMenu::item:selected { background: %3; color: %4; }
        QMenu::item:disabled { color: %5; }
        QMenu::icon { padding-left: 8px; }
        QMenu::separator { height: 1px; background: %2; margin: 4px 8px; }
        QMenu::right-arrow { padding-right: 6px; }
        QMenu::indicator { width: 16px; height: 16px; padding-left: 8px; }
        QMenu::indicator:non-exclusive:unchecked { image: url(%6); }
        QMenu::indicator:non-exclusive:checked { image: url(%7); }
        QMenu::indicator:exclusive:unchecked { image: url(%8); }
        QMenu::indicator:exclusive:checked { image: url(%9); }
        QToolButton { border: none; border-radius: 6px; padding: 8px 6px 6px 6px; background: %10; color: %4; }
        QToolButton:hover { background: %11; }
        QToolButton:disabled { background: transparent; color: %5; }
    )"_s.arg(rgba(bg, translucent() ? 0.78 : 1.0), rgba(fg, 0.12), rgba(fg, 0.09), fg.name(), rgba(fg, 0.38))
        .arg(markImage(Mark::CheckOff, fg, accent, onAccent), markImage(Mark::CheckOn, fg, accent, onAccent),
             markImage(Mark::RadioOff, fg, accent, onAccent), markImage(Mark::RadioOn, fg, accent, onAccent))
        .arg(rgba(fg, 0.06), rgba(fg, 0.14)));
    menu->installEventFilter(this);
}

bool NativeMenu::eventFilter(QObject *watched, QEvent *event)
{
    if (event->type() == QEvent::Show) {
        auto *menu = qobject_cast<QMenu *>(watched);
        if (menu && menu->windowHandle()) {
            // blur only inside the round corners
            QPainterPath path;
            path.addRoundedRect(QRectF(menu->rect()), 8, 8);
            KWindowEffects::enableBlurBehind(menu->windowHandle(), translucent(), QRegion(path.toFillPolygon().toPolygon()));
        }
    }
    return QObject::eventFilter(watched, event);
}

// an icon of the theme by name, or a picture file (an absolute path or a
// file:// address, as some apps give in their .desktop file)
// an entry's text as it is shown: "&" is a letter, not a mnemonic, and a tab
// would start the shortcut column
static QString menuText(QString text)
{
    text.replace(u'\t', u' ');
    text.replace(u'&', u"&&"_s);
    return text;
}

static QIcon iconOf(const QVariant &value)
{
    const QString s = value.typeId() == QMetaType::QUrl ? value.toUrl().toString() : value.toString();
    if (s.isEmpty()) return {};
    if (s.startsWith(u"file://"_s)) return QIcon(QUrl(s).toLocalFile());
    if (s.startsWith(u'/')) return QIcon(s);
    return QIcon::fromTheme(s);
}

void NativeMenu::fill(QMenu *menu, const QVariantList &entries)
{
    style(menu);
    QHash<QString, QActionGroup *> groups;
    for (const QVariant &v : entries) {
        const QVariantMap e = v.toMap();
        if (e.value(u"separator"_s).toBool()) {
            menu->addSeparator();
            continue;
        }
        bool handled = false;
        for (const EntryHandler &handler : std::as_const(entryHandlers())) {
            if (handler(this, menu, e)) {
                handled = true;
                break;
            }
        }
        if (handled) continue;
        if (e.contains(u"iconRow"_s)) {
            // the frequent actions on top: large symbols
            // with their name below, all equally wide
            auto *row = new QWidget(menu);
            auto *layout = new QHBoxLayout(row);
            layout->setContentsMargins(4, 4, 4, 4);
            layout->setSpacing(4);
            QList<QToolButton *> buttons;
            for (const QVariant &b : e.value(u"iconRow"_s).toList()) {
                const QVariantMap m = b.toMap();
                auto *button = new QToolButton(row);
                button->setAutoRaise(true);
                button->setIcon(iconOf(m.value(u"icon"_s)));
                button->setIconSize(QSize(22, 22));
                button->setToolButtonStyle(Qt::ToolButtonTextUnderIcon);
                // "label": a shorter name for under the symbol
                button->setText(menuText(m.value(u"label"_s, m.value(u"text"_s)).toString()));
                QFont caption = button->font();
                caption.setPointSizeF(caption.pointSizeF() * 0.9);
                button->setFont(caption);
                button->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Preferred);
                button->setToolTip(m.value(u"text"_s).toString());
                button->setAccessibleName(m.value(u"text"_s).toString());
                button->setEnabled(m.value(u"enabled"_s, true).toBool());
                const QString id = m.value(u"id"_s).toString();
                m_lastIds << id;
                connect(button, &QToolButton::clicked, this, [this, menu, id] {
                    // the whole menu, also from a submenu
                    QMenu *top = m_menu ? m_menu.data() : menu;
                    top->close();
                    QTimer::singleShot(0, this, [this, id] { Q_EMIT triggered(id); });
                });
                layout->addWidget(button, 1);
                buttons << button;
            }
            int widest = 68;
            for (QToolButton *button : std::as_const(buttons)) {
                button->ensurePolished();
                widest = qMax(widest, button->sizeHint().width());
            }
            for (QToolButton *button : std::as_const(buttons)) button->setMinimumWidth(widest);
            auto *action = new QWidgetAction(menu);
            action->setDefaultWidget(row);
            menu->addAction(action);
            continue;
        }
        const QString text = menuText(e.value(u"text"_s).toString());
        // a check box or radio mark takes the place of the symbol
        const bool mark = e.value(u"checkable"_s).toBool() || !e.value(u"radio"_s).toString().isEmpty();
        const QIcon icon = mark ? QIcon() : iconOf(e.value(u"icon"_s));
        if (e.contains(u"items"_s)) {
            QMenu *sub = menu->addMenu(icon, text);
            sub->setEnabled(e.value(u"enabled"_s, true).toBool());
            fill(sub, e.value(u"items"_s).toList());
            continue;
        }
        const QString shortcut = menuText(e.value(u"shortcut"_s).toString());
        // the key as a hint on the right, without taking it over
        QAction *action = menu->addAction(icon, shortcut.isEmpty() ? text : text + u'\t' + shortcut);
        action->setEnabled(e.value(u"enabled"_s, true).toBool());
        const QString radio = e.value(u"radio"_s).toString();
        if (!radio.isEmpty()) {
            // an exclusive group: the style draws round radio marks
            QActionGroup *&group = groups[radio];
            if (!group) group = new QActionGroup(menu);
            action->setCheckable(true);
            action->setChecked(e.value(u"checked"_s).toBool());
            group->addAction(action);
        } else if (e.value(u"checkable"_s).toBool()) {
            action->setCheckable(true);
            action->setChecked(e.value(u"checked"_s).toBool());
        }
        if (e.value(u"bold"_s).toBool()) {
            QFont f = action->font();
            f.setBold(true);
            action->setFont(f);
            menu->setDefaultAction(action);
        }
        const QString id = e.value(u"id"_s).toString();
        m_lastIds << id;
        if (!m_currentId.isEmpty() && id == m_currentId) m_currentAction = action;
        // after the menu is gone, so what it starts (rename, a dialog) gets
        // the focus
        connect(action, &QAction::triggered, this, [this, id] {
            QTimer::singleShot(0, this, [this, id] { Q_EMIT triggered(id); });
        });
    }
}

void NativeMenu::toggle(QQuickItem *item, qreal x, qreal y, const QVariantList &entries)
{
    if (item == m_item && (opened() || QDateTime::currentMSecsSinceEpoch() - m_closedAt < 350)) {
        close();
        return;
    }
    popup(item, x, y, entries);
}

void NativeMenu::popup(QQuickItem *item, qreal x, qreal y, const QVariantList &entries)
{
    if (!item || !item->window()) return;
    show(item, item->mapToScene(QPointF(x, y)), entries);
}

void NativeMenu::popupAtCursor(QQuickItem *item, const QVariantList &entries)
{
    if (!item || !item->window()) return;
    show(item, item->window()->mapFromGlobal(QCursor::pos()), entries);
}

void NativeMenu::show(QQuickItem *item, QPointF scenePoint, const QVariantList &entries)
{
    if (m_menu) {
        m_menu->close();
        m_menu->deleteLater();
    }
    QQuickWindow *window = item->window();
    m_item = item;
    m_lastIds.clear();
    m_currentAction = nullptr;
    m_lastPoint = scenePoint;

    auto *menu = new QMenu;
    menu->setAttribute(Qt::WA_DeleteOnClose);
    m_menu = menu;
    fill(menu, entries);
    connect(menu, &QMenu::aboutToHide, this, [this] {
        m_closedAt = QDateTime::currentMSecsSinceEpoch();
        QTimer::singleShot(0, this, &NativeMenu::openedChanged);
    });
    connect(menu, &QMenu::aboutToShow, this, &NativeMenu::openedChanged);

    // a popup of the app window: Wayland places it relative to that window
    menu->winId();
    if (QWindow *handle = menu->windowHandle()) handle->setTransientParent(window);
    if (m_minimumWidth > 0) menu->setMinimumWidth(m_minimumWidth);
    QPoint at = window->mapToGlobal(m_lastPoint.toPoint());
    if (m_rightAligned) {
        menu->ensurePolished();
        at.rx() -= menu->sizeHint().width();
    }
    // a drop-down list opens with the chosen entry over the box
    menu->popup(at, m_currentAction);
    Q_EMIT openedChanged();
}
