import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import Quickshell.Wayland
import Quickshell.Io
import ".."

PanelWindow {
        screen: Theme.primaryScreen()
    id: win
    property bool open: false
    property int currentTab: 0
    property var monitors: []
    property int selectedMonIdx: 0

    property string selRes: ""
    property string selHz: ""
    property real selScale: 1.0
    property bool dirty: false
    property string activeDropdown: "" // "" | "res" | "hz" | "scale"

    visible: card.scale > 0.05 || open
    exclusiveZone: -1
    implicitWidth: 880
    implicitHeight: 560
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-popup"
    WlrLayershell.keyboardFocus: win.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Process {
        id: monProc
        command: ["sh", "-c", "hyprctl monitors all -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text);
                    var list = [];
                    for (var i = 0; i < arr.length; i++) {
                        var m = arr[i];
                        var resMap = {};
                        var modes = m.availableModes || [];
                        for (var j = 0; j < modes.length; j++) {
                            var parts = modes[j].replace("Hz", "").split("@");
                            if (parts.length === 2) {
                                var r = parts[0];
                                var hz = String(Math.round(parseFloat(parts[1])));
                                if (!resMap[r]) resMap[r] = [];
                                if (resMap[r].indexOf(hz) === -1) resMap[r].push(hz);
                            }
                        }
                        var curRes = m.width + "x" + m.height;
                        for (var rk in resMap) resMap[rk].sort(function(a, b) { return parseInt(b) - parseInt(a); });
                        var curHz = String(Math.round(m.refreshRate || 60));
                        if (!resMap[curRes]) resMap[curRes] = [curHz];
                        list.push({
                            name: m.name,
                            width: m.width,
                            height: m.height,
                            x: m.x,
                            y: m.y,
                            scale: m.scale || 1.0,
                            curRes: curRes,
                            curHz: curHz,
                            resMap: resMap,
                            resList: Object.keys(resMap).sort(function(a, b) {
                                var pa = a.split('x'), pb = b.split('x');
                                var diff = (parseInt(pb[0]) * parseInt(pb[1])) - (parseInt(pa[0]) * parseInt(pa[1]));
                                return diff !== 0 ? diff : (parseInt(pb[0]) - parseInt(pa[0]));
                            })
                        });
                    }
                    win.monitors = list;
                    if (list.length > 0) {
                        var idx = Math.min(win.selectedMonIdx, list.length - 1);
                        win.selectedMonIdx = idx;
                        win.syncSelection(idx);
                    }
                    win.dirty = false;
                } catch (e) {}
            }
        }
    }

    function syncSelection(idx) {
        if (idx < 0 || idx >= monitors.length) return;
        var m = monitors[idx];
        selRes = m.curRes;
        selHz = m.curHz;
        selScale = m.scale;
    }

    function writeWorkspacesLua(primaryName) {
        var secName = "";
        for (var i = 0; i < monitors.length; i++) {
            if (monitors[i].name !== primaryName) { secName = monitors[i].name; break; }
        }
        var q = String.fromCharCode(34);
        var nl = String.fromCharCode(10);
        var wsLua = "";
        for (var w = 1; w <= 9; w++) {
            wsLua += "hl.workspace_rule({ workspace = " + q + w + q + ", monitor = " + q + primaryName + q + ", persistent = true" + (w === 1 ? ", default = true" : "") + " })" + nl;
        }
        if (secName !== "") {
            wsLua += "hl.workspace_rule({ workspace = " + q + "name:0" + q + ", monitor = " + q + secName + q + ", persistent = true, default = true })" + nl;
        }
        var escWs = wsLua.replace(/'/g, "'\''");
        var moveCmd = "";
        for (var k = 1; k <= 9; k++) {
            moveCmd += "hyprctl dispatch moveworkspacetomonitor " + k + " " + primaryName + " >/dev/null 2>&1; ";
        }
        if (secName !== "") {
            moveCmd += "hyprctl dispatch moveworkspacetomonitor name:0 " + secName + " >/dev/null 2>&1; ";
        }
        Quickshell.execDetached(["sh", "-c",
            "mkdir -p ~/.local/state && printf '%s' '" + primaryName + "' > ~/.local/state/qs-primary-monitor && " +
            "printf '%s' '" + escWs + "' > ~/.config/hypr/workspaces.lua && " +
            "hyprctl reload >/dev/null 2>&1; " + moveCmd
        ]);
    }

    function setPrimaryMonitor(name) {
        Theme.primaryMonitor = name;
        writeWorkspacesLua(name);
    }

    function snapPosition(idx, nx, ny) {
        if (monitors.length < 2) return { x: nx, y: ny };
        var cur = monitors[idx];
        var cw = cur.width, ch = cur.height;
        var thr = 260;
        var bestDx = thr + 1, bestX = nx;
        var bestDy = thr + 1, bestY = ny;

        for (var i = 0; i < monitors.length; i++) {
            if (i === idx) continue;
            var o = monitors[i];
            var ow = o.width, oh = o.height;

            // Магнетизм по горизонтали (стык в стык + выравнивание)
            var xCands = [
                o.x - cw,       // правый край к левому соседа
                o.x + ow,       // левый край к правому соседа
                o.x,            // левые края вровень
                o.x + ow - cw   // правые края вровень
            ];
            for (var xi = 0; xi < xCands.length; xi++) {
                var dx = Math.abs(nx - xCands[xi]);
                if (dx < bestDx) { bestDx = dx; bestX = xCands[xi]; }
            }

            // Магнетизм по вертикали (стык в стык + выравнивание верх/низ/центр)
            var yCands = [
                o.y - ch,                   // нижний край к верхнему соседа
                o.y + oh,                   // верхний край к нижнему соседа
                o.y,                        // верхние края вровень
                o.y + oh - ch,              // нижние края вровень
                o.y + Math.round((oh - ch) / 2) // по центру
            ];
            for (var yi = 0; yi < yCands.length; yi++) {
                var dy = Math.abs(ny - yCands[yi]);
                if (dy < bestDy) { bestDy = dy; bestY = yCands[yi]; }
            }
        }
        return { x: Math.round(bestX), y: Math.round(bestY) };
    }

    function applyMonitors() {
        var luaLines = "";
        for (var i = 0; i < monitors.length; i++) {
            var m = monitors[i];
            var modeStr = (i === selectedMonIdx) ? (selRes + "@" + selHz) : (m.curRes + "@" + m.curHz);
            var sc = (i === selectedMonIdx) ? selScale : m.scale;
            var posStr = Math.round(m.x) + "x" + Math.round(m.y);
            luaLines += "hl.monitor({ output = \"" + m.name + "\", mode = \"" + modeStr + "\", position = \"" + posStr + "\", scale = " + sc + " })\n";
        }
        var esc = luaLines.replace(/'/g, "'\\''");
        Quickshell.execDetached(["sh", "-c", "printf '%s' '" + esc + "' > ~/.config/hypr/monitors.lua && touch ~/.config/hypr/hyprland.lua"]);
        var pm = Theme.primaryMonitor || (monitors.length > 0 ? monitors[0].name : "");
        if (pm !== "") writeWorkspacesLua(pm);
        win.dirty = false;
    }

    onOpenChanged: {
        if (open) {
            activeDropdown = "";
            monProc.running = true;
        } else {
            activeDropdown = "";
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(1060, parent.width - 80)
        height: Math.min(680, parent.height - 80)
        radius: Theme.radiusCard
        color: Theme.bgSurface
        border.color: Theme.accent
        border.width: 3

        transformOrigin: Item.Center
        scale: win.open ? 1.0 : 0.0
        Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }

        MouseArea {
            anchors.fill: parent
            onClicked: { win.activeDropdown = ""; appsTab.closeMenus(); }
        }

        RowLayout {
            anchors { fill: parent; margins: 3 }
            spacing: 0

            // --- ЛЕВЫЙ САЙДБАР ---
            Rectangle {
                Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                Behavior on color { ColorAnimation { duration: 140 } }
                Layout.preferredWidth: 195
                Layout.fillHeight: true
                color: Theme.bgFrame
                radius: Theme.radiusCard - 3

                Rectangle {
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                    width: 18
                    color: Theme.bgFrame
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 6

                    Text {
                        text: "Настройки"
                        font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.fg
                        Layout.leftMargin: 8; Layout.bottomMargin: 8; Layout.topMargin: 4
                    }

                    Repeater {
                        model: [{ icon: "\uf108", title: "Мониторы" }, { icon: "\uf00a", title: "Приложения" }, { icon: "\uf53f", title: "Внешний вид" }, { icon: "\uf013", title: "Разное" }]
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: Theme.r(12)
                            color: win.currentTab === index ? Theme.accent : (tabM.containsMouse ? Theme.bgPillHover : "transparent")

                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                Text {
                                    text: modelData.icon
                                    font.family: Theme.iconFont; font.pixelSize: 14
                                    color: win.currentTab === index ? Theme.accentOn : Theme.fgMuted
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    font.family: Theme.fontFamily; font.pixelSize: 13
                                    font.weight: win.currentTab === index ? Font.Bold : Font.Bold
                                    color: win.currentTab === index ? Theme.accentOn : Theme.fg
                                }
                            }

                            MouseArea {
                                cursorShape: Qt.PointingHandCursor
                                id: tabM
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: win.currentTab = index
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }

            Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Theme.borderSubtle }

            // --- ПРАВАЯ ЧАСТЬ ---
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    // Заголовок + кнопка закрытия
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: win.currentTab === 0 ? "Мониторы" : (win.currentTab === 1 ? "Приложения" : (win.currentTab === 2 ? "Внешний вид" : "Разное"))
                            font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; color: Theme.fg
                        }
                        Rectangle {
                            scale: closeS.pressed ? 0.94 : (closeS.containsMouse ? 1.04 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                            Behavior on color { ColorAnimation { duration: 140 } }
                            implicitWidth: 30; implicitHeight: 30
                            radius: Theme.r(closeS.containsMouse ? 8 : 15)
                            color: closeS.containsMouse ? Theme.bgPillHover : Theme.bgPill
                            Text { anchors.centerIn: parent; text: "\uf00d"; font.family: Theme.iconFont; font.pixelSize: 12; color: Theme.fgMuted }
                            MouseArea { id: closeS; anchors.fill: parent; hoverEnabled: true; onClicked: win.open = false }
                        }
                    }

                    AppsTab {
                        id: appsTab
                        visible: win.currentTab === 1
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }

                    AppearanceTab {
                        visible: win.currentTab === 2
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }

                    ColumnLayout {
                        visible: win.currentTab === 3
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 56
                            radius: Theme.r(16)
                            color: Theme.bgPill

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Text {
                                    text: ""
                                    font.family: Theme.iconFont
                                    font.pixelSize: 15
                                    color: Theme.accent
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: "Выпрыгивание дока при наведении"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: Theme.fg
                                    }
                                    Text {
                                        text: "Показывать док при поднесении курсора к низу экрана"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.fgMuted
                                    }
                                }
                                Rectangle {
                                    width: 46; height: 26; radius: Theme.r(13)
                                    color: Theme.dockAutoShow ? Theme.accent : Theme.bgElevated
                                    border.color: Theme.dockAutoShow ? Theme.accent : Theme.borderSubtle
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Rectangle {
                                        width: 18; height: 18; radius: Theme.r(9)
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Theme.dockAutoShow ? 24 : 4
                                        color: Theme.dockAutoShow ? Theme.accentOn : Theme.fgMuted
                                        Behavior on x { SpringAnimation { spring: 4.5; damping: 0.28; epsilon: 0.2 } }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Theme.dockAutoShow = !Theme.dockAutoShow;
                                            Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' " + (Theme.dockAutoShow ? "1" : "0") + " > ~/.local/state/qs-dock-autoshow"]);
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 56
                            radius: Theme.r(16)
                            color: Theme.bgPill

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Text {
                                    text: ""
                                    font.family: Theme.iconFont
                                    font.pixelSize: 15
                                    color: Theme.accent
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: "Системный монитор"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: Theme.fg
                                    }
                                    Text {
                                        text: "Показывать загрузку ОЗУ, процессора и видеокарты на панели"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.fgMuted
                                    }
                                }
                                Rectangle {
                                    width: 46; height: 26; radius: Theme.r(13)
                                    color: Theme.showStats ? Theme.accent : Theme.bgElevated
                                    border.color: Theme.showStats ? Theme.accent : Theme.borderSubtle
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Rectangle {
                                        width: 18; height: 18; radius: Theme.r(9)
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Theme.showStats ? 24 : 4
                                        color: Theme.showStats ? Theme.accentOn : Theme.fgMuted
                                        Behavior on x { SpringAnimation { spring: 4.5; damping: 0.28; epsilon: 0.2 } }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Theme.showStats = !Theme.showStats;
                                            Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' " + (Theme.showStats ? "1" : "0") + " > ~/.local/state/qs-show-stats"]);
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 56
                            radius: Theme.r(16)
                            color: Theme.bgPill

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Text {
                                    text: ""
                                    font.family: Theme.iconFont
                                    font.pixelSize: 15
                                    color: Theme.accent
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: "Предпросмотр окон на карте"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: Theme.fg
                                    }
                                    Text {
                                        text: "Показывать содержимое окон на мини-карте ленты"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.fgMuted
                                    }
                                }
                                Rectangle {
                                    width: 46; height: 26; radius: Theme.r(13)
                                    color: Theme.showWindowPreview ? Theme.accent : Theme.bgElevated
                                    border.color: Theme.showWindowPreview ? Theme.accent : Theme.borderSubtle
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Rectangle {
                                        width: 18; height: 18; radius: Theme.r(9)
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Theme.showWindowPreview ? 24 : 4
                                        color: Theme.showWindowPreview ? Theme.accentOn : Theme.fgMuted
                                        Behavior on x { SpringAnimation { spring: 4.5; damping: 0.28; epsilon: 0.2 } }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Theme.showWindowPreview = !Theme.showWindowPreview;
                                            Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' " + (Theme.showWindowPreview ? "1" : "0") + " > ~/.local/state/qs-window-preview"]);
                                        }
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }

                    // Уведомление о несохранённых настройках
                    Rectangle {
                        visible: win.currentTab === 0 && win.dirty
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: Theme.r(12)
                        color: Theme.accentWarm

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                            Text { text: "\uf071"; font.family: Theme.iconFont; font.pixelSize: 13; color: Theme.accentOn }
                            Text {
                                Layout.fillWidth: true
                                text: "Настройки не сохранены — нажмите «Применить»"
                                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.accentOn
                            }
                        }
                    }

                    // Область перетаскивания мониторов
                    Rectangle {
                        visible: win.currentTab === 0
                        Layout.fillWidth: true
                        implicitHeight: 165
                        radius: Theme.r(16)
                        color: Theme.bgFrame
                        border.color: Theme.borderSubtle
                        border.width: 1
                        clip: true

                        Text {
                            anchors { left: parent.left; top: parent.top; margins: 8 }
                            text: "Перетащите мониторы для расположения"
                            font.family: Theme.fontFamily; font.weight: Font.Bold; font.pixelSize: 10; color: Theme.fgMuted
                        }

                        Repeater {
                            model: win.monitors
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool isSel: win.selectedMonIdx === index
                                readonly property bool isPri: (Theme.primaryMonitor ? modelData.name === Theme.primaryMonitor : index === 0)
                                readonly property real uiScale: 0.045

                                x: 110 + modelData.x * uiScale
                                y: 38 + modelData.y * uiScale
                                width: Math.max(76, modelData.width * uiScale)
                                height: Math.max(48, modelData.height * uiScale)
                                radius: Theme.r(10)
                                color: isSel ? Theme.bgElevated : Theme.bgPill
                                border.color: isSel ? Theme.accentWarm : Theme.borderSubtle
                                border.width: 2

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: (parent.parent.isPri ? "★ " : "") + modelData.name
                                        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold; color: Theme.fg
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: (parent.parent.isPri ? "Главный" : "Стол 0") + " • " + Math.round(modelData.x) + ", " + Math.round(modelData.y)
                                        font.family: Theme.fontFamily; font.weight: Font.Bold; font.pixelSize: 9; color: Theme.fgMuted
                                    }
                                }

                                MouseArea {
                                    cursorShape: Qt.PointingHandCursor
                                    anchors.fill: parent
                                    drag.target: parent
                                    drag.minimumX: 8
                                    drag.maximumX: parent.parent.width - parent.width - 8
                                    drag.minimumY: 24
                                    drag.maximumY: parent.parent.height - parent.height - 8
                                    onPressed: {
                                        win.selectedMonIdx = index;
                                        win.syncSelection(index);
                                        win.activeDropdown = "";
                                    }
                                    onReleased: {
                                        var list = win.monitors.slice();
                                        var rawX = Math.round((parent.x - 110) / parent.uiScale / 10) * 10;
                                        var rawY = Math.round((parent.y - 38) / parent.uiScale / 10) * 10;
                                        var snapped = win.snapPosition(index, rawX, rawY);
                                        if (snapped.x !== list[index].x || snapped.y !== list[index].y) win.dirty = true;
                                        list[index].x = snapped.x;
                                        list[index].y = snapped.y;
                                        win.monitors = list;
                                    }
                                }
                            }
                        }
                    }

                    // Главный монитор
                    Rectangle {
                        visible: win.currentTab === 0 && win.monitors.length > 0
                        Layout.fillWidth: true
                        implicitHeight: 42
                        radius: Theme.r(14)
                        readonly property bool isCurPri: win.monitors.length > win.selectedMonIdx && (Theme.primaryMonitor ? win.monitors[win.selectedMonIdx].name === Theme.primaryMonitor : win.selectedMonIdx === 0)
                        color: isCurPri ? Theme.bgElevated : (priMa.containsMouse ? Theme.bgPillHover : Theme.bgPill)
                        border.color: isCurPri ? Theme.accent : Theme.borderSubtle
                        border.width: isCurPri ? 2 : 1
                        Behavior on color { ColorAnimation { duration: 140 } }

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                            Text {
                                text: parent.parent.isCurPri ? "★ Главный монитор (столы 1–9)" : "Сделать главным монитором"
                                font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold
                                color: parent.parent.isCurPri ? Theme.accent : Theme.fg
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                visible: !parent.parent.isCurPri && win.monitors.length > 1
                                text: "Сейчас здесь стол 0"
                                font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.fgMuted
                            }
                        }

                        MouseArea {
                            id: priMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: parent.isCurPri ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: {
                                if (!parent.isCurPri && win.monitors.length > win.selectedMonIdx) {
                                    win.setPrimaryMonitor(win.monitors[win.selectedMonIdx].name);
                                }
                            }
                        }
                    }

                    // Строки с выпадающими списками в стиле GNOME
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: win.currentTab === 0 && win.monitors.length > 0

                        component DropRow: Rectangle {
                            scale: dm.pressed ? 0.94 : (dm.containsMouse ? 1.04 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                            Behavior on color { ColorAnimation { duration: 140 } }
                            property string label: ""
                            property string valueText: ""
                            property bool isOpen: false
                            signal toggled()

                            Layout.fillWidth: true
                            implicitHeight: 44
                            radius: Theme.r(14)
                            color: Theme.bgPill

                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 10
                                Text {
                                    Layout.fillWidth: true
                                    text: label
                                    font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; color: Theme.fg
                                }
                                Rectangle {
                                    scale: dm.pressed ? 0.93 : (dm.containsMouse ? 1.05 : 1.0)
                                    Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    implicitWidth: valRow.implicitWidth + 22
                                    implicitHeight: 30
                                    radius: Theme.r(10)
                                    color: dm.containsMouse || isOpen ? Theme.bgPillHover : Theme.bgFrame
                                    border.color: isOpen ? Theme.accent : Theme.borderSubtle
                                    border.width: 1

                                    RowLayout {
                                        id: valRow
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Text { text: valueText; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.fg }
                                        Text { text: isOpen ? "\uf077" : "\uf078"; font.family: Theme.iconFont; font.pixelSize: 10; color: Theme.fgMuted }
                                    }

                                    MouseArea {
                                        cursorShape: Qt.PointingHandCursor
                                        id: dm
                                        anchors.fill: parent; hoverEnabled: true
                                        onClicked: toggled()
                                    }
                                }
                            }
                        }

                        DropRow {
                            id: resRow
                            label: "Разрешение"
                            valueText: win.selRes.replace("x", " × ")
                            isOpen: win.activeDropdown === "res"
                            onToggled: win.activeDropdown = (win.activeDropdown === "res" ? "" : "res")
                        }

                        DropRow {
                            id: hzRow
                            label: "Частота обновления"
                            valueText: win.selHz + " Hz"
                            isOpen: win.activeDropdown === "hz"
                            onToggled: win.activeDropdown = (win.activeDropdown === "hz" ? "" : "hz")
                        }

                        DropRow {
                            id: scaleRow
                            label: "Масштаб"
                            valueText: win.selScale + "x"
                            isOpen: win.activeDropdown === "scale"
                            onToggled: win.activeDropdown = (win.activeDropdown === "scale" ? "" : "scale")
                        }
                    }

                    Item { visible: win.currentTab === 0; Layout.fillHeight: true }

                    // Кнопка Применить
                    RowLayout {
                        visible: win.currentTab === 0
                        Layout.fillWidth: true
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            scale: appBtnM.pressed ? 0.94 : (appBtnM.containsMouse ? 1.04 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                            Behavior on color { ColorAnimation { duration: 140 } }
                            implicitWidth: 140; implicitHeight: 38
                            radius: Theme.r(appBtnM.containsMouse ? 10 : 19)
                            color: appBtnM.containsMouse ? Theme.accentWarm : Theme.accent
                            Behavior on radius { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                            Text {
                                anchors.centerIn: parent
                                text: "Применить"
                                font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; color: Theme.accentOn
                            }
                            MouseArea {
                                cursorShape: Qt.PointingHandCursor
                                id: appBtnM
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    win.applyMonitors();
                                    win.open = false;
                                }
                            }
                        }
                    }
                }

                // Всплывающий выпадающий список поверх правой панели
                Rectangle {
                    Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on color { ColorAnimation { duration: 140 } }
                    visible: win.activeDropdown !== ""
                    anchors.right: parent.right
                    anchors.rightMargin: 26
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 64
                    width: 190
                    height: Math.min(220, dropList.contentHeight + 12)
                    radius: Theme.r(14)
                    color: Theme.bgElevated
                    border.color: Theme.accent
                    border.width: 2
                    z: 10

                    MouseArea { anchors.fill: parent }

                    ListView {
        OverscrollStretch {}
                        id: dropList
                        anchors.fill: parent; anchors.margins: 6
                        clip: true
                        spacing: 4
                        model: {
                            if (win.activeDropdown === "res") return win.monitors[win.selectedMonIdx]?.resList ?? [];
                            if (win.activeDropdown === "hz") return win.monitors[win.selectedMonIdx]?.resMap[win.selRes] ?? ["60"];
                            if (win.activeDropdown === "scale") return ["2", "1.5", "1.25", "1"];
                            return [];
                        }

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isCur: {
                                if (win.activeDropdown === "res") return win.selRes === modelData;
                                if (win.activeDropdown === "hz") return win.selHz === modelData;
                                if (win.activeDropdown === "scale") return Math.abs(win.selScale - parseFloat(modelData)) < 0.01;
                                return false;
                            }
                            width: dropList.width
                            implicitHeight: 32
                            radius: Theme.r(8)
                            color: isCur ? Theme.accentWarm : (dItemM.containsMouse ? Theme.bgPillHover : "transparent")

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    if (win.activeDropdown === "res") return String(modelData).replace("x", " × ");
                                    if (win.activeDropdown === "hz") return modelData + " Hz";
                                    return modelData + "x";
                                }
                                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: isCur ? Font.Bold : Font.Bold
                                color: isCur ? Theme.accentOn : Theme.fg
                            }

                            MouseArea {
                                cursorShape: Qt.PointingHandCursor
                                id: dItemM
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    if (win.activeDropdown === "res") {
                                        if (win.selRes !== modelData) win.dirty = true;
                                        win.selRes = modelData;
                                        var hzs = win.monitors[win.selectedMonIdx].resMap[modelData] || ["60"];
                                        if (hzs.indexOf(win.selHz) === -1) win.selHz = hzs[0];
                                    } else if (win.activeDropdown === "hz") {
                                        if (win.selHz !== modelData) win.dirty = true;
                                        win.selHz = modelData;
                                    } else if (win.activeDropdown === "scale") {
                                        var sc = parseFloat(modelData);
                                        if (Math.abs(win.selScale - sc) > 0.01) win.dirty = true;
                                        win.selScale = sc;
                                    }
                                    win.activeDropdown = "";
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
