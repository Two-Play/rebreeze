/*
    The Files app's own entries for the shared NativeMenu (ReBreeze.Ui.Native):

        { fileActions: [ urls ], exclude: [ plugin ids ] }

    adds what other apps offer for these files (Ark's compress, …), like
    Dolphin's context menu.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "filemenuentries.h"
#include "nativemenu.h"

#include <KFileItem>
#include <KFileItemActions>
#include <KFileItemListProperties>

#include <QMenu>
#include <QUrl>

using namespace Qt::StringLiterals;

void registerFileMenuEntries()
{
    NativeMenu::addEntryHandler([](NativeMenu *native, QMenu *menu, const QVariantMap &e) {
        if (!e.contains(u"fileActions"_s)) return false;
        KFileItemList items;
        for (const QVariant &u : e.value(u"fileActions"_s).toList()) {
            const QUrl url = u.toUrl().isValid() ? u.toUrl() : QUrl(u.toString());
            KFileItem item(url);
            item.determineMimeType();
            items << item;
        }
        if (items.isEmpty()) return true;
        auto *actions = new KFileItemActions(menu);
        actions->setParentWidget(menu);
        actions->setItemListProperties(KFileItemListProperties(items));
        const int before = menu->actions().size();
        // what the app does itself (packing, unpacking) is left out
        actions->addActionsTo(menu, KFileItemActions::MenuActionSource::All, {}, e.value(u"exclude"_s).toStringList());
        const QList<QAction *> all = menu->actions();
        for (int i = before; i < all.size(); ++i) {
            if (QMenu *sub = all[i]->menu()) native->style(sub);
            if (!all[i]->isSeparator()) native->noteId(u"service:"_s + all[i]->text());
        }
        return true;
    });
}
