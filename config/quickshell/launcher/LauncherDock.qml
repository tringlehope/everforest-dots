import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../components"
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import ".."

Scope {
    id: launcherRoot
    property bool open: false
    property bool pinned: false
    property bool edgeHovered: false
    property bool dockHovered: false
    property bool hoverShow: false
    property string searchText: ""
    property bool gridView: false
    property string searchEngine: ""
    property var urgentAddrs: ({})
    property bool urgentShow: false
    property double urgentStartMs: 0

    function launchSearchEngine() {
        var q = launcherRoot.searchText.trim();
        var url = "";
        if (launcherRoot.searchEngine === "google") {
            url = q.length > 0 ? ("https://www.google.com/search?q=" + encodeURIComponent(q)) : "https://www.google.com";
        } else if (launcherRoot.searchEngine === "youtube") {
            url = q.length > 0 ? ("https://www.youtube.com/results?search_query=" + encodeURIComponent(q)) : "https://www.youtube.com";
        } else if (launcherRoot.searchEngine === "yandex") {
            url = q.length > 0 ? ("https://ya.ru/search/?text=" + encodeURIComponent(q)) : "https://ya.ru";
        }
        if (url.length > 0) {
            Quickshell.execDetached(["xdg-open", url]);
            launcherRoot.searchEngine = "";
            launcherRoot.searchText = "";
            searchInput.text = "";
            launcherRoot.open = false;
        }
    }

    readonly property var filteredApps: {
        var q1 = launcherRoot.searchText.trim().toLowerCase();
        var q2 = launcherRoot.swapLayout(q1);
        var list = DesktopEntries.applications.values;
        var scored = [];
        for (var i = 0; i < list.length; i++) {
            var app = list[i];
            if (app.noDisplay) continue;
            if (!q1) {
                scored.push({ app: app, score: 0 });
            } else {
                var sc = launcherRoot.scoreApp(app, q1, q2);
                if (sc > 0) scored.push({ app: app, score: sc });
            }
        }
        scored.sort((a, b) => {
            if (q1 && b.score !== a.score) return b.score - a.score;
            var fa = launcherRoot.appFreq[a.app.id] || 0;
            var fb = launcherRoot.appFreq[b.app.id] || 0;
            if (fb !== fa) return fb - fa;
            return a.app.name.localeCompare(b.app.name);
        });
        var res = [];
        for (var j = 0; j < scored.length; j++) res.push(scored[j].app);
        return res;
    }

    function launchFirst() {
        if (launcherRoot.searchEngine !== "") {
            launcherRoot.launchSearchEngine();
            return;
        }
        var list = launcherRoot.filteredApps;
        if (list && list.length > 0) {
            var app = list[0];
            var appId = app.id;
            app.execute();
            launcherRoot.searchEngine = "";
            launcherRoot.searchText = "";
            searchInput.text = "";
            launcherRoot.open = false;
            launcherRoot.recordLaunch(appId);
        }
    }

    function toggleGridView() {
        launcherRoot.gridView = !launcherRoot.gridView;
        Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' " + (launcherRoot.gridView ? "1" : "0") + " > ~/.local/state/qs-launcher-grid"]);
    }

    Process {
        id: viewRead
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-launcher-grid 2>/dev/null || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: launcherRoot.gridView = (text.trim() === "1")
        }
    }
    property var runningClients: []
    property var openOrder: ({})
    property int openSeq: 0
    property var groupedClients: []
    property int activeWsId: 1
    property var appFreq: ({})
    property bool ctxOpen: false
    property string ctxAddr: ""
    property string ctxClass: ""
    property var pinnedApps: []
    property var floatingApps: []

    Process {
        id: floatingRead
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-dock-floating-apps.json 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text);
                    if (Array.isArray(arr)) launcherRoot.floatingApps = arr;
                } catch (e) { launcherRoot.floatingApps = []; }
            }
        }
    }

    function isFloatingClass(cls) {
        if (!cls) return false;
        var low = cls.toLowerCase();
        for (var i = 0; i < floatingApps.length; i++) {
            if ((floatingApps[i].low || "") === low) return true;
        }
        return false;
    }

    Timer {
        id: saveFloatSizeTimer
        interval: 600
        repeat: false
        onTriggered: launcherRoot.writeFloatingFiles(false)
    }

    Timer {
        id: floatSizePollTimer
        interval: 2000
        running: launcherRoot.floatingApps.length > 0
        repeat: true
        onTriggered: clientsProc.running = true
    }

    function writeFloatingFiles(reloadHypr) {
        var next = launcherRoot.floatingApps || [];
        var jsonStr = JSON.stringify(next).replace(/'/g, "'\''");
        var q = String.fromCharCode(34);
        var nl = String.fromCharCode(10);
        var lua = "-- auto-generated by LauncherDock" + nl;
        for (var j = 0; j < next.length; j++) {
            var cname = next[j].className || next[j].low || "";
            if (!cname) continue;
            var safeName = cname.replace(/[^a-zA-Z0-9_-]/g, "_");
            var escRe = cname.split(".").join("[.]");
            lua += "hl.window_rule({" + nl;
            lua += "    name = " + q + "dock-float-" + safeName + "_" + j + q + "," + nl;
            lua += "    match = { class = " + q + "^(" + escRe + ")$" + q + " }," + nl;
            lua += "    float = true," + nl;
            if ((next[j].w || 0) > 50 && (next[j].h || 0) > 50) {
                lua += "    size = " + q + next[j].w + " " + next[j].h + q + "," + nl;
            }
            lua += "})" + nl;
        }
        var escLua = lua.replace(/'/g, "'\''");
        var cmd = "mkdir -p ~/.local/state && printf '%s' '" + jsonStr + "' > ~/.local/state/qs-dock-floating-apps.json && " +
                  "printf '%s' '" + escLua + "' > ~/.config/hypr/floating_apps.lua";
        if (reloadHypr) cmd += " && hyprctl reload >/dev/null 2>&1";
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function toggleFloatingApp(cls) {
        if (!cls) return;
        var low = cls.toLowerCase();
        var next = [];
        var found = false;
        for (var i = 0; i < floatingApps.length; i++) {
            if ((floatingApps[i].low || "") === low) {
                found = true;
            } else {
                next.push(floatingApps[i]);
            }
        }
        var nowFloat = !found;
        if (nowFloat) {
            var item = { className: cls, low: low };
            var clList = launcherRoot.runningClients || [];
            for (var ci = 0; ci < clList.length; ci++) {
                if ((clList[ci].class || "").toLowerCase() === low && clList[ci].size && clList[ci].size.length >= 2) {
                    if (clList[ci].size[0] > 50 && clList[ci].size[1] > 50) {
                        item.w = clList[ci].size[0];
                        item.h = clList[ci].size[1];
                    }
                    break;
                }
            }
            next.push(item);
        }
        launcherRoot.floatingApps = next;

        var jsonStr = JSON.stringify(next).replace(/'/g, "'\''");
        var q = String.fromCharCode(34);
        var nl = String.fromCharCode(10);
        var lua = "-- auto-generated by LauncherDock" + nl;
        for (var j = 0; j < next.length; j++) {
            var cname = next[j].className || next[j].low || "";
            if (!cname) continue;
            var safeName = cname.replace(/[^a-zA-Z0-9_-]/g, "_");
            var escRe = cname.split(".").join("[.]");
            lua += "hl.window_rule({" + nl;
            lua += "    name = " + q + "dock-float-" + safeName + "_" + j + q + "," + nl;
            lua += "    match = { class = " + q + "^(" + escRe + ")$" + q + " }," + nl;
            lua += "    float = true," + nl;
            lua += "})" + nl;
        }
        var escLua = lua.replace(/'/g, "'\''");

        var toggleCmd = "";
        var clients = launcherRoot.runningClients || [];
        for (var k = 0; k < clients.length; k++) {
            var c = clients[k];
            if ((c.class || "").toLowerCase() === low && c.address) {
                var curFloat = (c.floating === true);
                if (curFloat !== nowFloat) {
                    toggleCmd += "hyprctl dispatch " + q + "hl.dsp.window.float({ action = 'toggle', window = 'address:" + c.address + "' })" + q + " >/dev/null 2>&1; ";
                }
            }
        }

        Quickshell.execDetached(["sh", "-c",
            "mkdir -p ~/.local/state && printf '%s' '" + jsonStr + "' > ~/.local/state/qs-dock-floating-apps.json && " +
            "printf '%s' '" + escLua + "' > ~/.config/hypr/floating_apps.lua && " +
            "hyprctl reload >/dev/null 2>&1; " + toggleCmd
        ]);
        clientsProc.running = true;
    }

    Process {
        id: pinnedRead
        running: true
        command: ["sh", "-c", "cat ~/.local/state/qs-dock-pinned-apps.json 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text);
                    if (Array.isArray(arr)) launcherRoot.pinnedApps = arr;
                } catch (e) { launcherRoot.pinnedApps = []; }
            }
        }
    }

    function isPinnedClass(cls) {
        if (!cls) return false;
        var low = cls.toLowerCase();
        for (var i = 0; i < pinnedApps.length; i++) {
            if ((pinnedApps[i].low || "") === low) return true;
        }
        return false;
    }

    function togglePinApp(cls) {
        if (!cls) return;
        var low = cls.toLowerCase();
        var next = [];
        var found = false;
        for (var i = 0; i < pinnedApps.length; i++) {
            if ((pinnedApps[i].low || "") === low) {
                found = true;
            } else {
                next.push(pinnedApps[i]);
            }
        }
        if (!found) {
            next.push({ className: cls, low: low });
        }
        launcherRoot.pinnedApps = next;
        var jsonStr = JSON.stringify(next).replace(/'/g, "'\''");
        Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state && printf '%s' '" + jsonStr + "' > ~/.local/state/qs-dock-pinned-apps.json"]);
    }

    function findDesktopEntry(cls) {
        if (!cls) return null;
        var low = cls.toLowerCase();
        var list = DesktopEntries.applications.values;
        for (var i = 0; i < list.length; i++) {
            var a = list[i];
            if (a.id.toLowerCase() === low || (a.startupClass && a.startupClass.toLowerCase() === low)) return a;
        }
        for (var j = 0; j < list.length; j++) {
            var b = list[j];
            var bid = b.id.toLowerCase();
            if (bid.indexOf(low) !== -1 || low.indexOf(bid) !== -1) return b;
        }
        return null;
    }

    function launchByClass(cls) {
        var entry = findDesktopEntry(cls);
        if (entry) {
            entry.execute();
        } else if (cls) {
            Quickshell.execDetached(["sh", "-c", cls.toLowerCase()]);
        }
    }

    readonly property var dockItems: {
        var items = [];
        var clients = launcherRoot.runningClients || [];
        for (var i = 0; i < launcherRoot.pinnedApps.length; i++) {
            var pa = launcherRoot.pinnedApps[i];
            var low = pa.low || (pa.className || "").toLowerCase();
            var matches = [];
            for (var j = 0; j < clients.length; j++) {
                if ((clients[j].class || "").toLowerCase() === low) {
                    matches.push(clients[j]);
                }
            }
            if (matches.length === 0) {
                items.push({
                    className: pa.className || "",
                    address: "",
                    isRunning: false,
                    isFocused: false,
                    isPinned: true,
                    isSeparator: false
                });
            } else {
                for (var m = 0; m < matches.length; m++) {
                    var mc = matches[m];
                    items.push({
                        className: mc.class || pa.className || "",
                        address: mc.address || "",
                        isRunning: true,
                        isFocused: (mc.focusHistoryID ?? 99) === 0,
                        isPinned: true,
                        isSeparator: false
                    });
                }
            }
        }
        var unpinned = [];
        for (var k = 0; k < clients.length; k++) {
            var cl = clients[k];
            var cLow = (cl.class || "").toLowerCase();
            if (launcherRoot.isPinnedClass(cLow)) continue;
            unpinned.push({
                className: cl.class || "",
                address: cl.address || "",
                isRunning: true,
                isFocused: (cl.focusHistoryID ?? 99) === 0,
                isPinned: false,
                isSeparator: false
            });
        }
        if (items.length > 0 && unpinned.length > 0) {
            items.push({ isSeparator: true, className: "", address: "", isRunning: false, isFocused: false, isPinned: false });
        }
        for (var u = 0; u < unpinned.length; u++) items.push(unpinned[u]);
        return items;
    }
    property string ctxName: ""
    property string ctxIcon: ""
    property real ctxIconCenterX: 0

    Process {
        id: clientsProc
        command: ["python3", "-c", "import json,subprocess,sys; mn=sys.argv[1] if len(sys.argv)>1 else ''; ws=json.loads(subprocess.check_output(['hyprctl','activeworkspace','-j'])); ms=json.loads(subprocess.check_output(['hyprctl','monitors','-j'])); mid=next((m['id'] for m in ms if m['name']==mn), next((m['id'] for m in ms if m.get('focused')),0)); cs=[c for c in json.loads(subprocess.check_output(['hyprctl','clients','-j'])) if c.get('monitor')==mid]; print(ws.get('id',1)); print(json.dumps(cs))", Theme.primaryScreen() ? Theme.primaryScreen().name : ""]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var idx = text.indexOf("\n");
                    if (idx !== -1) {
                        var ws = parseInt(text.slice(0, idx).trim());
                        if (!isNaN(ws)) launcherRoot.activeWsId = ws;
                        var arr = JSON.parse(text.slice(idx + 1));
                        for (var k = 0; k < arr.length; k++) {
                            var ad = arr[k].address;
                            if (ad && launcherRoot.openOrder[ad] === undefined) {
                                launcherRoot.openSeq += 1;
                                launcherRoot.openOrder[ad] = launcherRoot.openSeq;
                            }
                        }
                        arr.sort((a, b) => {
                            var wa = a.workspace?.id ?? 0;
                            var wb = b.workspace?.id ?? 0;
                            if (wa !== wb) return wa - wb;
                            var ax = (a.at && a.at.length > 0) ? a.at[0] : 0;
                            var bx = (b.at && b.at.length > 0) ? b.at[0] : 0;
                            if (Math.abs(ax - bx) > 20) return ax - bx;
                            var ay = (a.at && a.at.length > 1) ? a.at[1] : 0;
                            var by = (b.at && b.at.length > 1) ? b.at[1] : 0;
                            if (ay !== by) return ay - by;
                            return (launcherRoot.openOrder[a.address] || 0) - (launcherRoot.openOrder[b.address] || 0);
                        });
                        launcherRoot.runningClients = arr;
                        var fApps = launcherRoot.floatingApps || [];
                        var sizeChanged = false;
                        for (var fi = 0; fi < fApps.length; fi++) {
                            var fLow = (fApps[fi].low || "").toLowerCase();
                            for (var ci = 0; ci < arr.length; ci++) {
                                var ac = arr[ci];
                                if ((ac.class || "").toLowerCase() === fLow && ac.floating === true && ac.size && ac.size.length >= 2) {
                                    var nw = ac.size[0], nh = ac.size[1];
                                    if (nw > 50 && nh > 50 && (fApps[fi].w !== nw || fApps[fi].h !== nh)) {
                                        fApps[fi].w = nw;
                                        fApps[fi].h = nh;
                                        sizeChanged = true;
                                    }
                                    break;
                                }
                            }
                        }
                        if (sizeChanged) {
                            launcherRoot.floatingApps = fApps;
                            saveFloatSizeTimer.restart();
                        }
                        var map = {};
                        var groups = [];
                        for (var i = 0; i < arr.length; i++) {
                            var wid = arr[i].workspace?.id ?? 1;
                            if (!map[wid]) {
                                map[wid] = { wsId: wid, items: [] };
                                groups.push(map[wid]);
                            }
                            map[wid].items.push(arr[i]);
                        }
                        launcherRoot.groupedClients = groups;
                    }
                } catch (e) {
                    launcherRoot.runningClients = [];
                }
            }
        }
    }

    Timer {
        id: urgentIdleTimer
        interval: 8000
        onTriggered: {
            launcherRoot.urgentAddrs = ({});
            launcherRoot.urgentShow = false;
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var ev = event.name || "";
            var raw = (event.data || "").trim();
            if (ev === "urgent" && raw.length > 0) {
                var norm = raw.indexOf("0x") === 0 ? raw : ("0x" + raw);
                var u = Object.assign({}, launcherRoot.urgentAddrs);
                u[norm] = true;
                launcherRoot.urgentAddrs = u;
                launcherRoot.urgentShow = true;
                launcherRoot.urgentStartMs = Date.now();
                urgentIdleTimer.restart();
                clientsProc.running = true;
                return;
            }
            if (ev === "activewindowv2" && launcherRoot.urgentShow) {
                var act = raw.indexOf("0x") === 0 ? raw : ("0x" + raw);
                if (launcherRoot.urgentAddrs[act] || (Date.now() - launcherRoot.urgentStartMs > 600)) {
                    launcherRoot.urgentAddrs = ({});
                    launcherRoot.urgentShow = false;
                    urgentIdleTimer.stop();
                }
            } else if (ev === "workspacev2" && launcherRoot.urgentShow && (Date.now() - launcherRoot.urgentStartMs > 600)) {
                launcherRoot.urgentAddrs = ({});
                launcherRoot.urgentShow = false;
                urgentIdleTimer.stop();
            } else if (ev === "closewindow" && raw.length > 0) {
                var cl = raw.indexOf("0x") === 0 ? raw : ("0x" + raw);
                if (launcherRoot.urgentAddrs[cl]) {
                    var u2 = Object.assign({}, launcherRoot.urgentAddrs);
                    delete u2[cl];
                    launcherRoot.urgentAddrs = u2;
                    if (Object.keys(u2).length === 0) {
                        launcherRoot.urgentShow = false;
                        urgentIdleTimer.stop();
                    }
                }
            }
            if (launcherRoot.pinned || launcherRoot.open || launcherRoot.hoverShow || launcherRoot.urgentShow || ev === "openwindow" || ev === "closewindow" || ev === "movewindow" || ev === "movewindowv2" || ev === "focusedmon" || ev === "focusedmonv2") {
                clientsProc.running = true;
            }
        }
    }
    Timer {
        interval: 800
        running: launcherRoot.pinned
        repeat: true
        onTriggered: clientsProc.running = true
    }

    Process {
        id: freqRead
        command: ["sh", "-c", "cat ~/.local/state/qs-app-freq.json 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { launcherRoot.appFreq = JSON.parse(text); } catch (e) { launcherRoot.appFreq = {}; }
            }
        }
    }

    function swapLayout(str) {
        var ru = "йцукенгшщзхъфывапролджэячсмитьбюё";
        var en = "qwertyuiop[]asdfghjkl;'zxcvbnm,.`";
        var out = "";
        for (var i = 0; i < str.length; i++) {
            var ch = str.charAt(i);
            var ir = ru.indexOf(ch);
            if (ir !== -1) { out += en.charAt(ir); continue; }
            var ie = en.indexOf(ch);
            if (ie !== -1) { out += ru.charAt(ie); continue; }
            out += ch;
        }
        return out;
    }

    function fuzzyScore(q, target) {
        if (!q || !target) return -1;
        var t = target.toLowerCase();
        var idx = t.indexOf(q);
        if (idx === 0) return 1000 - t.length;
        if (idx > 0) {
            var prev = t.charAt(idx - 1);
            if (prev === " " || prev === "-" || prev === "_") return 850 - idx;
            return 650 - idx;
        }
        var qi = 0;
        var score = 0;
        var streak = 0;
        for (var ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t.charAt(ti) === q.charAt(qi)) {
                score += 10 + streak * 6;
                if (ti === 0 || t.charAt(ti - 1) === " " || t.charAt(ti - 1) === "-" || t.charAt(ti - 1) === "_") {
                    score += 15;
                }
                streak += 1;
                qi += 1;
            } else {
                streak = 0;
                score -= 1;
            }
        }
        if (qi < q.length) return -1;
        return Math.max(1, 300 + score - (t.length - q.length));
    }

    function scoreApp(app, q1, q2) {
        var best = -1;
        var sName = Math.max(fuzzyScore(q1, app.name), fuzzyScore(q2, app.name));
        if (sName > 0) best = Math.max(best, sName + 200);
        if (app.genericName) {
            var sGen = Math.max(fuzzyScore(q1, app.genericName), fuzzyScore(q2, app.genericName));
            if (sGen > 0) best = Math.max(best, sGen);
        }
        if (app.id) {
            var sId = Math.max(fuzzyScore(q1, app.id), fuzzyScore(q2, app.id));
            if (sId > 0) best = Math.max(best, sId - 50);
        }
        if (app.keywords) {
            var kw = Array.isArray(app.keywords) ? app.keywords.join(" ") : String(app.keywords);
            var sKw = Math.max(fuzzyScore(q1, kw), fuzzyScore(q2, kw));
            if (sKw > 0) best = Math.max(best, sKw);
        }
        return best;
    }

    function appNameForClient(cls) {
        if (!cls) return "Приложение";
        var low = cls.toLowerCase();
        var list = DesktopEntries.applications.values;
        for (var i = 0; i < list.length; i++) {
            var a = list[i];
            if (a.id.toLowerCase() === low || (a.startupClass && a.startupClass.toLowerCase() === low)) {
                return a.name || cls;
            }
        }
        for (var j = 0; j < list.length; j++) {
            var b = list[j];
            var bid = b.id.toLowerCase();
            if (bid.indexOf(low) !== -1 || low.indexOf(bid) !== -1) {
                return b.name || cls;
            }
        }
        return cls.charAt(0).toUpperCase() + cls.slice(1);
    }

    function iconForClient(cls) {
        if (!cls) return Quickshell.iconPath("application-x-executable");
        var low = cls.toLowerCase();
        var list = DesktopEntries.applications.values;
        for (var i = 0; i < list.length; i++) {
            var a = list[i];
            if (a.id.toLowerCase() === low || (a.startupClass && a.startupClass.toLowerCase() === low)) {
                return Quickshell.iconPath(a.icon || "application-x-executable", "application-x-executable");
            }
        }
        for (var j = 0; j < list.length; j++) {
            var b = list[j];
            var bid = b.id.toLowerCase();
            if (bid.indexOf(low) !== -1 || low.indexOf(bid) !== -1) {
                return Quickshell.iconPath(b.icon || "application-x-executable", "application-x-executable");
            }
        }
        return Quickshell.iconPath(low, "application-x-executable");
    }

    function recordLaunch(appId) {
        var f = Object.assign({}, launcherRoot.appFreq);
        f[appId] = (f[appId] || 0) + 1;
        launcherRoot.appFreq = f;
        var jsonStr = JSON.stringify(f).replace(/'/g, "'\\''");
        Quickshell.execDetached(["sh", "-c", "printf '%s' '" + jsonStr + "' > ~/.local/state/qs-app-freq.json"]);
    }

    onOpenChanged: {
        Theme.launcherOpen = open;
        if (open) {
            searchEngine = "";
            searchText = "";
            searchInput.text = "";
            searchInput.forceActiveFocus();
            clientsProc.running = true;
            freqRead.running = true;
        }
    }
    onPinnedChanged: if (pinned) clientsProc.running = true
    onCtxOpenChanged: if (!ctxOpen) hideTimer.restart()

    Connections {
        target: Theme
        function onDockAutoShowChanged() {
            if (!Theme.dockAutoShow) {
                launcherRoot.edgeHovered = false
                launcherRoot.hoverShow = false
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 320
        onTriggered: {
            if (!launcherRoot.edgeHovered && !launcherRoot.dockHovered && !launcherRoot.ctxOpen) {
                launcherRoot.hoverShow = false
            }
        }
    }

    // Меню приложений
    PanelWindow {
        screen: Theme.primaryScreen()
        visible: menuCard.anchors.verticalCenterOffset < 940 || launcherRoot.open
        exclusiveZone: -1
        anchors { top: true; bottom: true; left: true; right: true }
        margins.bottom: dockWin.shouldShow ? (dockWin.implicitHeight + Theme.frameThickness + 10) : 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-launcher"
        WlrLayershell.keyboardFocus: launcherRoot.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        MouseArea { anchors.fill: parent; onClicked: launcherRoot.open = false }

        Rectangle {
            id: menuCard
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 950
            width: launcherRoot.gridView ? 840 : 490
            height: launcherRoot.gridView ? 660 : 540
            Behavior on width { SpringAnimation { spring: 4.2; damping: 0.28; epsilon: 0.5 } }
            Behavior on height { SpringAnimation { spring: 4.2; damping: 0.28; epsilon: 0.5 } }
            radius: Theme.radiusCard
            color: Theme.bgSurface
            border.color: Theme.accent
            border.width: 3
            scale: 0.92
            opacity: 0.0

            states: [
                State {
                    name: "open"
                    when: launcherRoot.open
                    PropertyChanges { target: menuCard; anchors.verticalCenterOffset: 0; scale: 1.0; opacity: 1.0 }
                },
                State {
                    name: "closed"
                    when: !launcherRoot.open
                    PropertyChanges { target: menuCard; anchors.verticalCenterOffset: 950; scale: 0.92
            opacity: 0.0 }
                }
            ]

            transitions: [
                Transition {
                    to: "open"
                    ParallelAnimation {
                        SpringAnimation { property: "anchors.verticalCenterOffset"; spring: 4.0; damping: 0.28; epsilon: 0.5 }
                        SpringAnimation { property: "scale"; spring: 4.2; damping: 0.26; epsilon: 0.005 }
                        NumberAnimation { property: "opacity"; duration: 160; easing.type: Easing.OutCubic }
                    }
                },
                Transition {
                    to: "closed"
                    ParallelAnimation {
                        NumberAnimation { property: "anchors.verticalCenterOffset"; duration: 200; easing.type: Easing.InCubic }
                        NumberAnimation { property: "scale"; duration: 200; easing.type: Easing.InCubic }
                        NumberAnimation { property: "opacity"; duration: 170; easing.type: Easing.InCubic }
                    }
                }
            ]

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: Theme.r(14)
                        color: Theme.bgPill

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                            Text {
                                visible: launcherRoot.searchEngine === ""
                                text: "\uf002"
                                font.family: Theme.iconFont; font.pixelSize: 13; color: Theme.fgMuted
                            }
                            Rectangle {
                                visible: launcherRoot.searchEngine !== ""
                                implicitWidth: engRow.implicitWidth + 14
                                implicitHeight: 24
                                radius: Theme.r(8)
                                color: engMouse.containsMouse ? Theme.accentWarm : Theme.accent
                                Behavior on color { ColorAnimation { duration: 150 } }
                                RowLayout {
                                    id: engRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        text: launcherRoot.searchEngine === "google" ? "\uf1a0" : (launcherRoot.searchEngine === "youtube" ? "\uf16a" : "Я")
                                        font.family: launcherRoot.searchEngine === "yandex" ? Theme.fontFamily : Theme.iconFont
                                        font.weight: Font.Black
                                        font.pixelSize: 13
                                        color: Theme.accentOn
                                    }
                                    Text {
                                        text: launcherRoot.searchEngine === "google" ? "Google" : (launcherRoot.searchEngine === "youtube" ? "YouTube" : "Яндекс")
                                        font.family: Theme.fontFamily
                                        font.weight: Font.Bold
                                        font.pixelSize: 11
                                        color: Theme.accentOn
                                    }
                                }
                                MouseArea {
                                    id: engMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        launcherRoot.searchEngine = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                text: launcherRoot.searchText
                                onTextChanged: {
                                    if (launcherRoot.searchEngine === "") {
                                        var mG = text.match(/^\s*([gGпП])\s+(.*)$/);
                                        if (mG) {
                                            launcherRoot.searchEngine = "google";
                                            searchInput.text = mG[2];
                                            return;
                                        }
                                        var mY = text.match(/^\s*([yYнН])\s+(.*)$/);
                                        if (mY) {
                                            launcherRoot.searchEngine = "youtube";
                                            searchInput.text = mY[2];
                                            return;
                                        }
                                        var mZ = text.match(/^\s*([zZяЯ])\s+(.*)$/);
                                        if (mZ) {
                                            launcherRoot.searchEngine = "yandex";
                                            searchInput.text = mZ[2];
                                            return;
                                        }
                                    }
                                    launcherRoot.searchText = text;
                                }
                                font.family: Theme.fontFamily; font.weight: Font.Bold; font.pixelSize: 13
                                color: Theme.fg
                                selectByMouse: true
                                Keys.onEscapePressed: launcherRoot.open = false
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Backspace && searchInput.text.length === 0 && launcherRoot.searchEngine !== "") {
                                        launcherRoot.searchEngine = "";
                                        event.accepted = true;
                                    }
                                }
                                Keys.onReturnPressed: (event) => { launcherRoot.launchFirst(); event.accepted = true; }
                                Keys.onEnterPressed: (event) => { launcherRoot.launchFirst(); event.accepted = true; }
                                Text {
                                    visible: !parent.text
                                    text: launcherRoot.searchEngine === "google" ? "Поиск в Google..." : (launcherRoot.searchEngine === "youtube" ? "Поиск в YouTube..." : (launcherRoot.searchEngine === "yandex" ? "Поиск в Яндексе..." : "Поиск..."))
                                    font.family: Theme.fontFamily; font.weight: Font.Bold; font.pixelSize: 13
                                    color: Theme.fgMuted
                                }
                            }
                        }
                    }

                    Rectangle {
                        implicitWidth: 34; implicitHeight: 34
                        radius: Theme.r(viewMouse.pressed ? 6 : (viewMouse.containsMouse ? 8 : 12))
                        scale: viewMouse.pressed ? 0.92 : (viewMouse.containsMouse ? 1.06 : 1.0)
                        color: viewMouse.containsMouse ? Theme.bgPillHover : Theme.bgPill
                        Behavior on radius { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Text {
                            anchors.centerIn: parent
                            text: launcherRoot.gridView ? "" : ""
                            font.family: Theme.iconFont; font.pixelSize: 13
                            color: Theme.accent
                        }
                        MouseArea {
                            id: viewMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: launcherRoot.toggleGridView()
                        }
                    }

                    Rectangle {
                        implicitWidth: 34; implicitHeight: 34
                        radius: Theme.r(closeMouse.pressed ? 6 : (closeMouse.containsMouse ? 8 : 12))
                        scale: closeMouse.pressed ? 0.92 : (closeMouse.containsMouse ? 1.06 : 1.0)
                        color: closeMouse.containsMouse ? Theme.bgPillHover : Theme.bgPill
                        Behavior on radius { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Text { anchors.centerIn: parent; text: "\uf00d"; font.family: Theme.iconFont; font.pixelSize: 13; color: Theme.fgMuted }
                        MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true; onClicked: launcherRoot.open = false }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
        OverscrollStretch {}
                        id: appList
                        visible: !launcherRoot.gridView
                        anchors.fill: parent
                        anchors.rightMargin: 10
                        clip: true
                        spacing: 6
                        model: launcherRoot.filteredApps

                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: appList.width
                            height: 50

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.r(appMouse.pressed ? 8 : (appMouse.containsMouse ? 11 : 14))
                                scale: appMouse.pressed ? 0.98 : (appMouse.containsMouse ? 1.01 : 1.0)
                                color: appMouse.containsMouse ? Theme.bgPillHover : Theme.bgPill
                                border.width: (index === 0 && launcherRoot.searchText.trim().length > 0) ? 1.5 : 0
                                border.color: Theme.accent
                                Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 12; spacing: 10
                                    IconImage {
                                        source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                        implicitSize: 48
                                        width: 32; height: 32
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold
                                        color: Theme.fg
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: appMouse
                                cursorShape: Qt.PointingHandCursor
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    var appId = modelData.id;
                                    modelData.execute();
                                    launcherRoot.open = false;
                                    launcherRoot.recordLaunch(appId);
                                }
                            }
                        }
                    }

                    GridView {
                        id: appGrid
                        visible: launcherRoot.gridView
                        anchors.fill: parent
                        anchors.rightMargin: 10
                        clip: true
                        cellWidth: Math.floor(width / 6)
                        cellHeight: 108
                        model: launcherRoot.filteredApps

                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: appGrid.cellWidth
                            height: appGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: Theme.r(16)
                                color: Theme.bgPillHover
                                opacity: tileMouse.pressed ? 0.85 : (tileMouse.containsMouse ? 1.0 : ((index === 0 && launcherRoot.searchText.trim().length > 0) ? 0.55 : 0.0))
                                border.width: (index === 0 && launcherRoot.searchText.trim().length > 0) ? 1.5 : 0
                                border.color: Theme.accent
                                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 7
                                spacing: 4

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 62
                                    IconImage {
                                        anchors.centerIn: parent
                                        source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                        implicitSize: 64
                                        width: 60; height: 60
                                        scale: tileMouse.pressed ? 0.92 : (tileMouse.containsMouse ? 1.08 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: Theme.fg
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignTop
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var appId = modelData.id;
                                    modelData.execute();
                                    launcherRoot.open = false;
                                    launcherRoot.recordLaunch(appId);
                                }
                            }
                        }
                    }

                    Canvas {
                        id: scrollWave
                        readonly property var viewObj: launcherRoot.gridView ? appGrid : appList
                        visible: viewObj.contentHeight > viewObj.height
                        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                        width: 6
                        property real pos: viewObj.visibleArea.yPosition
                        property real ratio: viewObj.visibleArea.heightRatio
                        onPosChanged: requestPaint()
                        onRatioChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            var y1 = Math.max(4, pos * height);
                            var h = Math.max(24, ratio * height);
                            var y2 = Math.min(height - 4, y1 + h);
                            ctx.strokeStyle = Theme.accent;
                            ctx.lineWidth = 3;
                            ctx.lineCap = "round";
                            ctx.beginPath();
                            for (var y = y1; y <= y2; y += 2) {
                                var x = width / 2 + Math.sin(y * 0.35) * 1.6;
                                if (y === y1) ctx.moveTo(x, y);
                                else ctx.lineTo(x, y);
                            }
                            ctx.stroke();
                        }
                    }
                }
            }
        }
    }

    // Отдельное компактное окно для нижнего дока (может быть закреплено на экране)
    PanelWindow {
        screen: Theme.primaryScreen()
        id: dockWin
        readonly property bool shouldShow: (launcherRoot.open || launcherRoot.pinned || launcherRoot.hoverShow || launcherRoot.urgentShow) && (launcherRoot.pinned || launcherRoot.dockItems.length > 0)
        visible: dockTrans.y < 112 || shouldShow
        exclusiveZone: launcherRoot.pinned ? 90 : -1
        anchors { bottom: true }
        margins.bottom: 0
        property real winWidth: dockCard.targetWidth + 48
        implicitWidth: winWidth
        implicitHeight: 132
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "qs-dock"

        onShouldShowChanged: if (shouldShow) { shrinkWinTimer.stop(); winWidth = dockCard.targetWidth + 48; }
        Timer {
            id: shrinkWinTimer
            interval: 260
            onTriggered: dockWin.winWidth = dockCard.targetWidth + 48
        }

        ListModel { id: dockModel }

        function syncDockModel() {
            var items = launcherRoot.dockItems || [];
            var keys = [];
            var keySet = {};
            for (var i = 0; i < items.length; i++) {
                var it = items[i];
                var k = it.isSeparator ? "sep" : (it.address !== "" ? "win:" + it.address : "pin:" + (it.className || "").toLowerCase());
                keys.push(k);
                keySet[k] = true;
            }
            for (var r = dockModel.count - 1; r >= 0; r--) {
                if (!keySet[dockModel.get(r).itemKey]) {
                    dockModel.remove(r, 1);
                }
            }
            for (var j = 0; j < items.length; j++) {
                var src = items[j];
                var key = keys[j];
                var found = -1;
                for (var m = j; m < dockModel.count; m++) {
                    if (dockModel.get(m).itemKey === key) {
                        found = m;
                        break;
                    }
                }
                if (found === -1) {
                    dockModel.insert(j, {
                        itemKey: key,
                        className: src.className || "",
                        address: src.address || "",
                        isRunning: src.isRunning === true,
                        isFocused: src.isFocused === true,
                        isUrgent: !src.isSeparator && (launcherRoot.urgentAddrs[src.address] === true),
                        isPinned: src.isPinned === true,
                        isSeparator: src.isSeparator === true
                    });
                } else {
                    if (found !== j) dockModel.move(found, j, 1);
                    var cur = dockModel.get(j);
                    if (cur.className !== (src.className || "")) dockModel.setProperty(j, "className", src.className || "");
                    if (cur.address !== (src.address || "")) dockModel.setProperty(j, "address", src.address || "");
                    if (cur.isRunning !== (src.isRunning === true)) dockModel.setProperty(j, "isRunning", src.isRunning === true);
                    if (cur.isFocused !== (src.isFocused === true)) dockModel.setProperty(j, "isFocused", src.isFocused === true);
                    var urg = !src.isSeparator && (launcherRoot.urgentAddrs[src.address] === true);
                    if (cur.isUrgent !== urg) dockModel.setProperty(j, "isUrgent", urg);
                    if (cur.isPinned !== (src.isPinned === true)) dockModel.setProperty(j, "isPinned", src.isPinned === true);
                    if (cur.isSeparator !== (src.isSeparator === true)) dockModel.setProperty(j, "isSeparator", src.isSeparator === true);
                }
            }
        }

        Component.onCompleted: syncDockModel()
        Connections {
            target: launcherRoot
            function onDockItemsChanged() { dockWin.syncDockModel(); }
            function onUrgentAddrsChanged() { dockWin.syncDockModel(); }
        }

        Rectangle {
            id: dockCard
            readonly property real targetWidth: Math.max(84, dockRow.implicitWidth + 24)
            onTargetWidthChanged: {
                var needed = targetWidth + 48;
                if (!dockWin.shouldShow || dockTrans.y >= 4 || needed >= dockWin.winWidth) {
                    shrinkWinTimer.stop();
                    dockWin.winWidth = needed;
                } else {
                    shrinkWinTimer.restart();
                }
            }
            property double lastWheelMs: 0
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    var dy = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y;
                    if (dy === 0) return;
                    var now = Date.now();
                    if (now - dockCard.lastWheelMs < 120) return;
                    dockCard.lastWheelMs = now;
                    var running = [];
                    var curIdx = -1;
                    for (var i = 0; i < launcherRoot.dockItems.length; i++) {
                        var it = launcherRoot.dockItems[i];
                        if (it.isRunning && it.address) {
                            if (it.isFocused) curIdx = running.length;
                            running.push(it.address);
                        }
                    }
                    if (running.length < 2) return;
                    var step = dy > 0 ? -1 : 1;
                    var nextIdx = (curIdx === -1) ? 0 : (curIdx + step + running.length) % running.length;
                    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = 'address:" + running[nextIdx] + "' })"]);
                }
            }
            HoverHandler {
                onHoveredChanged: {
                    launcherRoot.dockHovered = hovered
                    if (hovered) {
                        hideTimer.stop()
                        launcherRoot.hoverShow = true
                    } else {
                        hideTimer.restart()
                    }
                }
            }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned ? Theme.frameThickness : 0) + 8 }
            width: targetWidth
            height: 82
            Behavior on width { enabled: dockWin.shouldShow && dockTrans.y < 4; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            radius: Theme.r(22)
            color: Theme.bgSurface
            border.color: Theme.accent
            border.width: 3

            transform: Translate {
                id: dockTrans
                y: dockWin.shouldShow ? 0 : 132
                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }

            RowLayout {
                id: dockRow
                anchors.centerIn: parent
                spacing: 8

                Item {
                    id: dockLauncherBtn
                    visible: launcherRoot.pinned
                    implicitWidth: 60
                    implicitHeight: 60
                    width: 60
                    height: 60
                    z: dockLauncherMouse.containsMouse ? 10 : 0

                    Rectangle {
                        anchors.fill: parent
                        radius: dockLauncherMouse.pressed ? Theme.r(8) : (dockLauncherMouse.containsMouse ? Theme.r(12) : Theme.r(14))
                        color: launcherRoot.open ? Theme.accent : Theme.bgPillHover
                        opacity: launcherRoot.open ? 1.0 : (dockLauncherMouse.containsMouse ? 1.0 : 0.0)
                        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }

                    Item {
                        anchors.centerIn: parent
                        width: 46; height: 46
                        scale: dockLauncherMouse.pressed ? 0.90 : (dockLauncherMouse.containsMouse ? 1.45 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                        transform: Translate {
                            y: dockLauncherMouse.containsMouse ? -11 : 0
                            Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "\uf303"
                            font.family: Theme.iconFont
                            font.pixelSize: 28
                            color: launcherRoot.open ? Theme.accentOn : Theme.accent
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                    }

                    MouseArea {
                        id: dockLauncherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            launcherRoot.ctxOpen = false;
                            launcherRoot.open = !launcherRoot.open;
                        }
                    }
                }

                Item {
                    visible: launcherRoot.pinned && dockModel.count > 0
                    implicitWidth: 10
                    implicitHeight: 60
                    Rectangle {
                        anchors.centerIn: parent
                        width: 2
                        height: 34
                        radius: 1
                        color: Theme.borderSubtle
                    }
                }

                Repeater {
                    model: dockModel
                    delegate: Item {
                        id: dockTile
                        readonly property bool isSep: model.isSeparator === true
                        readonly property bool isFocused: !isSep && model.isFocused === true
                        readonly property bool isRunning: !isSep && model.isRunning === true
                        readonly property bool isUrgent: !isSep && model.isUrgent === true
                        implicitWidth: isSep ? 10 : 60
                        implicitHeight: 60
                        width: implicitWidth
                        height: 60
                        z: dockItemMouse.containsMouse ? 10 : 0
                        opacity: 0
                        scale: 0.6
                        Component.onCompleted: {
                            opacity = 1;
                            scale = 1.0;
                        }
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                        Rectangle {
                            visible: !dockTile.isSep
                            anchors.fill: parent
                            radius: dockItemMouse.pressed ? Theme.r(8) : (dockItemMouse.containsMouse ? Theme.r(12) : Theme.r(14))
                            color: dockTile.isFocused ? Theme.bgFrame : Theme.bgPillHover
                            opacity: dockTile.isFocused ? 1.0 : (dockItemMouse.containsMouse ? 1.0 : 0.0)
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            visible: dockTile.isSep
                            anchors.centerIn: parent
                            width: 2
                            height: 34
                            radius: 1
                            color: Theme.borderSubtle
                        }

                        Item {
                            id: iconWrap
                            visible: !dockTile.isSep
                            anchors.centerIn: parent
                            width: 46; height: 46
                            property real bounceY: 0
                            scale: dockItemMouse.pressed ? 0.90 : (dockItemMouse.containsMouse ? 1.45 : 1.0)
                            Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                            transform: [
                                Translate {
                                    y: dockItemMouse.containsMouse ? -11 : 0
                                    Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                                },
                                Translate {
                                    y: iconWrap.bounceY
                                }
                            ]
                            SequentialAnimation {
                                id: bounceAnim
                                running: dockTile.isUrgent && !dockItemMouse.containsMouse
                                loops: Animation.Infinite
                                onRunningChanged: if (!running) iconWrap.bounceY = 0
                                NumberAnimation { target: iconWrap; property: "bounceY"; to: -16; duration: 180; easing.type: Easing.OutCubic }
                                NumberAnimation { target: iconWrap; property: "bounceY"; to: 0; duration: 240; easing.type: Easing.OutBounce }
                                PauseAnimation { duration: 180 }
                            }

                            Image {
                                id: dockIconImg
                                anchors.fill: parent
                                source: launcherRoot.iconForClient(model.className || "")
                                sourceSize: Qt.size(96, 96)
                                asynchronous: true
                                smooth: true
                                visible: status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: dockIconImg.status !== Image.Ready
                                text: "\uf2d0"
                                font.family: Theme.iconFont
                                font.pixelSize: 22
                                color: Theme.fg
                            }
                        }

                        Rectangle {
                            visible: !dockTile.isSep
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            width: dockTile.isFocused ? 20 : (dockTile.isRunning ? 8 : 0)
                            height: 3
                            radius: Theme.r(2)
                            color: dockTile.isUrgent ? Theme.accentWarm : (dockTile.isFocused ? Theme.accent : Theme.fgMuted)
                            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            visible: !dockTile.isSep
                            id: dockItemMouse
                            cursorShape: Qt.PointingHandCursor
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                var addr = model.address || "";
                                var cls = model.className || "";
                                if (mouse.button === Qt.MiddleButton) {
                                    launcherRoot.ctxOpen = false;
                                    if (cls !== "") launcherRoot.launchByClass(cls);
                                    launcherRoot.open = false;
                                    return;
                                }
                                if (mouse.button === Qt.RightButton) {
                                    floatingRead.running = true;
                                    var pt = dockTile.mapToItem(dockWin.contentItem, dockTile.width / 2, 0);
                                    launcherRoot.ctxAddr = addr;
                                    launcherRoot.ctxClass = cls;
                                    launcherRoot.ctxName = launcherRoot.appNameForClient(cls);
                                    launcherRoot.ctxIcon = launcherRoot.iconForClient(cls);
                                    launcherRoot.ctxIconCenterX = pt.x;
                                    launcherRoot.ctxOpen = true;
                                    return;
                                }
                                launcherRoot.ctxOpen = false;
                                if (addr !== "") {
                                    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = 'address:" + addr + "' })"]);
                                } else {
                                    launcherRoot.launchByClass(cls);
                                }
                                launcherRoot.open = false;
                            }
                        }
                    }
                }
            }
        }
    }

    PanelWindow {
        screen: Theme.primaryScreen()
        id: ctxWin
        visible: launcherRoot.ctxOpen
        exclusiveZone: -1
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-dock-menu"

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: launcherRoot.ctxOpen = false
        }

        Rectangle {
            id: ctxCard
            x: Math.max(16, Math.min(parent.width - width - 16, (parent.width - dockWin.width) / 2 + launcherRoot.ctxIconCenterX - width / 2))
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned ? Theme.frameThickness : 0) + 98
            width: 240
            height: ctxCol.implicitHeight + 20
            radius: Theme.radiusCard
            color: Theme.bgSurface
            border.color: Theme.accent
            border.width: 3

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: ctxCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    spacing: 10

                    Item {
                        width: 22; height: 22
                        Image {
                            id: ctxIconImg
                            anchors.fill: parent
                            sourceSize: Qt.size(32, 32)
                            source: launcherRoot.ctxIcon
                            fillMode: Image.PreserveAspectFit
                            visible: false
                        }
                        MultiEffect {
                            anchors.fill: ctxIconImg
                            source: ctxIconImg
                            saturation: -1.0
                            colorization: 0.85
                            colorizationColor: Theme.fg
                            visible: ctxIconImg.status === Image.Ready
                        }
                        Text {
                            anchors.centerIn: parent
                            text: ""
                            font.family: Theme.iconFont; font.pixelSize: 16; color: Theme.fg
                            visible: ctxIconImg.status !== Image.Ready
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: launcherRoot.ctxName
                        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold
                        color: Theme.fg
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.borderSubtle
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Theme.r(ctxPinMouse.pressed ? 6 : (ctxPinMouse.containsMouse ? 9 : 12))
                    scale: ctxPinMouse.pressed ? 0.96 : (ctxPinMouse.containsMouse ? 1.02 : 1.0)
                    color: ctxPinMouse.containsMouse ? Theme.bgPillHover : Theme.bgPill
                    Behavior on radius { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                        Text { text: ""; font.family: Theme.iconFont; font.pixelSize: 13; color: Theme.accent }
                        Text {
                            text: launcherRoot.isPinnedClass(launcherRoot.ctxClass) ? "Открепить от дока" : "Закрепить в доке"
                            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.fg; Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: ctxPinMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            launcherRoot.togglePinApp(launcherRoot.ctxClass);
                            launcherRoot.ctxOpen = false;
                        }
                    }
                }

                Rectangle {
                    readonly property bool isFloat: launcherRoot.isFloatingClass(launcherRoot.ctxClass)
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Theme.r(ctxFloatMouse.pressed ? 6 : (ctxFloatMouse.containsMouse ? 9 : 12))
                    scale: ctxFloatMouse.pressed ? 0.96 : (ctxFloatMouse.containsMouse ? 1.02 : 1.0)
                    color: isFloat ? Theme.accent : (ctxFloatMouse.containsMouse ? Theme.bgPillHover : Theme.bgPill)
                    Behavior on radius { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                        Text { text: ""; font.family: Theme.iconFont; font.pixelSize: 13; color: parent.parent.isFloat ? Theme.accentOn : Theme.accent }
                        Text {
                            text: parent.parent.isFloat ? "Плавающее окно: Вкл" : "Плавающее окно"
                            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold
                            color: parent.parent.isFloat ? Theme.accentOn : Theme.fg
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: ctxFloatMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            launcherRoot.toggleFloatingApp(launcherRoot.ctxClass);
                            launcherRoot.ctxOpen = false;
                        }
                    }
                }

                Rectangle {
                    visible: launcherRoot.ctxAddr !== ""
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Theme.r(ctxCloseMouse.pressed ? 6 : (ctxCloseMouse.containsMouse ? 9 : 12))
                    scale: ctxCloseMouse.pressed ? 0.96 : (ctxCloseMouse.containsMouse ? 1.02 : 1.0)
                    color: ctxCloseMouse.containsMouse ? Theme.bgPillHover : Theme.bgPill
                    Behavior on radius { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                        Text { text: ""; font.family: Theme.iconFont; font.pixelSize: 13; color: Theme.danger }
                        Text { text: "Закрыть окно"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.fg; Layout.fillWidth: true }
                    }

                    MouseArea {
                        id: ctxCloseMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var addr = launcherRoot.ctxAddr;
                            launcherRoot.ctxOpen = false;
                            if (addr !== "") {
                                Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.close({ window = 'address:" + addr + "' })"]);
                            }
                        }
                    }
                }
            }
        }
    }

    // Сенсорная полоса у нижнего края экрана для выдвижения дока
    PanelWindow {
        id: dockEdgeWin
        screen: Theme.primaryScreen()
        visible: Theme.dockAutoShow && !launcherRoot.pinned && !launcherRoot.open
        exclusiveZone: -1
        anchors { bottom: true }
        implicitWidth: Math.max(120, dockCard.width)
        implicitHeight: 1
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-dock-edge"

        Item {
            anchors.fill: parent
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onEntered: {
                    clientsProc.running = true
                    hideTimer.stop()
                    launcherRoot.edgeHovered = true
                    launcherRoot.hoverShow = true
                }
                onExited: {
                    launcherRoot.edgeHovered = false
                    hideTimer.restart()
                }
            }
        }
    }
}
