import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import ".."

PanelWindow {
    id: mapWin
    screen: Theme.primaryScreen()
    anchors { left: true; bottom: true }
    margins.left: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned && !Theme.maxMode ? Theme.frameThickness : 0) + 10
    margins.bottom: 0
    exclusiveZone: -1
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "qs-minimap"

    readonly property bool shouldShow: Theme.isScrolling && !Theme.maxMode && (Theme.dockPinned || Theme.launcherOpen) && winItems.length > 0
    visible: shouldShow || mapTrans.y < 110

    property var winItems: []
    property int currentWsId: -1
    property real wsOffsetY: 0
    property real wsOpacity: 1
    property real monX: 0
    property real monY: 0
    property real monW: 1920
    property real monH: 1080
    property real minX: 0
    property real maxX: 1920

    readonly property real totalW: Math.max(monW, maxX - minX)
    readonly property real maxMapW: Math.max(180, monW * 0.28)
    readonly property real sc: Math.min(56.0 / Math.max(1, monH), maxMapW / Math.max(1, totalW))
    readonly property real areaW: Math.max(40, totalW * sc)
    readonly property real areaH: Math.max(24, monH * sc)

    implicitWidth: areaW + 26
    implicitHeight: 114

    ParallelAnimation {
        id: wsSlideAnim
        NumberAnimation { target: mapWin; property: "wsOffsetY"; to: 0; duration: 300; easing.type: Easing.OutQuart }
        NumberAnimation { target: mapWin; property: "wsOpacity"; to: 1.0; duration: 240; easing.type: Easing.OutCubic }
    }

    function normAddr(a) { return String(a || "").replace(/^0x/i, "").toLowerCase(); }
    function findToplevel(addr) {
        var target = normAddr(addr);
        var vals = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (var i = 0; i < vals.length; i++) {
            if (normAddr(vals[i].address) === target && vals[i].wayland) return vals[i].wayland;
        }
        return null;
    }
    function iconFor(cls) {
        var low = String(cls || "").toLowerCase();
        var ent = DesktopEntries.byId(cls) || DesktopEntries.byId(low);
        if (ent && ent.icon) return Quickshell.iconPath(ent.icon, "application-x-executable");
        return Quickshell.iconPath(low, "application-x-executable");
    }

    Process {
        id: mapProc
        command: ["python3", "-c", "import json,subprocess,sys; mn=sys.argv[1] if len(sys.argv)>1 else ''; lay=json.loads(subprocess.check_output(['hyprctl','getoption','general:layout','-j'])).get('str','dwindle'); ms=json.loads(subprocess.check_output(['hyprctl','monitors','-j'])); mon=next((m for m in ms if m['name']==mn), next((m for m in ms if m.get('focused')), ms[0])); mid=mon['id']; ws=mon.get('activeWorkspace',{}).get('id',1); cs=[c for c in json.loads(subprocess.check_output(['hyprctl','clients','-j'])) if c.get('monitor')==mid and (c.get('workspace') or {}).get('id')==ws and c.get('mapped',True) and not c.get('hidden',False)]; cs.sort(key=lambda c: c.get('at',[0,0])[0]); print(json.dumps({'scrolling':lay=='scrolling','ws':ws,'mon':mon,'clients':cs}))", Theme.primaryScreen() ? Theme.primaryScreen().name : ""]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text);
                    Theme.isScrolling = !!d.scrolling;
                    var ws = d.ws || 1;
                    var prevWs = mapWin.currentWsId;
                    var wsChanged = (prevWs !== -1 && prevWs !== ws);
                    mapWin.currentWsId = ws;
                    var m = d.mon || {};
                    var msc = m.scale || 1.0;
                    var mx = m.x || 0, my = m.y || 0;
                    var mw = (m.width || 1920) / msc, mh = (m.height || 1080) / msc;
                    var cs = d.clients || [];
                    var mnX = mx, mxX = mx + mw, out = [];
                    for (var i = 0; i < cs.length; i++) {
                        var c = cs[i], at = c.at || [mx, my], sz = c.size || [mw, mh];
                        mnX = Math.min(mnX, at[0]);
                        mxX = Math.max(mxX, at[0] + sz[0]);
                        out.push({ addr: c.address || "", cls: c["class"] || "", x: at[0], y: at[1], w: sz[0], h: sz[1], focused: (c.focusHistoryID === 0) });
                    }
                    mapWin.monX = mx; mapWin.monY = my; mapWin.monW = mw; mapWin.monH = mh;
                    mapWin.minX = mnX; mapWin.maxX = mxX; mapWin.winItems = out;
                    if (wsChanged) {
                        wsSlideAnim.stop();
                        mapWin.wsOffsetY = (ws > prevWs) ? (mapWin.areaH + 12) : -(mapWin.areaH + 12);
                        mapWin.wsOpacity = 0.2;
                        wsSlideAnim.start();
                    }
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: mapProc.running = true
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (!mapProc.running) mapProc.running = true; }
    }
    Timer { id: wheelSyncTimer; interval: 45; repeat: false; onTriggered: if (!mapProc.running) mapProc.running = true }
    Timer { interval: 220; repeat: true; running: Theme.isScrolling && !Theme.maxMode && (Theme.dockPinned || Theme.launcherOpen); onTriggered: if (!mapProc.running) mapProc.running = true }

    Rectangle {
        id: mapCard
        anchors {
            left: parent.left
            bottom: parent.bottom
            bottomMargin: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned && !Theme.maxMode ? Theme.frameThickness : 0) + 8
        }
        width: mapWin.areaW + 22
        height: 82
        radius: Theme.r(22)
        color: Theme.bgSurface
        border.color: Theme.accent
        border.width: 3
        Behavior on width { enabled: mapWin.shouldShow && mapTrans.y < 4; NumberAnimation { duration: 260; easing.type: Easing.OutQuart } }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                var dy = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y;
                if (dy === 0) return;
                var step = dy > 0 ? 320 : -320;
                Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.layout('move " + step + "'))"]);
                wheelSyncTimer.restart();
            }
        }

        transform: Translate {
            id: mapTrans
            y: mapWin.shouldShow ? 0 : 114
            Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }
        }

        Item {
            x: 11
            y: (parent.height - mapWin.areaH) / 2
            width: mapWin.areaW
            height: mapWin.areaH

            Item {
                anchors.fill: parent
                clip: true

                Item {
                    width: parent.width
                    height: parent.height
                y: mapWin.wsOffsetY
                opacity: mapWin.wsOpacity

                    Repeater {
                    model: mapWin.winItems
                    delegate: Rectangle {
                        required property var modelData
                        x: (modelData.x - mapWin.minX) * mapWin.sc
                        y: Math.max(0, (modelData.y - mapWin.monY) * mapWin.sc)
                        width: Math.max(14, modelData.w * mapWin.sc)
                        height: Math.max(12, Math.min(mapWin.areaH, modelData.h * mapWin.sc))
                        radius: Theme.r(6)
                        color: modelData.focused ? Theme.bgElevated : Theme.bgPill
                        border.color: modelData.focused ? Theme.accent : Theme.borderSubtle
                        border.width: modelData.focused ? 1.5 : 1
                        Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutQuart } }
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutQuart } }

                        Rectangle {
                            id: tileMask
                            anchors.fill: parent
                            anchors.margins: modelData.focused ? 1.5 : 1
                            radius: Math.max(0, Theme.r(6) - (modelData.focused ? 1.5 : 1))
                            color: "black"
                            antialiasing: true
                            visible: false
                            layer.enabled: true
                        }

                        Item {
                            anchors.fill: parent
                            anchors.margins: modelData.focused ? 1.5 : 1
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: tileMask
                            }

                            Loader {
                                anchors.fill: parent
                                active: Theme.showWindowPreview && mapWin.shouldShow
                                sourceComponent: ScreencopyView {
                                    captureSource: mapWin.findToplevel(modelData.addr)
                                    live: true
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: Qt.rgba(0, 0, 0, Theme.showWindowPreview ? 0.25 : 0.0)
                            }
                        }

                        Image {
                            anchors.centerIn: parent
                            width: Math.max(14, Math.min(28, Math.min(parent.width, parent.height) * 0.72))
                            height: width
                            source: mapWin.iconFor(modelData.cls)
                            sourceSize: Qt.size(48, 48)
                            asynchronous: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = 'address:" + modelData.addr + "' })"])
                        }
                    }
                }
            }

            }

            Rectangle {
                z: 20
                x: (mapWin.monX - mapWin.minX) * mapWin.sc - 2
                y: -2
                width: mapWin.monW * mapWin.sc + 4
                height: mapWin.areaH + 4
                radius: Theme.r(6) + 2
                color: "transparent"
                border.color: Theme.accentWarm
                border.width: 2
                Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutQuart } }
            }
        }
    }
}
