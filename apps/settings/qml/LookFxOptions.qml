/*
    The options of the KWin effects that have settings in KDE's effects
    module, with the same keys, limits and defaults (taken from the
    effects' own configuration dialogs). Each effect: group in kwinrc
    (default "Effect-<id>"), options and links to other pages (shortcuts,
    screen edges). An option:

      key, type ("bool", "int", "real", "choice", "color", "font", "file"),
      title, subtitle, def, from, to, step, suffix, fromText, toText,
      choices [{value, text}], showIf: {key: value}, hideIf: {key: value},
      also: function(value) → {key: value} written together with it

    Effects written as scripts that are not listed here get their options
    from their own config/main.xml (LookFx.scriptOptions).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

QtObject {
    readonly property var edges: [
        { value: 0, text: i18n("Top") },
        { value: 1, text: i18n("Right") },
        { value: 2, text: i18n("Bottom") },
        { value: 3, text: i18n("Left") }
    ]
    // the presets behind the wobbliness slider, as KDE's dialog sets them
    readonly property var wobbly: [[15, 80, 10], [10, 85, 10], [6, 90, 10], [3, 92, 20], [1, 97, 25]]
    readonly property var shortcutsLink: { "page": "@shortcuts", "title": i18n("Keyboard shortcut"), "subtitle": i18n("Change the keys that start this effect"), "icon": "input-keyboard" }
    readonly property var edgesLink: { "page": "@screenedges", "title": i18n("Screen edges"), "subtitle": i18n("Start this effect by pushing the pointer into a corner"), "icon": "transform-move" }

    function modifiers(prefix, defs) {
        const names = ["Alt", "Ctrl", "Shift", "Meta"];
        const keys = prefix === "" ? ["Alt", "Control", "Shift", "Meta"] : [prefix + "alt", prefix + "control", prefix + "shift", prefix + "meta"];
        return keys.map((k, i) => ({ key: k, type: "bool", title: i18n("Hold %1", names[i]), def: defs[i] }));
    }

    // ---- Rounded corners ----------------------------------------------
    // the colour roles its colour lists offer (the numbers of QPalette)
    readonly property var paletteRoles: [
        i18n("Window text"), i18n("Button"), i18nc("colour role", "Light"), i18n("Midlight"), i18nc("colour role", "Dark"), i18n("Mid"),
        i18n("Text"), i18n("Bright text"), i18n("Button text"), i18n("Base"), i18n("Window"), i18n("Shadow"),
        i18n("Highlight (accent colour)"), i18n("Highlighted text"), i18n("Link"), i18n("Visited link"),
        i18n("Alternate base"), i18n("No role"), i18n("Tooltip background"), i18n("Tooltip text"), i18n("Placeholder text")
    ].map((t, i) => ({ value: i, text: t }))
    function tagged(o, who) { return Object.assign({}, o, { title: o.title + " · " + who }); }
    function percent(v) { return Math.round(v / 255 * 100) + " %"; }
    // the colour of an outline or shadow of the active or other windows:
    // from the colour scheme or an own colour (two keys, one is on),
    // with the opacity; for outlines a gradient to a second colour
    function colourOptions(prefix, colourKey, gradient, hideWhen, alphaDef, paletteDef) {
        const usePalette = prefix + "UsePalette";
        const h = Object.assign({}, hideWhen);
        const custom = Object.assign({ [usePalette]: true }, hideWhen);
        const list = [
            { key: usePalette, type: "bool", title: i18n("Colour from the colour scheme"), subtitle: i18n("Instead of an own colour"), def: false,
              hideIf: h, also: v => ({ [prefix + "UseCustom"]: !v }) },
            { key: prefix + "Palette", type: "choice", title: i18n("Colour of the scheme"), choices: paletteRoles, def: paletteDef,
              showIf: { [usePalette]: true }, hideIf: h },
            { key: colourKey, type: "color", title: i18n("Own colour"), def: colourKey.indexOf("Second") >= 0 ? "#ffffff" : "#000000", hideIf: custom },
            { key: prefix + "Alpha", type: "int", title: i18n("Opacity"), from: 0, to: 255, def: alphaDef, slider: true, display: percent, hideIf: h }
        ];
        if (gradient) {
            const g = gradient;
            list.push({ key: g + "IsGradient", type: "bool", title: i18n("Gradient to a second colour"), subtitle: i18n("Only with an own colour"), def: false, hideIf: custom });
            list.push({ key: g + "Color2", type: "color", title: i18n("Second colour"), def: colourKey.indexOf("Second") >= 0 ? "#ffffff" : "#000000",
                        showIf: { [g + "IsGradient"]: true }, hideIf: custom });
            list.push({ key: g + "GradientAngle", type: "int", title: i18n("Angle of the gradient"), from: 0, to: 360, step: 5, def: 45, suffix: "°", slider: true,
                        showIf: { [g + "IsGradient"]: true }, hideIf: custom });
        }
        return list;
    }
    // one of the three outlines: thickness (0 = none) and colour, for the
    // active and the other windows
    function outline(section, subtitle, name, def) {
        const active = name + "Thickness", inactive = "Inactive" + name + "Thickness";
        return [{ section: section }]
            .concat([{ key: active, type: "real", title: i18n("Thickness for the active window"), subtitle: subtitle, from: 0, to: 20, step: 0.25, def: def, suffix: " px", slider: true }])
            .concat(colourOptions("Active" + name, name + "Color", name, { [active]: 0 }, name === "SecondOutline" ? 85 : 255, 12).map(o => tagged(o, i18n("active window"))))
            .concat([{ key: inactive, type: "real", title: i18n("Thickness for other windows"), from: 0, to: 20, step: 0.25, def: def, suffix: " px", slider: true }])
            .concat(colourOptions("Inactive" + name, "Inactive" + name + "Color", "Inactive" + name, { [inactive]: 0 }, name === "SecondOutline" ? 85 : 255, 12).map(o => tagged(o, i18n("other windows"))));
    }
    // the windows that are open now, as the effect tells them
    function openWindows() {
        const text = Sys.call("session", "org.kde.KWin", "/ShapeCornersEffect", "org.kde.ShapeCorners", "get_window_titles");
        try {
            return JSON.parse(String(text || "[]")).map(w => ({ cls: String(w["class"] || "").split(" ").pop(), caption: String(w.caption || "") }))
                .filter(w => w.cls !== "");
        } catch (e) { return []; }
    }
    function roundCorners() {
        const native = { "UseNativeDecorationShadows": true };
        return [
            { section: i18n("Corners") },
            { key: "Size", type: "int", title: i18n("Radius of the active window"), from: 0, to: 50, def: 20, suffix: " px", slider: true },
            { key: "InactiveCornerRadius", type: "int", title: i18n("Radius of other windows"), from: 0, to: 50, def: 20, suffix: " px", slider: true },
            { key: "UseSquircleShape", type: "bool", title: i18n("Smooth corner shape"), subtitle: i18n("A squircle instead of a quarter circle"), def: true },
            { key: "Squircleness", type: "real", title: i18n("Smoothness"), from: 0, to: 1, step: 0.05, def: 0.55, slider: true, showIf: { "UseSquircleShape": true } },
            { key: "DisableRoundTile", type: "bool", title: i18n("Square corners for tiled windows"), def: true },
            { key: "DisableRoundMaximize", type: "bool", title: i18n("Square corners for maximised windows"), def: true },
            { key: "DisableRoundFullScreen", type: "bool", title: i18n("Square corners for full screen windows"), def: true },
            { key: "AnimationDuration", type: "int", title: i18n("Duration of the change when a window gets active"), subtitle: i18n("0 switches the animation off"),
              from: 0, to: 2000, step: 50, def: 250, suffix: " ms", slider: true },
            { key: "MarkWindowsTranslucent", type: "bool", title: i18n("Mark rounded windows as translucent"), subtitle: i18n("Off uses less graphics power"), def: true }
        ].concat(outline(i18n("Outline"), i18n("0 means no outline"), "Outline", 1))
         .concat(outline(i18n("Second outline"), i18n("A line inside the first one; 0 means none"), "SecondOutline", 1))
         .concat(outline(i18n("Outer outline"), i18n("A line around the outside of the window; 0 means none"), "OuterOutline", 0))
         .concat([
            { section: i18n("Outlines on special windows") },
            { key: "DisableOutlineTile", type: "bool", title: i18n("No outline for tiled windows"), def: true },
            { key: "DisableOutlineMaximize", type: "bool", title: i18n("No outline for maximised windows"), def: true },
            { key: "DisableOutlineFullScreen", type: "bool", title: i18n("No outline for full screen windows"), def: true },
            { section: i18n("Shadow") },
            { key: "UseNativeDecorationShadows", type: "bool", title: i18n("Use the shadow of the window frame"), subtitle: i18n("Off: an own shadow, set below"), def: true },
            { key: "ShadowSize", type: "int", title: i18n("Shadow of the active window"), subtitle: i18n("Limited by the space the window frame leaves"), from: 0, to: 100, def: 60, suffix: " px", slider: true, hideIf: native },
            { key: "InactiveShadowSize", type: "int", title: i18n("Shadow of other windows"), from: 0, to: 100, def: 40, suffix: " px", slider: true, hideIf: native }
         ])
         .concat(colourOptions("ActiveShadow", "ShadowColor", "", native, 128, 11).map(o => tagged(o, i18n("active window"))))
         .concat(colourOptions("InactiveShadow", "InactiveShadowColor", "", native, 64, 11).map(o => tagged(o, i18n("other windows"))))
         .concat([
            { section: i18n("Which windows") },
            { key: "IncludeNormalWindows", type: "bool", title: i18n("Round all normal windows"), def: true },
            { key: "IncludeDialogs", type: "bool", title: i18n("Round all dialogs"), def: true },
            { key: "Inclusions", type: "list", title: i18n("Always round these windows"), subtitle: i18n("Part of the window class or title"), windows: openWindows },
            { key: "Exclusions", type: "list", title: i18n("Never round these windows"), subtitle: i18n("Part of the window class or title"), windows: openWindows }
         ]);
    }

    function schema(id) {
        switch (id) {
        case "blur": return { options: [
            { key: "BlurStrength", type: "int", title: i18n("Blur strength"), from: 1, to: 15, def: 15, fromText: i18n("Light"), toText: i18n("Strong"), slider: true },
            { key: "NoiseStrength", type: "int", title: i18n("Noise"), subtitle: i18n("A fine grain against colour bands"), from: 0, to: 14, def: 5, fromText: i18n("Light"), toText: i18n("Strong"), slider: true },
            { key: "Saturation", type: "int", title: i18n("Colour saturation"), subtitle: i18n("How strong the colours behind are"), from: 100, to: 500, step: 25, def: 150, fromText: i18n("Normal"), toText: i18n("Strong"), slider: true }
        ]};
        case "diminactive": return { options: [
            { key: "Strength", type: "int", title: i18n("Strength"), from: 10, to: 90, def: 25, suffix: " %" },
            { key: "DimPanels", type: "bool", title: i18n("Dim panels"), def: false },
            { key: "DimDesktop", type: "bool", title: i18n("Dim the desktop"), def: false },
            { key: "DimKeepAbove", type: "bool", title: i18n("Dim windows kept above others"), def: false },
            { key: "DimByGroup", type: "bool", title: i18n("Keep windows of the same app bright"), subtitle: i18n("By window group"), def: true },
            { key: "DimFullScreen", type: "bool", title: i18n("Dim full screen windows"), def: true }
        ]};
        case "glide": return { options: [
            { key: "Duration", type: "int", title: i18n("Duration"), subtitle: i18n("0 uses the global animation speed"), from: 0, to: 9999, step: 10, def: 0, suffix: " ms" },
            { key: "InRotationEdge", type: "choice", title: i18n("Opening: edge it turns around"), choices: edges, def: 0 },
            { key: "InRotationAngle", type: "int", title: i18n("Opening: angle"), from: -360, to: 360, def: 3, suffix: " °" },
            { key: "InDistance", type: "int", title: i18n("Opening: distance"), from: -5000, to: 5000, def: 30, suffix: " px" },
            { key: "OutRotationEdge", type: "choice", title: i18n("Closing: edge it turns around"), choices: edges, def: 2 },
            { key: "OutRotationAngle", type: "int", title: i18n("Closing: angle"), from: -360, to: 360, def: 3, suffix: " °" },
            { key: "OutDistance", type: "int", title: i18n("Closing: distance"), from: -5000, to: 5000, def: 30, suffix: " px" }
        ]};
        case "hidecursor": return { options: [
            { key: "HideOnTyping", type: "bool", title: i18n("Hide the pointer while typing"), def: true },
            { key: "InactivityDuration", type: "choice", title: i18n("Hide the pointer when it is not moved"), def: 0, choices: [
                { value: 0, text: i18n("Never") },
                { value: 1, text: i18np("After %1 second", "After %1 seconds", 1) },
                { value: 5, text: i18np("After %1 second", "After %1 seconds", 5) },
                { value: 10, text: i18np("After %1 second", "After %1 seconds", 10) },
                { value: 15, text: i18np("After %1 second", "After %1 seconds", 15) },
                { value: 30, text: i18np("After %1 second", "After %1 seconds", 30) },
                { value: 60, text: i18np("After %1 second", "After %1 seconds", 60) }
            ]}
        ]};
        case "magiclamp": return { options: [
            { key: "AnimationDuration", type: "int", title: i18n("Duration"), subtitle: i18n("0 uses the global animation speed"), from: 0, to: 5000, step: 10, def: 0, suffix: " ms" }
        ]};
        case "mouseclick": return { options: [
            { key: "Color1", type: "color", title: i18n("Colour for the left button"), def: "#ff0000" },
            { key: "Color2", type: "color", title: i18n("Colour for the middle button"), def: "#00ff00" },
            { key: "Color3", type: "color", title: i18n("Colour for the right button"), def: "#0000ff" },
            { key: "LineWidth", type: "real", title: i18n("Line width"), from: 0.5, to: 20, step: 0.5, def: 1, suffix: " px" },
            { key: "RingLife", type: "int", title: i18n("How long a ring stays"), from: 50, to: 5000, step: 50, def: 300, suffix: " ms" },
            { key: "RingSize", type: "int", title: i18n("Ring radius"), from: 1, to: 1000, def: 20, suffix: " px" },
            { key: "RingCount", type: "int", title: i18n("Number of rings"), from: 1, to: 99, def: 2 },
            { key: "ShowText", type: "bool", title: i18n("Show the name of the button"), def: true },
            { key: "Font", type: "font", title: i18n("Font of the button name"), def: "Sans Serif,9,-1,5,400,0,0,0,0,0,0,0,0,0,0,1", showIf: { "ShowText": true } }
        ], links: [shortcutsLink] };
        case "mousemark": return { options: [
            { key: "Color", type: "color", title: i18n("Colour"), def: "#ff0000" },
            { key: "LineWidth", type: "int", title: i18n("Line width"), from: 1, to: 10, def: 3, suffix: " px" },
            { section: i18n("Draw freely while holding") }
        ].concat(modifiers("Freedraw", [false, false, true, true]))
         .concat([{ section: i18n("Draw arrows while holding") }])
         .concat(modifiers("Arrowdraw", [false, true, true, true])), links: [shortcutsLink] };
        case "overview": return { options: [
            { key: "IgnoreMinimized", type: "bool", title: i18n("Leave out minimised windows"), def: false },
            { key: "OrganizedGrid", type: "bool", title: i18n("Arrange the windows in a grid"), subtitle: i18n("In the grid view"), def: true },
            { key: "FilterWindows", type: "bool", title: i18n("Searching filters the windows"), subtitle: i18n("Search results include the matching windows"), def: true }
        ], links: [shortcutsLink, edgesLink] };
        case "slide": return { options: [
            { key: "HorizontalGap", type: "int", title: i18n("Gap between desktops side by side"), from: 0, to: 1000, def: 45, suffix: " px" },
            { key: "VerticalGap", type: "int", title: i18n("Gap between desktops above each other"), from: 0, to: 1000, def: 20, suffix: " px" },
            { key: "SlideBackground", type: "bool", title: i18n("Slide the desktop background too"), def: true }
        ]};
        case "thumbnailaside": return { options: [
            { key: "MaxWidth", type: "int", title: i18n("Largest width"), from: 0, to: 9999, def: 200, suffix: " px" },
            { key: "Spacing", type: "int", title: i18n("Spacing"), from: 0, to: 30, def: 10, suffix: " px" },
            { key: "Opacity", type: "int", title: i18n("Opacity"), from: 0, to: 100, def: 50, suffix: " %" }
        ], links: [shortcutsLink] };
        case "trackmouse": return { options: [
            { section: i18n("Show it while holding") }
        ].concat(modifiers("", [false, true, false, true])), links: [shortcutsLink] };
        case "windowview": return { options: [
            { key: "IgnoreMinimized", type: "bool", title: i18n("Leave out minimised windows"), def: false }
        ], links: [shortcutsLink, edgesLink] };
        case "wobblywindows": return { options: [
            { key: "WobblynessLevel", type: "int", title: i18n("Wobbliness"), from: 0, to: 4, def: 0, fromText: i18n("Less"), toText: i18n("More"), slider: true,
              hideIf: { "AdvancedMode": true },
              also: v => ({ "Stiffness": wobbly[v][0], "Drag": wobbly[v][1], "MoveFactor": wobbly[v][2] }) },
            { key: "AdvancedMode", type: "bool", title: i18n("Set the details yourself"), def: false },
            { key: "Stiffness", type: "int", title: i18n("Stiffness"), from: 1, to: 50, def: 15, slider: true, showIf: { "AdvancedMode": true } },
            { key: "Drag", type: "int", title: i18n("Drag"), from: 50, to: 100, def: 80, slider: true, showIf: { "AdvancedMode": true } },
            { key: "MoveFactor", type: "int", title: i18n("Move factor"), from: 1, to: 25, def: 10, slider: true, showIf: { "AdvancedMode": true } },
            { key: "MoveWobble", type: "bool", title: i18n("Wobble when moving"), def: true },
            { key: "ResizeWobble", type: "bool", title: i18n("Wobble when resizing"), def: true }
        ]};
        case "cube": return { options: [
            { key: "CubeFaceDisplacement", type: "int", title: i18n("Distance between the faces"), from: 0, to: 300, def: 100, fromText: i18n("Less"), toText: i18n("More"), slider: true },
            { key: "DistanceFactor", type: "real", title: i18n("Distance to the cube"), from: 1, to: 3, step: 0.05, def: 1.75, fromText: i18n("Closer"), toText: i18n("Farther"), slider: true },
            { key: "MouseInvertedX", type: "bool", title: i18n("Invert the mouse left and right"), def: false },
            { key: "MouseInvertedY", type: "bool", title: i18n("Invert the mouse up and down"), def: false },
            { key: "Background", type: "choice", title: i18n("Background"), def: "Color", choices: [
                { value: "Color", text: i18n("Colour") }, { value: "SkyBox", text: i18n("Picture") }
            ]},
            { key: "BackgroundColor", type: "color", title: i18n("Background colour"), def: "#212427", showIf: { "Background": "Color" } },
            { key: "SkyBox", type: "file", title: i18n("Background picture"), def: "", showIf: { "Background": "SkyBox" } }
        ], links: [shortcutsLink, edgesLink] };
        case "scale": return { options: [
            { key: "Duration", type: "int", title: i18n("Duration"), subtitle: i18n("0 uses the global animation speed"), from: 0, to: 9999, step: 5, def: 0, suffix: " ms" },
            { key: "InScale", type: "real", title: i18n("Size when opening starts"), from: 0, to: 2, step: 0.05, def: 0.8, slider: true },
            { key: "OutScale", type: "real", title: i18n("Size when closing ends"), from: 0, to: 2, step: 0.05, def: 0.8, slider: true }
        ]};
        case "fadedesktop": return { options: [
            { key: "AnimationDuration", type: "int", title: i18n("Duration"), from: 0, to: 999, step: 10, def: 250, suffix: " ms" }
        ]};
        case "login": return { options: [
            { key: "FadeToBlack", type: "bool", title: i18n("Fade to black"), subtitle: i18n("Only for start screens that fill the screen"), def: false }
        ]};
        case "translucency": return { options: [
            { section: i18n("Opacity (100 % is solid)") },
            { key: "MoveResize", type: "int", title: i18n("Windows while moving"), from: 10, to: 100, def: 80, suffix: " %", slider: true },
            { key: "Dialogs", type: "int", title: i18n("Dialogs"), from: 10, to: 100, def: 100, suffix: " %", slider: true },
            { key: "Inactive", type: "int", title: i18n("Inactive windows"), from: 10, to: 100, def: 100, suffix: " %", slider: true },
            { key: "ComboboxPopups", type: "int", title: i18n("Lists of drop-down boxes"), from: 10, to: 100, def: 100, suffix: " %", slider: true },
            { key: "IndividualMenuConfig", type: "bool", title: i18n("Set menus one by one"), def: false },
            { key: "Menus", type: "int", title: i18n("Menus"), from: 10, to: 100, def: 100, suffix: " %", slider: true, hideIf: { "IndividualMenuConfig": true } },
            { key: "DropdownMenus", type: "int", title: i18n("Drop-down menus"), from: 10, to: 100, def: 100, suffix: " %", slider: true, showIf: { "IndividualMenuConfig": true } },
            { key: "PopupMenus", type: "int", title: i18n("Context menus"), from: 10, to: 100, def: 100, suffix: " %", slider: true, showIf: { "IndividualMenuConfig": true } },
            { key: "TornOffMenus", type: "int", title: i18n("Torn-off menus"), from: 10, to: 100, def: 100, suffix: " %", slider: true, showIf: { "IndividualMenuConfig": true } },
            { key: "ExcludeFullScreen", type: "bool", title: i18n("Keep full screen windows solid"), def: false }
        ]};
        // "Rounded corners" (KDE-Rounded-Corners), a third-party effect:
        // every key of its options.kcfg (version 0.11)
        case "kwin4_effect_shapecorners": return { group: "Round-Corners", options: roundCorners() };
        }
        return null;
    }
}
