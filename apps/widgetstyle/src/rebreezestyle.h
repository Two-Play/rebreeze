/*
    ReBreeze widget style: Breeze (or the style named in kdeglobals
    [ReBreeze] BaseWidgetStyle) with dialogs in the Windows 11 look – the
    button row in a full-width footer band, generous margins and the main
    button filled with the accent colour. Every other widget is drawn by
    the base style unchanged.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>

#include <QHash>
#include <QList>
#include <QMargins>
#include <QPointer>
#include <QProxyStyle>

class QDialog;
class QDialogButtonBox;
class QLayout;
class QPushButton;
class QTextDocument;

class ReBreezeStyle : public QProxyStyle
{
    Q_OBJECT
public:
    ReBreezeStyle();

    // the style drawn under ReBreeze: $REBREEZE_BASE_STYLE, kdeglobals
    // [ReBreeze] BaseWidgetStyle, Breeze, Fusion – never ReBreeze itself
    static QStyle *createBaseStyle();

    void polish(QWidget *widget) override;
    void unpolish(QWidget *widget) override;
    using QProxyStyle::polish;
    using QProxyStyle::unpolish;

    void drawPrimitive(PrimitiveElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget = nullptr) const override;
    void drawControl(ControlElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget = nullptr) const override;
    void drawComplexControl(ComplexControl control, const QStyleOptionComplex *option, QPainter *painter, const QWidget *widget = nullptr) const override;

    // sizes of the dialog look (logical pixels)
    static constexpr int ContentMargin = 24;
    static constexpr int FooterPadding = 20;
    // the smallest dialog at a 10 pt font (Windows 11 ContentDialog:
    // 320–548 wide, at least 184 high); grows with the font
    static constexpr int MinimumWidth = 400;
    static constexpr int MinimumHeight = 184;

protected:
    bool eventFilter(QObject *object, QEvent *event) override;

private:
    struct Footer {
        // the item of the dialog's top-level layout that holds the button
        // box: the box itself, a plain wrapper widget or a nested layout
        QPointer<QWidget> widget;
        QPointer<QLayout> layout;
        QPointer<QDialogButtonBox> box;
    };
    struct DialogState {
        QPointer<QLayout> layout; // the dialog's top-level layout we changed
        QMargins layoutMargins; // its margins before
        bool layoutMarginsDefault = false; // … which were the style's defaults
        Footer footer;
        QMargins footerMargins; // the footer item's margins before
        int gap = 0; // transparent space above the band inside the footer item
        QPointer<QPushButton> accent;
        // minimum size: the width through the button box (so dialogs that
        // size themselves, like QMessageBox, follow), the height on the dialog
        QPointer<QDialogButtonBox> minimumBox;
        int boxMinimumWidth = 0;
        bool heightSet = false;
        bool heightFromLayout = true; // the dialog's minimum height came from its layout
        int minimumHeight = 0;
        // text areas whose viewport we made see-through (the field fill
        // is drawn by their frame)
        QList<QPointer<QWidget>> viewports;
        // … and their documents' margins before (8 px text inset like
        // ReBreeze.Style's TextArea)
        QList<std::pair<QPointer<QTextDocument>, qreal>> documents;
    };

    void watch(QDialog *dialog);
    void update(QDialog *dialog);
    void restore(QDialog *dialog);
    bool excluded(const QDialog *dialog) const;
    Footer findFooter(QDialog *dialog) const;
    QPushButton *pickAccentButton(QDialogButtonBox *box) const;
    void paintFooter(QDialog *dialog);
    QRect footerRect(const QDialog *dialog, const DialogState &state) const;

    void updateMinimumSize(QDialog *dialog, DialogState &state, int side, const QMargins &footerMargins);
    void updateTextAreas(QDialog *dialog, DialogState &state);

    // in a dialog with the ReBreeze look: its controls are drawn like
    // those of ReBreeze.Style (QML)
    bool inStyledDialog(const QWidget *widget) const;
    bool isAccentButton(const QWidget *widget) const;
    void drawField(QPainter *painter, const QRect &rect, const QPalette &palette, bool enabled, bool focused, bool hovered) const;
    void drawHoverFill(QPainter *painter, const QStyleOption *option) const;
    void drawAccentPanel(const QStyleOption *option, QPainter *painter) const;
    void readAccent();
    QColor accent(const QPalette &palette) const;

    QHash<QDialog *, DialogState> m_dialogs;
    QHash<QDialog *, bool> m_watched; // value: excluded (file dialogs, …)
    KSharedConfigPtr m_config;
    KConfigWatcher::Ptr m_watcher;
    QColor m_accent;
};
