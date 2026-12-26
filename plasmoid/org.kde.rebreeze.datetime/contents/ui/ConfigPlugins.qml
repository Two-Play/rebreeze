/*
    The calendar plugins Plasma has (holidays, PIM events, astronomical
    events, …), each with a check box. Loaded on its own by the configuration
    page: without the module the list is simply missing.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.workspace.calendar as PlasmaCalendar

ColumnLayout {
    id: list

    // ids of the plugins that are on
    property var enabledIds: []
    readonly property int count: boxes.count
    signal changed(var list)

    PlasmaCalendar.EventPluginsManager {
        id: manager
        Component.onCompleted: populateEnabledPluginsList(list.enabledIds)
    }
    onEnabledIdsChanged: manager.populateEnabledPluginsList(enabledIds)

    Repeater {
        id: boxes
        model: manager.model
        QQC2.CheckBox {
            required property var model
            text: model.display
            checked: model.checked
            onToggled: {
                model.checked = checked;
                list.changed(manager.enabledPlugins);
            }
        }
    }
}
