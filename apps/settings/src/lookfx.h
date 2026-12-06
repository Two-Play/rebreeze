/*
    Facts about the KWin effects for the page "Desktop effects": every
    effect this KWin can run (built in, as script package or as plugin)
    with the metadata KDE's effects module shows, and the options of
    effects written as scripts (their config/main.xml), so effects that
    the page knows nothing special about still get their settings.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class LookFx : public QObject
{
    Q_OBJECT
public:
    explicit LookFx(QObject *parent = nullptr);

    // [{id, name, description, category, exclusive, enabledByDefault,
    //   byMethod (KWin decides the default), internal, configurable,
    //   icon, kind ("builtin", "script", "plugin"), userInstalled,
    //   authors, license, website}] sorted by name
    Q_INVOKABLE QVariantList effects() const;
    // the options of a script effect from its config/main.xml:
    // [{key, type ("Bool", "Int", "UInt", "Double", "String", "Color",
    //   "Enum"), def, min, max, label, choices: [{value (name), text}]}]
    Q_INVOKABLE QVariantList scriptOptions(const QString &id) const;
    // moves an effect the user installed (~/.local/share/kwin/effects)
    // to the trash; false if it is not one of those
    Q_INVOKABLE bool removeUserEffect(const QString &id);
};
