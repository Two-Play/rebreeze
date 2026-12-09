/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "rebreezestyle.h"

#include <QStylePlugin>

using namespace Qt::StringLiterals;

class ReBreezeStylePlugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "rebreeze.json")
public:
    QStyle *create(const QString &key) override
    {
        if (key.compare(u"ReBreeze"_s, Qt::CaseInsensitive) == 0) {
            return new ReBreezeStyle;
        }
        return nullptr;
    }
};

#include "plugin.moc"
