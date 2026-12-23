/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "rebreezestyle.h"

#include <KConfigGroup>

#include <QApplication>
#include <QBoxLayout>
#include <QDialog>
#include <QDialogButtonBox>
#include <QEvent>
#include <QFormLayout>
#include <QGridLayout>
#include <QPainter>
#include <QPainterPath>
#include <QPushButton>
#include <QAbstractSpinBox>
#include <QComboBox>
#include <QLineEdit>
#include <QPlainTextEdit>
#include <QTextDocument>
#include <QTextEdit>
#include <QStandardPaths>
#include <QStyleFactory>
#include <QStyleOptionButton>

using namespace Qt::StringLiterals;

namespace
{
// set on the one button per dialog that is drawn in the accent colour
constexpr const char *AccentProperty = "_rebreeze_accent";

QColor mix(const QColor &a, const QColor &b, qreal amount)
{
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * amount,
                            a.greenF() + (b.greenF() - a.greenF()) * amount,
                            a.blueF() + (b.blueF() - a.blueF()) * amount);
}

bool isDark(const QColor &window)
{
    return window.lightnessF() < 0.5;
}

qreal luminance(const QColor &c)
{
    auto lin = [](qreal v) {
        return v <= 0.03928 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * lin(c.redF()) + 0.7152 * lin(c.greenF()) + 0.0722 * lin(c.blueF());
}

// text on a filled accent surface: dark on light accents, white on dark
// ones (Style.accentText); 0.2 is where both have the same contrast
QColor onAccent(const QColor &accent)
{
    return luminance(accent) > 0.2 ? QColor(0x1a, 0x1a, 0x1a) : QColor(Qt::white);
}

// the footer band: lighter-tinted on dark schemes, a bit darker on light
// ones (content dialogs)
QColor footerColor(const QPalette &palette)
{
    const QColor window = palette.color(QPalette::Window);
    return isDark(window) ? mix(window, Qt::white, 0.045) : mix(window, Qt::black, 0.035);
}

QColor separatorColor(const QPalette &palette)
{
    const QColor window = palette.color(QPalette::Window);
    return isDark(window) ? mix(window, Qt::white, 0.09) : mix(window, Qt::black, 0.09);
}

bool containsWidget(QLayout *layout, QWidget *widget)
{
    for (int i = 0; i < layout->count(); ++i) {
        QLayoutItem *item = layout->itemAt(i);
        if (QWidget *w = item->widget()) {
            if (w == widget || w->isAncestorOf(widget)) {
                return true;
            }
        } else if (QLayout *l = item->layout()) {
            if (containsWidget(l, widget)) {
                return true;
            }
        }
    }
    return false;
}

// is the item at index the bottom row of the layout, with nothing visible
// next to or below it?
bool isLastRow(QLayout *layout, int index)
{
    if (auto *box = qobject_cast<QBoxLayout *>(layout)) {
        if (box->direction() != QBoxLayout::TopToBottom) {
            return false;
        }
        for (int i = index + 1; i < box->count(); ++i) {
            if (!box->itemAt(i)->isEmpty()) {
                return false;
            }
        }
        return true;
    }
    if (auto *grid = qobject_cast<QGridLayout *>(layout)) {
        int row, column, rowSpan, columnSpan;
        grid->getItemPosition(index, &row, &column, &rowSpan, &columnSpan);
        for (int i = 0; i < grid->count(); ++i) {
            if (i == index || grid->itemAt(i)->isEmpty()) {
                continue;
            }
            int r, c, rs, cs;
            grid->getItemPosition(i, &r, &c, &rs, &cs);
            if (r + rs - 1 >= row) {
                return false;
            }
        }
        return true;
    }
    if (auto *form = qobject_cast<QFormLayout *>(layout)) {
        int row;
        QFormLayout::ItemRole role;
        form->getItemPosition(index, &row, &role);
        for (int i = 0; i < form->count(); ++i) {
            if (i == index || form->itemAt(i)->isEmpty()) {
                continue;
            }
            int r;
            QFormLayout::ItemRole ro;
            form->getItemPosition(i, &r, &ro);
            if (r >= row) {
                return false;
            }
        }
        return true;
    }
    return false;
}

int verticalSpacing(QLayout *layout, const QWidget *dialog)
{
    int spacing = -1;
    if (auto *grid = qobject_cast<QGridLayout *>(layout)) {
        spacing = grid->verticalSpacing();
    } else if (auto *form = qobject_cast<QFormLayout *>(layout)) {
        spacing = form->verticalSpacing();
    } else {
        spacing = layout->spacing();
    }
    if (spacing < 0) {
        spacing = dialog->style()->pixelMetric(QStyle::PM_LayoutVerticalSpacing, nullptr, dialog);
    }
    return qMax(0, spacing);
}

bool sameMargins(const QMargins &m, int left, int top, int right, int bottom)
{
    return m.left() == left && m.top() == top && m.right() == right && m.bottom() == bottom;
}
}

