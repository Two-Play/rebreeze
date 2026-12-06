/*
    Readable, translated names for Klassy's options (its kcfg files have
    none): used by LookKcfgOptions in the "All options of Klassy" levels.
    The words follow Klassy's own settings window. Keys ending in
    Active/Inactive get "(active window)"/"(inactive window)".

    LookKcfgOptions { labels: LookKlassyLabels {} }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

QtObject {
    id: root

    readonly property var groups: ({
        "Windeco": i18n("Title bar and buttons"),
        "SystemIconGeneration": i18n("Icons from the icon theme"),
        "ButtonSizing": i18n("Size and spacing of buttons"),
        "ButtonColors": i18n("Colours of buttons"),
        "ButtonBehaviour": i18n("Buttons when hovered and pressed"),
        "TitleBarSpacing": i18n("Spacing of the title bar"),
        "TitleBarOpacity": i18n("Opacity of the title bar"),
        "WindowOutlineStyle": i18n("Outline of windows"),
        "ShadowStyle": i18n("Shadow"),
        "Style": i18n("Application style")
    })

    readonly property var names: ({
        // window decoration
        "ButtonIconStyle": i18n("Button icons"),
        "IconSize": i18n("Icon size"),
        "SystemIconSize": i18n("Icon size of icons from the icon theme"),
        "ForceColorizeSystemIcons": i18n("Colour icons from the icon theme"),
        "BoldButtonIcons": i18n("Bold button icons"),
        "ButtonShape": i18n("Button shape"),
        "MatchTitleBarToApplicationColor": i18n("Title bar in the colour of the app"),
        "DrawBackgroundGradient": i18n("Gradient in the title bar"),
        "DrawTitleBarSeparator": i18n("Line below the title bar"),
        "BoldTitle": i18n("Bold title"),
        "UnderlineTitle": i18n("Underline the title"),
        "WindowCornerRadius": i18n("Window corner radius"),
        "RoundAllCornersWhenNoBorders": i18n("Round all corners when there are no borders"),
        "UseTitleBarColorForAllBorders": i18n("Title bar colour for all borders"),
        "DrawBorderOnMaximizedWindows": i18n("Borders on maximised windows"),
        "ColorizeWindowOutlineWithButton": i18n("Outline in the colour of the hovered button"),
        "AnimationsEnabled": i18n("Animations"),
        "AnimationsSpeedRelativeSystem": i18n("Animation speed (relative to the system)"),
        "KlassyIconThemeInherits": i18n("Klassy icon theme is based on"),
        "KlassyDarkIconThemeInherits": i18n("Klassy Dark icon theme is based on"),
        // button sizing
        "ScaleBackgroundPercent": i18n("Size of button backgrounds (%)"),
        "ButtonSpacingLeft": i18n("Spacing between buttons on the left"),
        "ButtonSpacingRight": i18n("Spacing between buttons on the right"),
        "LockButtonSpacingLeftRight": i18n("Same spacing on both sides"),
        "FullHeightButtonWidthMarginLeft": i18n("Width margins of buttons on the left (full height)"),
        "FullHeightButtonWidthMarginRight": i18n("Width margins of buttons on the right (full height)"),
        "CloseFullHeightButtonWidthMarginRelative": i18n("Width margins of the close button (%)"),
        "LockFullHeightButtonWidthMargins": i18n("Same width margins on both sides"),
        "FullHeightButtonSpacingLeft": i18n("Spacing between buttons on the left (full height)"),
        "FullHeightButtonSpacingRight": i18n("Spacing between buttons on the right (full height)"),
        "LockFullHeightButtonSpacingLeftRight": i18n("Same spacing on both sides (full height)"),
        "ButtonCornerRadius": i18n("Button corner radius"),
        "ButtonCustomCornerRadius": i18n("Own button corner radius"),
        "IntegratedRoundedRectangleBottomPadding": i18n("Space below integrated buttons"),
        "SpacerButtonWidthRelative": i18n("Width of the space button (%)"),
        // button colours
        "LockButtonColorsActiveInactive": i18n("Same button colours for inactive windows"),
        "ButtonColorsInactiveSameHoverPress": i18n("Same hover and press colours as the active window"),
        "ButtonIconColors": i18n("Icon colours"),
        "CloseButtonIconColor": i18n("Colour of the close icon"),
        "OnPoorIconContrast": i18n("When an icon is hard to see"),
        "PoorIconContrastThreshold": i18n("Contrast threshold of icons"),
        "ButtonBackgroundColors": i18n("Background and outline colours"),
        "NegativeCloseBackgroundHoverPress": i18n("Red close button only when hovered or pressed"),
        "UseHoverAccent": i18n("Hover colour from the colour scheme"),
        "AdjustBackgroundColorOnPoorContrast": i18n("Adjust the background when it is hard to see"),
        "PoorBackgroundContrastThreshold": i18n("Contrast threshold of backgrounds"),
        "ButtonIconOpacity": i18n("Icon opacity (%)"),
        "ButtonBackgroundOpacity": i18n("Background opacity (%)"),
        "ButtonOverrideColorsLockStates": i18n("Linked states of own button colours"),
        // button behaviour
        "ShowIconOnPress": i18n("Icon when pressed"),
        "ShowBackgroundOnPress": i18n("Background when pressed"),
        "ShowOutlineOnPress": i18n("Outline when pressed"),
        "ShowIconOnHover": i18n("Icon when hovered"),
        "ShowBackgroundOnHover": i18n("Background when hovered"),
        "ShowOutlineOnHover": i18n("Outline when hovered"),
        "ShowIconNormally": i18n("Icon normally"),
        "ShowBackgroundNormally": i18n("Background normally"),
        "ShowOutlineNormally": i18n("Outline normally"),
        "VaryColorIcon": i18n("Vary the icon colour"),
        "VaryColorBackground": i18n("Vary the background colour"),
        "VaryColorOutline": i18n("Vary the outline colour"),
        "ButtonStateChecked": i18n("Look of switched-on buttons"),
        "ShowCloseIconOnPress": i18n("Close button: icon when pressed"),
        "ShowCloseBackgroundOnPress": i18n("Close button: background when pressed"),
        "ShowCloseOutlineOnPress": i18n("Close button: outline when pressed"),
        "ShowCloseIconOnHover": i18n("Close button: icon when hovered"),
        "ShowCloseBackgroundOnHover": i18n("Close button: background when hovered"),
        "ShowCloseOutlineOnHover": i18n("Close button: outline when hovered"),
        "ShowCloseIconNormally": i18n("Close button: icon normally"),
        "ShowCloseBackgroundNormally": i18n("Close button: background normally"),
        "ShowCloseOutlineNormally": i18n("Close button: outline normally"),
        "VaryColorCloseIcon": i18n("Close button: vary the icon colour"),
        "VaryColorCloseBackground": i18n("Close button: vary the background colour"),
        "VaryColorCloseOutline": i18n("Close button: vary the outline colour"),
        "LockCloseButtonBehaviour": i18n("Close button behaves like the others"),
        "LockButtonBehaviourActiveInactive": i18n("Same behaviour for inactive windows"),
        "UnisonHovering": i18n("Hover all buttons together"),
        // title bar spacing
        "TitleBarTopMargin": i18n("Top margin of the title bar"),
        "TitleBarBottomMargin": i18n("Bottom margin of the title bar"),
        "LockTitleBarTopBottomMargins": i18n("Same top and bottom margins"),
        "TitleBarLeftMargin": i18n("Left margin of the title bar"),
        "TitleBarRightMargin": i18n("Right margin of the title bar"),
        "LockTitleBarLeftRightMargins": i18n("Same left and right margins"),
        "TitleAlignment": i18n("Title position"),
        "TitleSidePadding": i18n("Space beside the title"),
        "PercentMaximizedTopBottomMargins": i18n("Top and bottom margins of maximised windows (%)"),
        // title bar opacity
        "TitleBarOpacity": i18n("Title bar opacity (%)"),
        "OpaqueMaximizedTitleBars": i18n("Opaque title bars on maximised windows"),
        "BlurTransparentTitleBars": i18n("Blur behind see-through title bars"),
        "ApplyOpacityToHeader": i18n("Opacity for the whole header (needs the Klassy app style)"),
        "OverrideTitleBarOpacity": i18n("Own title bar opacity instead of the colour scheme's"),
        // window outline
        "WindowOutlineThickness": i18n("Outline thickness"),
        "WindowOutlineStyle": i18n("Outline style"),
        "LockWindowOutlineStyleActiveInactive": i18n("Same outline style for inactive windows"),
        "WindowOutlineCustomColor": i18n("Own outline colour"),
        "LockWindowOutlineCustomColorActiveInactive": i18n("Same own outline colour for inactive windows"),
        "WindowOutlineShadowColorOpacity": i18n("Opacity of the shadow-coloured outline (%)"),
        "WindowOutlineContrastFromColorScheme": i18n("Contrast from the colour scheme"),
        "WindowOutlineContrastOpacity": i18n("Opacity of the contrast outline (%)"),
        "WindowOutlineAccentColorOpacity": i18n("Opacity of the accent outline (%)"),
        "WindowOutlineAccentWithContrastOpacity": i18n("Opacity of the accent and contrast outline (%)"),
        "WindowOutlineCustomColorOpacity": i18n("Opacity of the own-colour outline (%)"),
        "WindowOutlineCustomWithContrastOpacity": i18n("Opacity of the own colour and contrast outline (%)"),
        // shadow
        "ShadowStrength": i18n("Shadow strength"),
        "ShadowSize": i18n("Shadow size"),
        "ShadowColor": i18n("Shadow colour"),
        // application style
        "FrameCornerRadius": i18n("Corner radius of frames"),
        "FrameCustomCornerRadius": i18n("Own corner radius of frames"),
        "AnimationSteps": i18n("Animation steps"),
        "AnimationsDuration": i18n("Animation duration (ms)"),
        "StackedWidgetTransitionsEnabled": i18n("Fade between pages"),
        "ProgressBarAnimated": i18n("Animate busy progress bars"),
        "ProgressBarBusyStepDuration": i18n("Step duration of busy progress bars (ms)"),
        "ScrollBarSeparator": i18n("Line beside scroll bars"),
        "ScrollBarTopBottomMargins": i18n("Margins at the ends of scroll bars"),
        "ScrollBarAddLineButtons": i18n("Arrows at the bottom of scroll bars"),
        "ScrollBarSubLineButtons": i18n("Arrows at the top of scroll bars"),
        "ScrollBarTopOneButtonSpacing": i18n("Spacing of one arrow at the top"),
        "ScrollBarBottomOneButtonSpacing": i18n("Spacing of one arrow at the bottom"),
        "ScrollBarTopTwoButtonSpacing": i18n("Spacing of two arrows at the top"),
        "ScrollBarBottomTwoButtonSpacing": i18n("Spacing of two arrows at the bottom"),
        "ScrollBarAutoHideArrows": i18n("Hide the arrows until hovered"),
        "ScrollBarSliderThicknessMouseOver": i18n("Scroll bar thickness when hovered"),
        "ScrollBarSliderThicknessMouseNotOverPercent": i18n("Scroll bar thickness otherwise (%)"),
        "ScrollBarSliderPadding": i18n("Space around the scroll bar handle"),
        "ScrollBarMinSliderHeight": i18n("Smallest length of the scroll bar handle"),
        "MnemonicsMode": i18n("Underlined letters for the keyboard"),
        "ToolBarDrawItemSeparator": i18n("Lines between toolbar items"),
        "ViewDrawFocusIndicator": i18n("Focus frame in lists"),
        "SliderDrawTickMarks": i18n("Tick marks on sliders"),
        "ViewDrawTreeBranchLines": i18n("Lines in tree views"),
        "ViewInvertSortIndicator": i18n("Sort arrow points the other way"),
        "TabBarDrawCenteredTabs": i18n("Centre the tabs"),
        "ButtonGradient": i18n("Gradient on buttons"),
        "DockWidgetDrawFrame": i18n("Frames around docked panels"),
        "SidePanelDrawFrame": i18n("Frames around side panels"),
        "MenuItemDrawStrongFocus": i18n("Strong highlight of menu entries"),
        "WindowDragMode": i18n("Move windows by dragging"),
        "WindowDragWhiteList": i18n("Apps that may always be dragged"),
        "WindowDragBlackList": i18n("Apps that may never be dragged"),
        "SplitterProxyEnabled": i18n("Wider grab area for splitters"),
        "SplitterProxyWidth": i18n("Width of the grab area"),
        "WidgetExplorerEnabled": i18n("Widget explorer (for developers)"),
        "DrawWidgetRects": i18n("Draw widget outlines (for developers)"),
        "MenuOpacity": i18n("Menu opacity (%)")
    })

    readonly property var buttons: ({
        "Menu": i18n("Window menu"), "ApplicationMenu": i18n("Application menu"), "OnAllDesktops": i18n("On all desktops"),
        "Minimize": i18n("Minimise"), "Maximize": i18n("Maximise"), "Close": i18n("Close"),
        "ContextHelp": i18n("Context help"), "Shade": i18n("Shade"), "KeepBelow": i18n("Keep below other windows"),
        "KeepAbove": i18n("Keep above other windows"), "ExcludeFromCapture": i18n("Hide from screenshots and screen recordings")
    })

    // names of choices; the same names mean the same in every option
    readonly property var choices: ({
        "StyleSystemIconTheme": i18n("From the icon theme"), "StyleMaterialDynamic": i18n("Material (moving minimise)"),
        "StyleMaterialCentered": i18n("Material (centred minimise)"), "StyleMaterial": i18n("Material"),
        "StyleOxygen": i18n("Oxygen/Breeze"), "StyleKiteDynamic": i18n("Kite (moving minimise)"), "StyleKite": i18n("Kite"),
        "StyleTraditionalDynamic": i18n("Traditional (moving minimise)"), "StyleTraditional": i18n("Traditional"),
        "StyleMetro": i18n("Metro"), "StyleFluent": i18n("Fluent"), "StyleArk": i18n("Ark"),
        "StyleKisweetDynamic": i18n("Kisweet (moving minimise)"), "StyleKisweet": i18n("Kisweet"),
        "IconTiny": i18n("Tiny"), "IconVerySmall": i18n("Very small"), "IconSmall": i18n("Small"),
        "IconSmallMedium": i18n("Small to medium"), "IconMedium": i18n("Medium"), "IconLargeMedium": i18n("Medium to large"),
        "IconLarge": i18n("Large"), "IconVeryLarge": i18n("Very large"), "IconGiant": i18n("Giant"), "IconHumongous": i18n("Humongous"),
        "BoldIconsBold": i18n("Bold"), "BoldIconsFine": i18n("Fine"), "BoldIconsHiDpiOnly": i18n("Bold on sharp screens only"),
        "BoldIconsActive": i18n("Bold in the active window"), "BoldIconsActiveHiDpi": i18n("Bold in the active window on sharp screens"),
        "ShapeFullHeightRectangle": i18n("Full-height rectangle"), "ShapeFullHeightRoundedRectangle": i18n("Full-height rounded rectangle"),
        "ShapeIntegratedRoundedRectangle": i18n("Integrated rounded rectangle"), "ShapeIntegratedRoundedRectangleGrouped": i18n("Integrated, grouped"),
        "ShapeSmallCircle": i18n("Small circle"), "ShapeSmallSquare": i18n("Small square"), "ShapeSmallRoundedSquare": i18n("Small rounded square"),
        "SameAsWindow": i18n("Like the window"), "Custom": i18n("Own"),
        "TitleBarText": i18n("Title bar text"), "TitleBarTextNegativeClose": i18n("Title bar text, red close"),
        "Accent": i18n("Accent colour"), "AccentNegativeClose": i18n("Accent colour, red close"), "AccentTrafficLights": i18n("Traffic lights"),
        "AsSelected": i18n("As chosen above"), "NegativeWhenHoverPress": i18n("Red when hovered or pressed"),
        "White": i18n("White"), "WhiteWhenHoverPress": i18n("White when hovered or pressed"),
        "Nothing": i18n("Do nothing"), "BlackWhite": i18n("Black or white instead"), "TitleBarBackground": i18n("Title bar background instead"),
        "No": i18n("Unchanged"), "Opaque": i18n("More opaque"), "MostOpaqueHover": i18n("Most opaque when hovered"),
        "Transparent": i18n("More transparent"), "MostTransparentHover": i18n("Most transparent when hovered"),
        "Light": i18n("Lighter"), "LightestHover": i18n("Lightest when hovered"), "Dark": i18n("Darker"), "DarkestHover": i18n("Darkest when hovered"),
        "MoreTitleBar": i18n("More like the title bar"), "MostTitleBarHover": i18n("Most like the title bar when hovered"),
        "LessTitleBar": i18n("Less like the title bar"), "LeastTitleBarHover": i18n("Least like the title bar when hovered"),
        "Hover": i18n("Like hovered"), "Press": i18n("Like pressed"),
        "AlignLeft": i18n("Left"), "AlignCenter": i18n("Centre"), "AlignCenterFullWidth": i18n("Centre of the whole width"), "AlignRight": i18n("Right"),
        "WindowOutlineNone": i18n("None"), "WindowOutlineShadowColor": i18n("Shadow colour"), "WindowOutlineContrast": i18n("Contrast"),
        "WindowOutlineAccentColor": i18n("Accent colour"), "WindowOutlineAccentWithContrast": i18n("Accent colour with contrast"),
        "WindowOutlineCustomColor": i18n("Own colour"), "WindowOutlineCustomWithContrast": i18n("Own colour with contrast"),
        "ShadowNone": i18n("None"), "ShadowSmall": i18n("Small"), "ShadowMedium": i18n("Medium"), "ShadowLarge": i18n("Large"), "ShadowVeryLarge": i18n("Very large"),
        "FCR_DerivedFromWindow": i18n("Like the windows"), "FCR_Custom": i18n("Own"),
        "MN_NEVER": i18n("Never"), "MN_AUTO": i18n("While Alt is held"), "MN_ALWAYS": i18n("Always"),
        "WD_NONE": i18n("Not at all"), "WD_MINIMAL": i18n("Title bar, menu bar and toolbars"), "WD_FULL": i18n("Any empty area")
    })

    function sideOf(key) {
        if (/ActiveInactive$/.test(key)) return { base: key, side: "" };
        const m = key.match(/^(.*?)(Inactive|Active)$/);
        return m ? { base: m[1], side: m[2] } : { base: key, side: "" };
    }
    function withSide(text, side) {
        return side === "Active" ? i18n("%1 (active window)", text) : side === "Inactive" ? i18n("%1 (inactive window)", text) : text;
    }
    // "" when there is no name for the key
    function label(key) {
        const o = key.match(/^ButtonOverrideColors(Active|Inactive)(.+)$/);
        if (o && o[2] !== "LockStates" && buttons[o[2]] !== undefined)
            return withSide(i18n("Own colours of the button “%1”", buttons[o[2]]), o[1]);
        if (names[key] !== undefined) return names[key];
        const s = sideOf(key);
        return names[s.base] !== undefined ? withSide(names[s.base], s.side) : "";
    }
    function choice(key, value) { return choices[value] !== undefined ? choices[value] : ""; }
    function group(name) { return groups[name] !== undefined ? groups[name] : ""; }
}
