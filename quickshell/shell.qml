//@ pragma UseQApplication
import QtQuick
import Quickshell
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
        id: themeInit
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-theme 2>/dev/null || echo everforest"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = text.trim();
                if (Theme.palettes[t]) {
                    Theme.currentTheme = t;
                    var pal = Theme.palettes[t];
                    var isW7 = (t === "win7");
                    var hlCmd = isW7
                        ? "hl.config({ general = { border_size = 2, col = { active_border = 'rgb(" + pal.hyprActive + ")', inactive_border = 'rgb(" + pal.hyprInactive + ")' } }, decoration = { rounding = 0, active_opacity = 0.86, inactive_opacity = 0.78, blur = { enabled = true, size = 12, passes = 4, vibrancy = 0.25 } } })"
                        : "hl.config({ general = { border_size = 3, col = { active_border = 'rgb(" + (function(a,b){var o="";for(var i=0;i<6;i+=2){var v=Math.round(parseInt(a.slice(i,i+2),16)*0.45+parseInt(b.slice(i,i+2),16)*0.55);o+=("0"+v.toString(16)).slice(-2)}return o})(pal.hyprActive,pal.hyprInactive) + ")', inactive_border = 'rgb(" + pal.hyprInactive + ")' } }, decoration = { rounding = 18, active_opacity = 1.0, inactive_opacity = 1.0, blur = { enabled = true, size = 10, passes = 4, ignore_opacity = true, new_optimizations = true, xray = false, contrast = 1.05, brightness = 0.85, noise = 0.02 } } })";
                    Quickshell.execDetached(["hyprctl", "eval", hlCmd]);
        Quickshell.execDetached(["sh", "-c", "printf '%s\n' \"$1\" > ~/.config/hypr/theme_override.lua", "_", hlCmd]);
                    Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/scripts/set_gtk_theme.sh", pal.gtkTheme]);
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
    LayoutOsd          { id: layoutOsd }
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
        target: "launcher"
        function toggle(): void {
            var next = !launcherDock.open;
            root.closeAll();
            launcherDock.open = next;
        }
    }
}