QStyle *ReBreezeStyle::createBaseStyle()
{
    QStringList names;
    names << qEnvironmentVariable("REBREEZE_BASE_STYLE");
    names << KSharedConfig::openConfig(u"kdeglobals"_s)->group(u"ReBreeze"_s).readEntry("BaseWidgetStyle", QString());
    names << u"Breeze"_s << u"Fusion"_s;
    for (const QString &name : std::as_const(names)) {
        if (name.isEmpty() || name.compare("ReBreeze"_L1, Qt::CaseInsensitive) == 0) {
            continue;
        }
        if (QStyle *style = QStyleFactory::create(name)) {
            return style;
        }
    }
    return nullptr; // QProxyStyle falls back to the platform's default
}

ReBreezeStyle::ReBreezeStyle()
    : QProxyStyle(createBaseStyle())
    , m_config(KSharedConfig::openConfig(u"kdeglobals"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    setObjectName(u"ReBreeze"_s);
    readAccent();
    // an own scheme of this application (KColorSchemeManager)
    QT_IGNORE_DEPRECATIONS(connect(qApp, &QGuiApplication::paletteChanged, this, [this] { readAccent(); });)
    // a new colour scheme or accent (plasma-apply-colorscheme notifies)
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
        if (!group.name().startsWith(u"Colors:"_s) && group.name() != u"General"_s) {
            return;
        }
        readAccent();
        for (auto it = m_dialogs.cbegin(); it != m_dialogs.cend(); ++it) {
            it.key()->update();
            if (it->accent) {
                it->accent->update();
            }
        }
    });
}

// the scheme this application runs with (KColorSchemeManager keeps the name
// in the app's own config), else the system's: kdeglobals
static KSharedConfig::Ptr activeScheme(const KSharedConfig::Ptr &fallback)
{
    QString name = KSharedConfig::openConfig()->group(u"UiSettings"_s).readEntry("ColorScheme");
    name.remove(u' ');
    if (name.isEmpty() || name == u"Default"_s || name.contains(u'/')) return fallback;
    const QString file = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"color-schemes/"_s + name + u".colors"_s);
    return file.isEmpty() ? fallback : KSharedConfig::openConfig(file, KConfig::SimpleConfig);
}

void ReBreezeStyle::readAccent()
{
    const QList<int> rgb = activeScheme(m_config)->group(u"Colors:View"_s).readEntry("DecorationFocus", QList<int>{});
    m_accent = rgb.size() >= 3 ? QColor(rgb[0], rgb[1], rgb[2]) : QColor();
}

QColor ReBreezeStyle::accent(const QPalette &palette) const
{
    return m_accent.isValid() ? m_accent : palette.color(QPalette::Highlight);
}

// ---- dialogs ------------------------------------------------------------

