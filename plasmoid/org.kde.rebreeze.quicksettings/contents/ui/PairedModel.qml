/*
    The paired devices of a Bluetooth devices model: the list shows only these,
    so it counts correctly and its "No paired devices" note can appear.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import org.kde.kitemmodels as KItemModels

KItemModels.KSortFilterProxyModel {
    filterRoleName: "Paired"   // refilter when this role changes
    filterRowCallback: (row, parent) => sourceModel.data(sourceModel.index(row, 0, parent), KItemModels.KRoleNames.role("Paired")) === true
}
