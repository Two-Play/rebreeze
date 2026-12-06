/*
    The accent colour of the colour scheme, as the scheme defines it.

    Kirigami.Theme.focusColor follows the selection colour, but ReBreeze
    schemes keep the two apart like Windows 11: a light accent on dark
    surfaces (#60CDFF) and a deeper selection (#0078D4), so folder icons in
    the accent colour stay visible on a selection. Palette reads the accent
    itself ([Colors:View] DecorationFocus in kdeglobals, where Plasma also
    puts an own accent colour) and follows changes live.

        import ReBreeze.Ui.Native
        color: Palette.valid ? Palette.accent : Kirigami.Theme.focusColor

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>

#include <QColor>
#include <QObject>

class Palette : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    // the scheme names an accent (otherwise use Kirigami's focus colour)
    Q_PROPERTY(bool valid READ valid NOTIFY changed)

public:
    static Palette *self();

    QColor accent() const { return m_accent; }
    bool valid() const { return m_accent.isValid(); }

Q_SIGNALS:
    void changed();

private:
    explicit Palette(QObject *parent);
    void read();

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    QColor m_accent;
};