void ReBreezeStyle::polish(QWidget *widget)
{
    // our event filter before the base style's: the last one installed
    // sees an event first, so the band is painted after a background the
    // base style paints itself (Klassy does)
    auto *dialog = qobject_cast<QDialog *>(widget);
    if (dialog) {
        watch(dialog);
    }
    QProxyStyle::polish(widget);
    if (dialog) {
        update(dialog);
    } else if (auto *box = qobject_cast<QDialogButtonBox *>(widget)) {
        // the box can be polished (and added) after its dialog
        if (auto *dialog = qobject_cast<QDialog *>(box->window()); dialog && m_watched.contains(dialog)) {
            update(dialog);
        }
    }
}

void ReBreezeStyle::unpolish(QWidget *widget)
{
    if (auto *dialog = qobject_cast<QDialog *>(widget); dialog && m_watched.contains(dialog)) {
        restore(dialog);
        dialog->removeEventFilter(this);
        disconnect(dialog, &QObject::destroyed, this, nullptr);
        m_watched.remove(dialog);
    }
    QProxyStyle::unpolish(widget);
}

void ReBreezeStyle::watch(QDialog *dialog)
{
    if (m_watched.contains(dialog)) {
        return;
    }
    m_watched.insert(dialog, excluded(dialog));
    dialog->installEventFilter(this);
    connect(dialog, &QObject::destroyed, this, [this, dialog] {
        m_dialogs.remove(dialog);
        m_watched.remove(dialog);
    });
}

// dialogs with a layout of their own that a footer band would cut through
bool ReBreezeStyle::excluded(const QDialog *dialog) const
{
    static const char *const classes[] = {"QFileDialog", "QColorDialog", "QFontDialog", "QPrintDialog", "QPageSetupDialog", "QPrintPreviewDialog", "QWizard"};
    for (const char *name : classes) {
        if (dialog->inherits(name)) {
            return true;
        }
    }
    if (dialog->testAttribute(Qt::WA_TranslucentBackground) || dialog->property("_rebreeze_plain").toBool()) {
        return true;
    }
    // KDE's file dialog (plasma-integration) wraps a KFileWidget
    const auto children = dialog->findChildren<QWidget *>();
    for (const QWidget *child : children) {
        if (child->inherits("KFileWidget")) {
            return true;
        }
    }
    return false;
}

ReBreezeStyle::Footer ReBreezeStyle::findFooter(QDialog *dialog) const
{
    QLayout *layout = dialog->layout();
    if (!layout) {
        return {};
    }
    const auto boxes = dialog->findChildren<QDialogButtonBox *>();
    for (QDialogButtonBox *box : boxes) {
        if (box->window() != dialog || box->isHidden() || box->orientation() != Qt::Horizontal) {
            continue;
        }
        // only plain, see-through containers between the box and the dialog
        bool plain = true;
        for (QWidget *w = box->parentWidget(); w && w != dialog; w = w->parentWidget()) {
            if (w->metaObject() != &QWidget::staticMetaObject || w->autoFillBackground()) {
                plain = false;
                break;
            }
        }
        if (!plain) {
            continue;
        }
        for (int i = 0; i < layout->count(); ++i) {
            QLayoutItem *item = layout->itemAt(i);
            Footer footer;
            if (QWidget *w = item->widget(); w && (w == box || w->isAncestorOf(box))) {
                footer.widget = w;
            } else if (QLayout *l = item->layout(); l && containsWidget(l, box)) {
                footer.layout = l;
            } else {
                continue;
            }
            if (!isLastRow(layout, i)) {
                break;
            }
            footer.box = box;
            return footer;
        }
    }
    return {};
}

QPushButton *ReBreezeStyle::pickAccentButton(QDialogButtonBox *box) const
{
    QPushButton *first = nullptr;
    const auto buttons = box->buttons();
    for (QAbstractButton *b : buttons) {
        auto *button = qobject_cast<QPushButton *>(b);
        const auto role = box->buttonRole(b);
        if (!button || (role != QDialogButtonBox::AcceptRole && role != QDialogButtonBox::YesRole)) {
            continue;
        }
        if (button->isDefault()) {
            return button;
        }
        if (!first) {
            first = button;
        }
    }
    return first;
}

