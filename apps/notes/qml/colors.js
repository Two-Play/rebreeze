/*
    The colours of the notes: soft in a light scheme, deep and muted in a
    dark one, the text readable on each.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
.pragma library

const names = ["yellow", "orange", "pink", "purple", "blue", "teal", "green", "grey"];

const light = {
    yellow: "#fff3b0", orange: "#ffdcb4", pink: "#ffd3e0", purple: "#e7dcff",
    blue: "#d3e8ff", teal: "#caf1e8", green: "#dff3c9", grey: "#ececec"
};
const dark = {
    yellow: "#5a4f24", orange: "#5c4029", pink: "#5b3446", purple: "#453b61",
    blue: "#2c4361", teal: "#244f4a", green: "#3b4f2d", grey: "#3c3c41"
};
// the strong colour of each, for the colour patches
const dots = {
    yellow: "#f2c318", orange: "#f39a3f", pink: "#ec6d9a", purple: "#9a7bee",
    blue: "#4b9bec", teal: "#2db7a3", green: "#7bc14f", grey: "#9a9a9a"
};

function background(name, isDark) {
    return (isDark ? dark : light)[name] || (isDark ? dark : light).yellow;
}
// the bar at the top of a note: a little stronger than the note
function bar(name, isDark) {
    const c = Qt.color(background(name, isDark));
    return isDark ? Qt.tint(c, Qt.rgba(1, 1, 1, 0.07)) : Qt.tint(c, Qt.rgba(0, 0, 0, 0.05));
}
function dot(name) {
    return dots[name] || dots.yellow;
}
function text(isDark) {
    return isDark ? "#f2f2f2" : "#1f1f1f";
}
function subText(isDark) {
    return isDark ? Qt.rgba(1, 1, 1, 0.66) : Qt.rgba(0, 0, 0, 0.6);
}
function link(isDark) {
    return isDark ? "#a7c8ff" : "#0b57d0";
}
function border(isDark) {
    return isDark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.12);
}
