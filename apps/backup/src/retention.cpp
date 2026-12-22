// SPDX-License-Identifier: GPL-2.0-or-later
#include "retention.h"

#include <algorithm>
#include <functional>

namespace Backup
{
QSet<int> keep(const QList<QDateTime> &times, const Policy &policy)
{
    QSet<int> kept;
    if (times.isEmpty()) return kept;
    if (policy.keepsAll()) {
        for (int i = 0; i < times.size(); ++i) kept.insert(i);
        return kept;
    }
    QList<int> order(times.size());
    for (int i = 0; i < times.size(); ++i) order[i] = i;
    // newest first
    std::sort(order.begin(), order.end(), [&](int a, int b) { return times[a] > times[b]; });
    kept.insert(order.first());

    struct Rule {
        int count;
        std::function<qint64(const QDateTime &)> bucket;
        qint64 last = -1;
    };
    QList<Rule> rules{
        {policy.hourly, [](const QDateTime &t) { return qint64(t.date().toJulianDay()) * 24 + t.time().hour(); }},
        {policy.daily, [](const QDateTime &t) { return qint64(t.date().toJulianDay()); }},
        {policy.weekly, [](const QDateTime &t) {
             int year;
             const int week = t.date().weekNumber(&year);
             return qint64(year) * 100 + week;
         }},
        {policy.monthly, [](const QDateTime &t) { return qint64(t.date().year()) * 100 + t.date().month(); }},
    };
    for (int i : order) {
        for (Rule &r : rules) {
            if (r.count <= 0) continue;
            const qint64 b = r.bucket(times[i]);
            if (b != r.last) {
                r.last = b;
                r.count--;
                kept.insert(i);
            }
        }
    }
    return kept;
}
}