// sets the margins and the accent button (again: QMessageBox builds a new
// layout when its texts change); idempotent, so it can run on every
// layout request
void ReBreezeStyle::update(QDialog *dialog)
{
    if (m_watched.value(dialog, true)) {
        return;
    }
    const Footer footer = findFooter(dialog);
    if (!footer.box) {
        restore(dialog);
        return;
    }
    const bool fresh = !m_dialogs.contains(dialog);
    DialogState &state = m_dialogs[dialog];
    QLayout *layout = dialog->layout();
    if (fresh) {
        // was the minimum height the layout's, or one of the dialog's own?
        state.minimumHeight = dialog->minimumHeight();
        state.heightFromLayout = state.minimumHeight == 0 || state.minimumHeight == layout->totalMinimumSize().height();
    }

    // the content: 24 px on every side but the bottom; dialogs that put
    // their content edge to edge keep that
    if (state.layout != layout) {
        state.layout = layout;
        state.layoutMargins = layout->contentsMargins();
        const QMargins m = state.layoutMargins;
        state.layoutMarginsDefault = m.left() == pixelMetric(PM_LayoutLeftMargin, nullptr, dialog)
            && m.top() == pixelMetric(PM_LayoutTopMargin, nullptr, dialog) && m.right() == pixelMetric(PM_LayoutRightMargin, nullptr, dialog)
            && m.bottom() == pixelMetric(PM_LayoutBottomMargin, nullptr, dialog);
    }
    const QMargins orig = state.layoutMargins;
    const bool edgeToEdge = orig.left() == 0 && orig.right() == 0 && orig.top() == 0;
    const int side = edgeToEdge ? 0 : ContentMargin;
    const int top = edgeToEdge ? 0 : ContentMargin;
    if (!sameMargins(layout->contentsMargins(), side, top, side, 0)) {
        layout->setContentsMargins(side, top, side, 0);
    }

    // the footer: the box with padding, the band starts gap px below the
    // content so content and buttons are ContentMargin apart
    const bool sameFooter = state.footer.widget == footer.widget && state.footer.layout == footer.layout;
    if (!sameFooter) {
        if (state.footer.widget) {
            state.footer.widget->setContentsMargins(state.footerMargins);
        } else if (state.footer.layout) {
            state.footer.layout->setContentsMargins(state.footerMargins);
        }
        state.footerMargins = footer.widget ? footer.widget->contentsMargins() : footer.layout->contentsMargins();
    }
    state.footer = footer;
    state.gap = qMax(0, ContentMargin - verticalSpacing(layout, dialog));
    const int pad = ContentMargin - side;
    const QMargins want(state.footerMargins.left() + pad, state.gap + FooterPadding, state.footerMargins.right() + pad, FooterPadding);
    if (footer.widget && footer.widget->contentsMargins() != want) {
        footer.widget->setContentsMargins(want);
    } else if (footer.layout && footer.layout->contentsMargins() != want) {
        footer.layout->setContentsMargins(want);
    }

    updateMinimumSize(dialog, state, side, want);
    updateTextAreas(dialog, state);

    QPushButton *accent = pickAccentButton(footer.box);
    if (state.accent != accent) {
        if (state.accent) {
            state.accent->setProperty(AccentProperty, QVariant());
            state.accent->update();
        }
        state.accent = accent;
        if (accent) {
            accent->setProperty(AccentProperty, true);
            accent->update();
        }
    }
    dialog->update();
}

