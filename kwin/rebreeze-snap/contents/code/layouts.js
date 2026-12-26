/*
    ReBreeze snap layouts: which layouts a screen offers and where their
    areas are. Pure arithmetic, no KWin: every function only takes and
    returns numbers and plain objects.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
.pragma library

// an area as fractions of the screen's usable area
function zone(x, y, w, h) {
    return { x: x, y: y, w: w, h: h };
}

var T = 1 / 3;

// The layouts for a usable area of that size (logical pixels), the most
// common first. A layout is { id, zones: [zone…] }; the areas are listed
// in reading order.
function layoutsFor(width, height) {
    var list = [];
    if (width >= height) {
        // thirds and the wide middle need room: a third of a small screen is too narrow to work in
        var wide = width >= 1600;
        list.push({ id: "halves", zones: [zone(0, 0, 0.5, 1), zone(0.5, 0, 0.5, 1)] });
        list.push({ id: "wide-left", zones: [zone(0, 0, 2 * T, 1), zone(2 * T, 0, T, 1)] });
        if (wide) {
            list.push({ id: "thirds", zones: [zone(0, 0, T, 1), zone(T, 0, T, 1), zone(2 * T, 0, T, 1)] });
        }
        list.push({ id: "half-stack", zones: [zone(0, 0, 0.5, 1), zone(0.5, 0, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)] });
        list.push({ id: "quarters", zones: [zone(0, 0, 0.5, 0.5), zone(0.5, 0, 0.5, 0.5),
                                            zone(0, 0.5, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)] });
        if (wide) {
            list.push({ id: "wide-middle", zones: [zone(0, 0, 0.25, 1), zone(0.25, 0, 0.5, 1), zone(0.75, 0, 0.25, 1)] });
        }
    } else {
        var tall = height >= 1600;
        list.push({ id: "rows", zones: [zone(0, 0, 1, 0.5), zone(0, 0.5, 1, 0.5)] });
        list.push({ id: "tall-top", zones: [zone(0, 0, 1, 2 * T), zone(0, 2 * T, 1, T)] });
        if (tall) {
            list.push({ id: "three-rows", zones: [zone(0, 0, 1, T), zone(0, T, 1, T), zone(0, 2 * T, 1, T)] });
        }
        list.push({ id: "row-stack", zones: [zone(0, 0, 1, 0.5), zone(0, 0.5, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)] });
        list.push({ id: "quarters", zones: [zone(0, 0, 0.5, 0.5), zone(0.5, 0, 0.5, 0.5),
                                            zone(0, 0.5, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)] });
    }
    return list;
}

function layoutById(width, height, id) {
    var list = layoutsFor(width, height);
    for (var i = 0; i < list.length; ++i) {
        if (list[i].id === id) {
            return list[i];
        }
    }
    return null;
}

// The pixels of an area inside the usable area { x, y, width, height }.
// The edges are rounded, not the sizes: neighbours share an edge exactly
// and the areas of a layout fill the usable area without a seam. "gap" is
// left free between two areas (half on each side), not at the screen edge.
function zoneRect(area, z, gap) {
    var g = gap > 0 ? gap : 0;
    var left = Math.round(area.x + z.x * area.width);
    var top = Math.round(area.y + z.y * area.height);
    var right = Math.round(area.x + (z.x + z.w) * area.width);
    var bottom = Math.round(area.y + (z.y + z.h) * area.height);
    if (z.x > 0.001) {
        left += Math.floor(g / 2);
    }
    if (z.y > 0.001) {
        top += Math.floor(g / 2);
    }
    if (z.x + z.w < 0.999) {
        right -= Math.ceil(g / 2);
    }
    if (z.y + z.h < 0.999) {
        bottom -= Math.ceil(g / 2);
    }
    return { x: left, y: top, width: right - left, height: bottom - top };
}

// a rectangle of one usable area carried over to another one (the panel
// moved, the screen changed its size), keeping its share of the area
function moveToArea(rect, from, to) {
    if (from.width <= 0 || from.height <= 0) {
        return rect;
    }
    var left = Math.round(to.x + (rect.x - from.x) / from.width * to.width);
    var top = Math.round(to.y + (rect.y - from.y) / from.height * to.height);
    var right = Math.round(to.x + (rect.x + rect.width - from.x) / from.width * to.width);
    var bottom = Math.round(to.y + (rect.y + rect.height - from.y) / from.height * to.height);
    return { x: left, y: top, width: right - left, height: bottom - top };
}

// how many columns the flyout shows its layouts in
function columnsFor(count) {
    return count <= 4 ? 2 : 3;
}

// The neighbours of a resized area: what the windows next to it have to
// become so that they still meet it. "before" and "after" are the
// rectangle of the resized window, "others" the rectangles of the other
// windows of the layout; returns one rectangle per entry of "others"
// (the same object when nothing changes). Two edges meet when they are
// closer than "slack" pixels and the windows overlap along them.
function followResize(before, after, others, slack, minimum) {
    var s = slack > 0 ? slack : 2;
    var min = minimum > 0 ? minimum : 120;
    function overlap(a0, a1, b0, b1) {
        return Math.min(a1, b1) - Math.max(a0, b0) > 1;
    }
    return others.map(function (o) {
        var r = { x: o.x, y: o.y, width: o.width, height: o.height };
        var changed = false;
        var bRight = before.x + before.width, aRight = after.x + after.width;
        var bBottom = before.y + before.height, aBottom = after.y + after.height;
        // our right edge moved: windows that started there start at the new edge
        if (aRight !== bRight && Math.abs(o.x - bRight) <= s && overlap(o.y, o.y + o.height, before.y, bBottom)) {
            var right = o.x + o.width;
            r.x = Math.min(aRight, right - min);
            r.width = right - r.x;
            changed = true;
        }
        // our left edge moved: windows that ended there end at the new edge
        if (after.x !== before.x && Math.abs(o.x + o.width - before.x) <= s && overlap(o.y, o.y + o.height, before.y, bBottom)) {
            r.width = Math.max(min, after.x - r.x);
            changed = true;
        }
        if (aBottom !== bBottom && Math.abs(o.y - bBottom) <= s && overlap(o.x, o.x + o.width, before.x, bRight)) {
            var bottom = o.y + o.height;
            r.y = Math.min(aBottom, bottom - min);
            r.height = bottom - r.y;
            changed = true;
        }
        if (after.y !== before.y && Math.abs(o.y + o.height - before.y) <= s && overlap(o.x, o.x + o.width, before.x, bRight)) {
            r.height = Math.max(min, after.y - r.y);
            changed = true;
        }
        return changed ? r : o;
    });
}
