//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import "./frame"
import "./bar"
import "./popups"
import "./launcher"

ShellRoot {
    id: root

    function closeAll() {
        audioPopup.open = false;
        qsPopup.open = false;
        notifPopup.open = false;
        wallPopup.open = false;
        settingsPopup.open = false;
        launcherDock.open = false;
    }

    Process {
        id: adaptiveProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var obj = JSON.parse(text.trim());
                    if (obj && obj.bgSurface) {
                        Theme.adaptivePalette = obj;
                        if (Theme.currentTheme === "adaptive") Theme.applyHypr(obj);
                    }
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Theme
        function onRequestAdaptive(wallPath) {
            var cmd = [Quickshell.env("HOME") + "/.config/quickshell/scripts/gen_adaptive_theme.py"];
            if (wallPath && wallPath.length > 0) cmd.push(wallPath);
            adaptiveProc.command = cmd;
            adaptiveProc.running = false;
            adaptiveProc.running = true;
        }
    }

    Process {
        id: themeInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-theme 2>/dev/null || echo everforest"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = text.trim();
                if (t === "adaptive") {
                    Theme.currentTheme = "adaptive";
                    Theme.refreshAdaptive("");
                } else if (Theme.palettes[t]) {
                    Theme.currentTheme = t;
                    Theme.applyHypr(Theme.palettes[t]);
                }
            }
        }
    }

    Process {
        id: dockPinnedInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-dock-pinned 2>/dev/null || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                var v = (text.trim() === "1");
                Theme.dockPinned = v;
                qsPopup.dockPinned = v;
            }
        }
    }

    Process {
        id: dockAutoShowInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-dock-autoshow 2>/dev/null || echo 1"]
        stdout: StdioCollector {
            onStreamFinished: Theme.dockAutoShow = (text.trim() !== "0")
        }
    }

    WindowMinimap {}

    Process {
        id: previewInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-window-preview 2>/dev/null || echo 1"]
        stdout: StdioCollector { onStreamFinished: Theme.showWindowPreview = (text.trim() !== "0") }
    }

    Process {
        id: statsInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-show-stats 2>/dev/null || echo 1"]
        stdout: StdioCollector {
            onStreamFinished: Theme.showStats = (text.trim() !== "0")
        }
    }

    Process {
        id: frameModeInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-frame-mode 2>/dev/null || echo 1"]
        stdout: StdioCollector {
            onStreamFinished: {
                var v = text.trim();
                if (v === "0") { Theme.panelStyle = "bubbles"; Theme.showFrame = false; }
                else if (v === "2") { Theme.panelStyle = "panel"; Theme.showFrame = false; }
                else { Theme.panelStyle = "frame"; Theme.showFrame = true; }
            }
        }
    }

    Process {
        id: primaryMonInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-primary-monitor 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var pm = text.trim();
                if (pm) Theme.primaryMonitor = pm;
                else if (Quickshell.screens && Quickshell.screens.length > 0) Theme.primaryMonitor = Quickshell.screens[0].name;
            }
        }
    }

    ScreenFrame {}

    TopBar {
        recording: recManager.recording
        recPaused: recManager.paused
        recElapsed: recManager.elapsedText
        screenSharing: recManager.screenSharing
        onToggleRecPause: recManager.togglePause()
        onStopRecording: recManager.stopRecording()
        onVolumeScrolled: volumeOsd.trigger()
        onToggleLauncher: {
            var next = !launcherDock.open;
            root.closeAll();
            launcherDock.open = next;
        }
        onToggleAudio: {
            var next = !audioPopup.open;
            root.closeAll();
            audioPopup.open = next;
        }
        onToggleQuickSettings: {
            var next = !qsPopup.open;
            root.closeAll();
            qsPopup.open = next;
        }
        onToggleNotifications: {
            var next = !notifPopup.open;
            root.closeAll();
            notifPopup.open = next;
        }
    }

    AudioPopup         { id: audioPopup }
    QuickSettingsPopup {
        id: qsPopup
        onOpenWallpapers: wallPopup.open = true
        onOpenSettings:   settingsPopup.open = true
        onOpenPowerMenu:  powerMenu.open()
        onStartCapture:   recManager.startRecording()
        recording:        recManager.recording
    }
    NotificationsPopup { id: notifPopup }
    WallpaperPopup     { id: wallPopup }
    PowerMenu          { id: powerMenu }
    SettingsPopup      { id: settingsPopup }
    ScreenshotOverlay  { id: shotOverlay }
    RecordingManager   { id: recManager }
    Process {
        id: layoutInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-tiling-layout 2>/dev/null || echo dwindle"]
        stdout: StdioCollector {
            onStreamFinished: root.applyTilingLayout(text.trim() === "scrolling", false)
        }
    }

    function applyTilingLayout(scrolling, showOsd) {
        Theme.isScrolling = scrolling;
        qsPopup.scrollingLayout = scrolling;
        var lay = scrolling ? "scrolling" : "dwindle";
        Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' '" + lay + "' > ~/.local/state/qs-tiling-layout"]);
        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ general = { layout = '" + lay + "' } })"]);
        if (showOsd) tilingOsd.show(scrolling);
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") {
                var lay = Theme.isScrolling ? "scrolling" : "dwindle";
                Quickshell.execDetached(["hyprctl", "eval", "hl.config({ general = { layout = '" + lay + "' } })"]);
            }
        }
    }

    LayoutOsd          { id: layoutOsd }
    TilingOsd          { id: tilingOsd }
    VolumeOsd          { id: volumeOsd }
    LauncherDock       { id: launcherDock; pinned: qsPopup.dockPinned }

    IpcHandler {
        target: "capture"
        function start(): void { root.closeAll(); shotOverlay.start(); }
    }

    IpcHandler {
        target: "osd"
        function volume(): void { volumeOsd.trigger(); }
    }

    IpcHandler {
        target: "dock"
        function togglePin(): void {
            var next = !Theme.dockPinned;
            Theme.dockPinned = next;
            qsPopup.dockPinned = next;
            Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' '" + (next ? "1" : "0") + "' > ~/.local/state/qs-dock-pinned"]);
        }
    }

    IpcHandler {
        target: "layout"
        function toggle(): void {
            root.applyTilingLayout(!qsPopup.scrollingLayout, true);
        }
    }

    IpcHandler {
        target: "maxmode"
        function toggle(): void {
            var ws = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : Theme.activeWorkspaceId;
            Theme.activeWorkspaceId = ws;
            var next = !Theme.maxMode;
            var mw = Object.assign({}, Theme.maxWorkspaces);
            if (next) mw[String(ws)] = true;
            else delete mw[String(ws)];
            Theme.maxWorkspaces = mw;
            Theme.maxMode = next;
            Theme.applyHyprGaps(Theme.p);
            Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.fullscreen({ mode = 'maximized', action = 'toggle' })"]);
        }
    }

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (Hyprland.focusedWorkspace) Theme.setWorkspace(Hyprland.focusedWorkspace.id);
        }
        function onRawEvent(event) {
            if (event.name === "workspacev2" || event.name === "workspace") {
                var wid = parseInt(String(event.data).split(",")[0]);
                if (!isNaN(wid)) Theme.setWorkspace(wid);
            }
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            var next = !launcherDock.open;
            root.closeAll();
            launcherDock.open = next;
        }
    }
}