void ReBreezeStyle::restore(QDialog *dialog)
{
    auto it = m_dialogs.find(dialog);
    if (it == m_dialogs.end()) {
        return;
    }
    const DialogState state = *it;
    m_dialogs.erase(it);
    if (state.layout && state.layout == dialog->layout()) {
        if (state.layoutMarginsDefault) {
            state.layout->unsetContentsMargins();
        } else {
            state.layout->setContentsMargins(state.layoutMargins);
        }
    }
    if (state.footer.widget) {
        state.footer.widget->setContentsMargins(state.footerMargins);
    } else if (state.footer.layout) {
        state.footer.layout->setContentsMargins(state.footerMargins);
    }
    if (state.accent) {
        state.accent->setProperty(AccentProperty, QVariant());
        state.accent->update();
    }
    if (state.minimumBox) {
        state.minimumBox->setMinimumWidth(state.boxMinimumWidth);
    }
    if (state.heightSet) {
        // 0 hands the minimum height back to the layout
        dialog->setMinimumHeight(state.heightFromLayout ? 0 : state.minimumHeight);
        if (dialog->layout()) {
            dialog->layout()->invalidate();
        }
    }
    for (const auto &[document, margin] : state.documents) {
        if (document) {
            document->setDocumentMargin(margin);
        }
    }
    for (const QPointer<QWidget> &viewport : state.viewports) {
        if (viewport) {
            viewport->setAutoFillBackground(true);
        }
    }
    dialog->update();
}

void ReBreezeStyle::updateMinimumSize(QDialog *dialog, DialogState &state, int side, const QMargins &footerMargins)
{
    const QFont font = dialog->font();
    const qreal scale = qMax(0.75, font.pointSizeF() > 0 ? font.pointSizeF() / 10.0 : font.pixelSize() / 13.333);
    const int minWidth = qRound(MinimumWidth * scale);
    const int minHeight = qRound(MinimumHeight * scale);

    // the width through the button box: part of the layout's minimum, so
    // it also holds for dialogs that compute their own size (QMessageBox)
    QDialogButtonBox *box = state.footer.box;
    if (state.minimumBox != box) {
        if (state.minimumBox) {
            state.minimumBox->setMinimumWidth(state.boxMinimumWidth);
        }
        state.minimumBox = box;
        state.boxMinimumWidth = box->minimumWidth();
    }
    const int boxWidth = qMax(state.boxMinimumWidth, minWidth - 2 * side - footerMargins.left() - footerMargins.right());
    if (box->minimumWidth() != boxWidth) {
        box->setMinimumWidth(boxWidth);
    }

    // the height on the dialog, never below what its layout needs (checked
    // again on every layout request); not for dialogs with a fixed height
    // or one they compute themselves
    if (dialog->inherits("QMessageBox") || (!state.heightSet && dialog->maximumHeight() < QWIDGETSIZE_MAX)) {
        return;
    }
    const int height = qMax(qMax(minHeight, dialog->layout()->totalMinimumSize().height()), state.heightFromLayout ? 0 : state.minimumHeight);
    state.heightSet = true;
    if (dialog->minimumHeight() != height) {
        dialog->setMinimumHeight(height);
    }
}

// text areas (QTextEdit, QPlainTextEdit) get the field look from their
// frame; their viewport must not cover it
void ReBreezeStyle::updateTextAreas(QDialog *dialog, DialogState &state)
{
    const auto areas = dialog->findChildren<QAbstractScrollArea *>();
    for (QAbstractScrollArea *area : areas) {
        if (area->window() != dialog || (!qobject_cast<QTextEdit *>(area) && !qobject_cast<QPlainTextEdit *>(area))
            || area->frameShape() != QFrame::StyledPanel) {
            continue;
        }
        QWidget *viewport = area->viewport();
        if (viewport && viewport->autoFillBackground()) {
            viewport->setAutoFillBackground(false);
            state.viewports.append(viewport);
            auto *text = qobject_cast<QTextEdit *>(area);
            QTextDocument *document = text ? text->document() : static_cast<QPlainTextEdit *>(area)->document();
            if (document) {
                state.documents.append({document, document->documentMargin()});
                document->setDocumentMargin(document->documentMargin() + 4);
            }
        }
    }
}

