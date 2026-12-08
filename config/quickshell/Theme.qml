pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    property bool showFrame: true
    property string primaryMonitor: ""
    function primaryScreen() {
        var sc = Quickshell.screens;
        if (!sc || sc.length === 0) return null;
        for (var i = 0; i < sc.length; i++) if (sc[i].name === primaryMonitor) return sc[i];
        return sc[0];
    }
    property string panelStyle: "frame" // "frame" | "panel" | "bubbles"
    property bool dockPinned: false
    property bool showStats: true
    property bool showWindowPreview: true
    property bool isScrolling: false
    property bool launcherOpen: false
    property bool dockAutoShow: true
    property bool maxMode: false
    property var maxWorkspaces: ({})
    property int activeWorkspaceId: 1
    property string currentTheme: "everforest"
    readonly property bool isWin7: false

    function r(val) { return isWin7 ? 0 : val; }

    readonly property var palettes: ({
        "everforest": {
            folder: "Everforest",
            bgFrame: "#232a2e", bgSurface: "#2d353b", bgPill: "#323c41", bgPillHover: "#3d484d", bgElevated: "#384348",
            fg: "#d3c6aa", fgMuted: "#859289", fgDim: "#56635f",
            accent: "#a7c080", accentWarm: "#dbbc7f", accentOn: "#232a2e", borderSubtle: "#475258", danger: "#e67e80",
            hyprActive: "a7c080", hyprInactive: "475258", gtkTheme: "Everforest-BL-MB-Dark-Soft"
        },
        "catppuccin-macchiato": {
            folder: "Catppuccin Macchiato",
            bgFrame: "#181926", bgSurface: "#24273a", bgPill: "#363a4f", bgPillHover: "#494d64", bgElevated: "#3e4259",
            fg: "#cad3f5", fgMuted: "#a5adcb", fgDim: "#6e738d",
            accent: "#c6a0f6", accentWarm: "#8aadf4", accentOn: "#181926", borderSubtle: "#494d64", danger: "#ed8796",
            hyprActive: "c6a0f6", hyprInactive: "494d64", gtkTheme: "Catppuccin-BL-MB-Dark-Macchiato"
        },
        "graphite": {
            folder: "Graphite",
            bgFrame: "#181818", bgSurface: "#222222", bgPill: "#2e2e2e", bgPillHover: "#3a3a3a", bgElevated: "#333333",
            fg: "#e4e4e4", fgMuted: "#9a9a9a", fgDim: "#666666",
            accent: "#d4d4d4", accentWarm: "#b4b4b4", accentOn: "#181818", borderSubtle: "#3e3e3e", danger: "#e06c75",
            hyprActive: "d4d4d4", hyprInactive: "3e3e3e", gtkTheme: "Graphite-Dark"
        },
        "adaptive": {
            folder: "Adaptive",
            bgFrame: "#1f1b1b", bgSurface: "#292424", bgPill: "#332d2d", bgPillHover: "#423a3a", bgElevated: "#3b3333",
            fg: "#e6dada", fgMuted: "#9e9494", fgDim: "#706969",
            accent: "#d18888", accentWarm: "#dbc68f", accentOn: "#141618", borderSubtle: "#524949", danger: "#e67e80",
            hyprActive: "d18888", hyprInactive: "524949", gtkTheme: "Graphite-Dark"
        }
    })

    property var adaptivePalette: ({
        folder: "Adaptive",
        bgFrame: "#1f1b1b", bgSurface: "#292424", bgPill: "#332d2d", bgPillHover: "#423a3a", bgElevated: "#3b3333",
        fg: "#e6dada", fgMuted: "#9e9494", fgDim: "#706969",
        accent: "#d18888", accentWarm: "#dbc68f", accentOn: "#141618", borderSubtle: "#524949", danger: "#e67e80",
        hyprActive: "d18888", hyprInactive: "524949", gtkTheme: "Graphite-Dark"
    })

    function applyHyprGaps(pal) {
        if (!pal) return;
        var a = pal.hyprActive || "a7c080";
        var b = pal.hyprInactive || "475258";
        var mix = "";
        for (var i = 0; i < 6; i += 2) {
            var v = Math.round(parseInt(a.slice(i, i + 2), 16) * 0.45 + parseInt(b.slice(i, i + 2), 16) * 0.55);
            mix += ("0" + v.toString(16)).slice(-2);
        }
        var gIn = maxMode ? 0 : 4, gOut = maxMode ? 0 : 5, bSz = maxMode ? 0 : 3, rnd = maxMode ? 0 : 18;
        var hlCmd = "hl.config({ general = { gaps_in = " + gIn + ", gaps_out = " + gOut + ", border_size = " + bSz + ", col = { active_border = 'rgb(" + mix + ")', inactive_border = 'rgb(" + b + ")' } }, decoration = { rounding = " + rnd + ", active_opacity = 1.0, inactive_opacity = 1.0, blur = { enabled = true, size = 10, passes = 4, ignore_opacity = true, new_optimizations = true, xray = false, contrast = 1.05, brightness = 0.85, noise = 0.02 } } })";
        Quickshell.execDetached(["hyprctl", "eval", hlCmd]);
    }

    function setWorkspace(wsId) {
        if (!wsId || wsId === activeWorkspaceId) return;
        activeWorkspaceId = wsId;
        var want = !!maxWorkspaces[String(wsId)];
        if (maxMode !== want) {
            maxMode = want;
            applyHyprGaps(p);
        }
    }

    function applyHypr(pal) {
        if (!pal) return;
        var a = pal.hyprActive || "a7c080";
        var b = pal.hyprInactive || "475258";
        var mix = "";
        for (var i = 0; i < 6; i += 2) {
            var v = Math.round(parseInt(a.slice(i, i + 2), 16) * 0.45 + parseInt(b.slice(i, i + 2), 16) * 0.55);
            mix += ("0" + v.toString(16)).slice(-2);
        }
        var gIn = maxMode ? 0 : 4;
        var gOut = maxMode ? 0 : 5;
        var bSz = maxMode ? 0 : 3;
        var rnd = maxMode ? 0 : 18;
        var hlCmd = "hl.config({ general = { gaps_in = " + gIn + ", gaps_out = " + gOut + ", border_size = " + bSz + ", col = { active_border = 'rgb(" + mix + ")', inactive_border = 'rgb(" + b + ")' } }, decoration = { rounding = " + rnd + ", active_opacity = 1.0, inactive_opacity = 1.0, blur = { enabled = true, size = 10, passes = 4, ignore_opacity = true, new_optimizations = true, xray = false, contrast = 1.05, brightness = 0.85, noise = 0.02 } } })";
        Quickshell.execDetached(["hyprctl", "eval", hlCmd]);
        if (!maxMode) Quickshell.execDetached(["sh", "-c", "printf '%s\n' \"$1\" > ~/.config/hypr/theme_override.lua", "_", hlCmd]);
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/scripts/set_gtk_theme.sh", pal.gtkTheme || "Graphite-Dark"]);
        var bg = String(pal.bgFrame || "#232a2e").replace("#", "");
        if (bg.length >= 6) {
            if (bg.length === 8) bg = bg.slice(2);
            var zr = parseInt(bg.slice(0, 2), 16);
            var zg = parseInt(bg.slice(2, 4), 16);
            var zb = parseInt(bg.slice(4, 6), 16);
            var zRgba = "rgba(" + zr + ", " + zg + ", " + zb + ", 0.36)";
            var zCss = "/* zen-tint-glass */\n:root {\n    --zen-main-browser-background: transparent !important;\n    --zen-themed-toolbar-bg-transparent: " + zRgba + " !important;\n    --zen-border-radius: 15px !important;\n}\n#zen-main-app-wrapper {\n    background-color: " + zRgba + " !important;\n}\n#navigator-toolbox,\n#zen-appcontent-navbar-wrapper,\n#nav-bar,\n#zen-appcontent-wrapper,\n#zen-tabbox-wrapper,\n#tabbrowser-tabbox,\n#tabbrowser-tabpanels,\n.browserSidebarContainer,\n.browserContainer,\n.browserStack {\n    background-color: transparent !important;\n    background-image: none !important;\n    box-shadow: none !important;\n}\n#zen-tabbox-wrapper,\n#tabbrowser-tabbox,\n#tabbrowser-tabpanels,\n.browserSidebarContainer,\n.browserContainer,\n.browserStack,\n.browserStack > browser {\n    border-radius: 15px !important;\n    overflow: hidden !important;\n    outline: none !important;\n}\n";
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"$HOME/.config/zen/yxig28fb.Default (release)/chrome\" && printf '%s' \"$1\" > \"$HOME/.config/zen/yxig28fb.Default (release)/chrome/userChrome.css\"", "_", zCss]);
        }
    }

    signal requestAdaptive(string wallPath)

    function refreshAdaptive(wallPath) {
        requestAdaptive(wallPath || "");
    }

    readonly property var p: currentTheme === "adaptive" ? adaptivePalette : (palettes[currentTheme] || palettes["everforest"])
    readonly property string wallpaperFolder: p.folder

    readonly property color bgFrame:      p.bgFrame
    readonly property color bgSurface:    p.bgSurface
    readonly property color bgPill:       p.bgPill
    readonly property color bgPillHover:  p.bgPillHover
    readonly property color bgElevated:   p.bgElevated

    readonly property color fg:           p.fg
    readonly property color fgMuted:      p.fgMuted
    readonly property color fgDim:        p.fgDim

    readonly property color accent:       p.accent
    readonly property color accentWarm:   p.accentWarm
    readonly property color accentOn:     p.accentOn
    readonly property color borderSubtle: p.borderSubtle
    readonly property color danger:       p.danger

    readonly property string fontFamily:  "Nunito"
    readonly property string monoFont:    "JetBrainsMono Nerd Font"
    readonly property string iconFont:    "JetBrainsMono Nerd Font"

    readonly property int frameThickness: (isWin7 || maxMode) ? 0 : 6
    readonly property int topBarHeight:   38
    readonly property int radiusWindow:   isWin7 ? 0 : 12
    readonly property int radiusCard:     isWin7 ? 0 : 18
    readonly property int radiusPill:     isWin7 ? 0 : 999

    readonly property int animFast:       150
    readonly property int animExpressive: 240
}
