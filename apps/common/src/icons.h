/*
    What an icon looks like in the active theme, for ReBreeze.Ui: only a
    single-colour (symbolic) icon may be tinted as a mask. A colourful icon
    tinted that way loses its inner drawing and becomes a filled square
    (the Fluent tiles of the settings), so it keeps its own colours.

        Kirigami.Icon { source: Icons.symbolic(name); isMask: Icons.monochrome(source) }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QObject>

class Icons : public QObject
{
    Q_OBJECT

public:
    static Icons *self();

    // the icon has one colour only (or there is none: nothing to spoil)
    Q_INVOKABLE bool monochrome(const QString &name);
    // a single-colour form of the icon: the name itself when it is one,
    // otherwise name-symbolic when the theme has it (the ReBreeze Fluent
    // tiles all have one), else the name unchanged
    Q_INVOKABLE QString symbolic(const QString &name);

Q_SIGNALS:
    // the icon theme changed: what was asked before may look different now
    void changed();

private:
    void themeMayHaveChanged();
    explicit Icons(QObject *parent = nullptr);
    QHash<QString, bool> m_monochrome;
    QString m_theme;
};