QRect ReBreezeStyle::footerRect(const QDialog *dialog, const DialogState &state) const
{
    int top;
    if (state.footer.widget) {
        top = state.footer.widget->geometry().top();
    } else if (state.footer.layout) {
        top = state.footer.layout->geometry().top();
    } else {
        return {};
    }
    top += state.gap;
    return QRect(0, top, dialog->width(), dialog->height() - top);
}

void ReBreezeStyle::paintFooter(QDialog *dialog)
{
    const auto it = m_dialogs.constFind(dialog);
    if (it == m_dialogs.cend()) {
        return;
    }
    const QRect band = footerRect(dialog, *it);
    if (band.isEmpty()) {
        return;
    }
    QPainter painter(dialog);
    painter.fillRect(band, footerColor(dialog->palette()));
    painter.fillRect(QRect(band.left(), band.top(), band.width(), 1), separatorColor(dialog->palette()));
}

bool ReBreezeStyle::eventFilter(QObject *object, QEvent *event)
{
    if (auto *dialog = qobject_cast<QDialog *>(object)) {
        switch (event->type()) {
        case QEvent::Show:
        case QEvent::LayoutRequest:
            update(dialog);
            break;
        case QEvent::Paint:
            // the dialog itself paints nothing: the band goes on top of its
            // background, below its children
            paintFooter(dialog);
            break;
        default:
            break;
        }
    }
    return QProxyStyle::eventFilter(object, event);
}

// ---- controls (only in dialogs with the ReBreeze look) -----------------

bool ReBreezeStyle::inStyledDialog(const QWidget *widget) const
{
    if (!widget) {
        return false;
    }
    auto *dialog = qobject_cast<QDialog *>(widget->window());
    return dialog && m_dialogs.contains(dialog);
}

bool ReBreezeStyle::isAccentButton(const QWidget *widget) const
{
    return widget && widget->property(AccentProperty).toBool();
}

namespace
{
// ReBreeze.Style shows the focus only when it came by keyboard, and its
// hover is a soft fill instead of the base style's accent outline
QStyle::State calmState(QStyle::State state)
{
    state &= ~QStyle::State_MouseOver;
    if (!(state & QStyle::State_KeyboardFocusChange)) {
        state &= ~QStyle::State_HasFocus;
    }
    return state;
}

bool embeddedEditor(const QWidget *widget)
{
    const QWidget *parent = widget ? widget->parentWidget() : nullptr;
    return qobject_cast<const QAbstractSpinBox *>(parent) || qobject_cast<const QComboBox *>(parent);
}
}

// FieldFrame.qml: a soft field surface with a hairline; hover darkens the
// line, keyboard focus turns it accent with an accent bar at the bottom
void ReBreezeStyle::drawField(QPainter *painter, const QRect &rect, const QPalette &palette, bool enabled, bool focused, bool hovered) const
{
    const QColor window = palette.color(QPalette::Active, QPalette::Window);
    const QColor text = palette.color(QPalette::Active, QPalette::WindowText);
    const bool dark = isDark(window);
    const QColor fill = dark ? mix(window, Qt::white, 0.05) : mix(window, Qt::white, 0.85);
    const QColor border = focused ? accent(palette)
        : hovered && enabled ? mix(fill, text, dark ? 0.16 : 0.22)
        : dark ? mix(fill, Qt::white, 0.07) : mix(fill, Qt::black, 0.09);
    const qreal radius = 6;
    painter->save();
    painter->setRenderHint(QPainter::Antialiasing);
    if (!enabled) {
        painter->setOpacity(0.5);
    }
    painter->setPen(QPen(border, 1));
    painter->setBrush(fill);
    painter->drawRoundedRect(QRectF(rect).adjusted(0.5, 0.5, -0.5, -0.5), radius, radius);
    if (focused) {
        painter->setPen(Qt::NoPen);
        painter->setBrush(accent(palette));
        painter->drawRoundedRect(QRectF(rect.left() + radius, rect.bottom() + 1 - 2, rect.width() - 2 * radius, 2), 1, 1);
    }
    painter->restore();
}

// HoverFill.qml: the text colour, faint on hover, a bit stronger pressed
void ReBreezeStyle::drawHoverFill(QPainter *painter, const QStyleOption *option) const
{
    if (!(option->state & State_Enabled)) {
        return;
    }
    const qreal alpha = (option->state & (State_Sunken | State_On)) ? 0.13 : (option->state & State_MouseOver) ? 0.08 : 0;
    if (alpha == 0) {
        return;
    }
    QColor color = option->palette.color(QPalette::ButtonText);
    color.setAlphaF(alpha);
    painter->save();
    painter->setRenderHint(QPainter::Antialiasing);
    painter->setPen(Qt::NoPen);
    painter->setBrush(color);
    painter->drawRoundedRect(QRectF(option->rect).adjusted(1, 1, -1, -1), 5, 5);
    painter->restore();
}

// AccentButton.qml: accent fill, a little lighter on hover, darker
// pressed, faint when disabled; a 2 px ring in the text colour for
// keyboard focus
void ReBreezeStyle::drawAccentPanel(const QStyleOption *option, QPainter *painter) const
{
    const QColor window = option->palette.color(QPalette::Active, QPalette::Window);
    const QColor base = accent(option->palette);
    QColor fill = base;
    if (!(option->state & State_Enabled)) {
        fill = mix(window, base, 0.35);
    } else if (option->state & (State_Sunken | State_On)) {
        fill = base.darker(115);
    } else if (option->state & State_MouseOver) {
        fill = base.lighter(108);
    }
    const qreal radius = 6;
    const QRectF rect = QRectF(option->rect).adjusted(1, 1, -1, -1);
    painter->save();
    painter->setRenderHint(QPainter::Antialiasing);
    painter->setPen(Qt::NoPen);
    painter->setBrush(fill);
    painter->drawRoundedRect(rect, radius, radius);
    if ((option->state & State_HasFocus) && (option->state & State_KeyboardFocusChange) && (option->state & State_Enabled)) {
        painter->setBrush(Qt::NoBrush);
        painter->setPen(QPen(option->palette.color(QPalette::Active, QPalette::WindowText), 2));
        painter->drawRoundedRect(rect.adjusted(1, 1, -1, -1), radius - 1, radius - 1);
    }
    painter->restore();
}

void ReBreezeStyle::drawPrimitive(PrimitiveElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget) const
{
    if (isAccentButton(widget)) {
        if (element == PE_PanelButtonCommand) {
            drawAccentPanel(option, painter);
            return;
        }
        if (element == PE_FrameDefaultButton || element == PE_FrameFocusRect) {
            return; // drawn with the panel
        }
    }
    if ((element == PE_PanelLineEdit || element == PE_FrameLineEdit) && qobject_cast<const QLineEdit *>(widget) && inStyledDialog(widget)) {
        // the editor inside a spin box or combo box: the box draws the field
        if (embeddedEditor(widget)) {
            return;
        }
        const auto *frame = qstyleoption_cast<const QStyleOptionFrame *>(option);
        if (frame && frame->lineWidth > 0) {
            if (element == PE_PanelLineEdit) {
                const bool readOnly = static_cast<const QLineEdit *>(widget)->isReadOnly();
                drawField(painter, option->rect, option->palette, option->state & State_Enabled, !readOnly && (option->state & State_HasFocus),
                          !readOnly && (option->state & State_MouseOver));
            }
            return;
        }
    }
    QProxyStyle::drawPrimitive(element, option, painter, widget);
}

void ReBreezeStyle::drawControl(ControlElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget) const
{
    if (isAccentButton(widget)) {
        if (element == CE_PushButtonBevel) {
            drawAccentPanel(option, painter);
            return;
        }
        if (element == CE_PushButtonLabel) {
            if (const auto *button = qstyleoption_cast<const QStyleOptionButton *>(option)) {
                QStyleOptionButton copy(*button);
                QColor text = onAccent(accent(option->palette));
                if (!(option->state & State_Enabled)) {
                    text.setAlphaF(0.7);
                }
                for (auto role : {QPalette::ButtonText, QPalette::HighlightedText, QPalette::WindowText, QPalette::Text}) {
                    copy.palette.setColor(role, text);
                }
                // the base style shows focus and hover through the label too
                copy.state &= ~(State_HasFocus | State_MouseOver);
                copy.state |= State_Enabled; // the colour above already says disabled
                painter->save();
                QFont font = painter->font();
                font.setWeight(QFont::DemiBold);
                painter->setFont(font);
                QProxyStyle::drawControl(element, &copy, painter, widget);
                painter->restore();
                return;
            }
        }
    }
    if (inStyledDialog(widget)) {
        const auto *button = qstyleoption_cast<const QStyleOptionButton *>(option);
        if ((element == CE_PushButtonBevel || element == CE_PushButtonLabel) && button && !(button->features & QStyleOptionButton::Flat)
            && qobject_cast<const QPushButton *>(widget)) {
            QStyleOptionButton copy(*button);
            copy.state = calmState(copy.state);
            QProxyStyle::drawControl(element, &copy, painter, widget);
            if (element == CE_PushButtonBevel) {
                drawHoverFill(painter, option);
            }
            return;
        }
        if (element == CE_ShapedFrame && (qobject_cast<const QTextEdit *>(widget) || qobject_cast<const QPlainTextEdit *>(widget))
            && static_cast<const QFrame *>(widget)->frameShape() == QFrame::StyledPanel) {
            const auto *text = qobject_cast<const QTextEdit *>(widget);
            const auto *plain = qobject_cast<const QPlainTextEdit *>(widget);
            const bool readOnly = text ? text->isReadOnly() : plain->isReadOnly();
            drawField(painter, option->rect, option->palette, option->state & State_Enabled, !readOnly && widget->hasFocus(),
                      !readOnly && widget->underMouse());
            return;
        }
    }
    QProxyStyle::drawControl(element, option, painter, widget);
}

void ReBreezeStyle::drawComplexControl(ComplexControl control, const QStyleOptionComplex *option, QPainter *painter, const QWidget *widget) const
{
    if (inStyledDialog(widget)) {
        if (const auto *spin = qstyleoption_cast<const QStyleOptionSpinBox *>(option); control == CC_SpinBox && spin && spin->frame) {
            const auto *spinBox = qobject_cast<const QAbstractSpinBox *>(widget);
            const bool readOnly = spinBox && spinBox->isReadOnly();
            drawField(painter, option->rect, option->palette, option->state & State_Enabled, !readOnly && (option->state & State_HasFocus),
                      !readOnly && (option->state & State_MouseOver));
            QStyleOptionSpinBox copy(*spin);
            copy.subControls &= ~SC_SpinBoxFrame;
            copy.state &= ~(State_HasFocus | State_MouseOver);
            QProxyStyle::drawComplexControl(control, &copy, painter, widget);
            return;
        }
        if (const auto *combo = qstyleoption_cast<const QStyleOptionComboBox *>(option); control == CC_ComboBox && combo && combo->frame) {
            QStyleOptionComboBox copy(*combo);
            if (combo->editable) {
                drawField(painter, option->rect, option->palette, option->state & State_Enabled, option->state & State_HasFocus,
                          option->state & State_MouseOver);
                copy.subControls &= ~SC_ComboBoxFrame;
                copy.state &= ~(State_HasFocus | State_MouseOver);
                QProxyStyle::drawComplexControl(control, &copy, painter, widget);
            } else {
                copy.state = calmState(copy.state);
                QProxyStyle::drawComplexControl(control, &copy, painter, widget);
                drawHoverFill(painter, option);
            }
            return;
        }
    }
    QProxyStyle::drawComplexControl(control, option, painter, widget);
}
