pragma ComponentBehavior: Bound

import "ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../"
import "matusnip" as Matus

FocusScope {
    id: taskManagerRoot
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    Keys.onEscapePressed: (event) => {
        if (expandedResourceIndex >= 0) expandedResourceIndex = -1;
        else root.collapseToIdle();
        event.accepted = true;
    }

    component TLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 580 ? Font.DemiBold : (weightAxis >= 480 ? Font.Medium : Font.Normal)
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: taskManagerRoot.colText
    }

    function themeHarmonize(hexColor) {
        const base = Qt.color(hexColor);
        const acc = Qt.color(Theme.accent);
        const luma = Math.max(0.68, Math.min(0.78, acc.hslLightness > 0 ? acc.hslLightness : 0.73));
        const sat = Math.max(0.58, Math.min(0.88, acc.hslSaturation > 0 ? acc.hslSaturation : 0.78));
        return Qt.tint(Qt.hsla(base.hslHue, sat, luma, 1.0), Qt.alpha(acc, 0.14));
    }

    readonly property color colText: Theme.text
    readonly property color colSubtext: Theme.subtext
    readonly property color colCpuMetric: Theme.useRoleAccents ? Theme.accent : themeHarmonize("#7cb7ff")
    readonly property color colMemory: Theme.useRoleAccents ? Theme.tertiary : themeHarmonize("#ff7d85")
    readonly property color colGraphics: Theme.useRoleAccents ? Theme.colors.warning : themeHarmonize("#f6c768")
    readonly property color colNetwork: Theme.useRoleAccents ? Theme.secondary : themeHarmonize("#73df9d")
    readonly property color colUpload: Qt.alpha(Theme.text, 0.55)
    readonly property int tableInset: 14
    readonly property int tableGap: 6
    readonly property int pidWidth: 57
    readonly property int cpuWidth: 72
    readonly property int memoryWidth: 84
    readonly property int actionsWidth: 92
    readonly property int processNameInset: 72

    // System Metrics & State
    property real cpuTotal: 0.0
    property int cpuCount: 1
    property var cpuPerCore: []
    property int physicalCores: 1
    property int cpuMaxMhz: 0
    property real cpuMhz: 0
    property real cpuTemp: -1
    property string cpuModel: "Processor"
    property int threadsTotal: 0
    property string load1: "0.00"
    property string load5: "0.00"
    property string load15: "0.00"
    property real memUsedGb: 0.0
    property real memTotalGb: 0.0
    property real memAvailableGb: 0.0
    property real memCachedGb: 0.0
    property real memBuffersGb: 0.0
    property real memFreeGb: 0.0
    property real memPercent: 0.0
    property real swapUsedGb: 0.0
    property real swapTotalGb: 0.0
    property real swapPercent: 0.0
    property real diskUsedGb: 0.0
    property real diskTotalGb: 0.0
    property real diskFreeGb: 0.0
    property real diskPercent: 0.0
    property string diskReadStr: "0 B/s"
    property string diskWriteStr: "0 B/s"
    property string gpuName: "Graphics"
    property real gpuUsage: 0.0
    property real gpuTemp: -1
    property int gpuVramUsedMb: 0
    property int gpuVramTotalMb: 0
    property int gpuClockMhz: 0
    property real gpuPowerW: -1
    property string gpuDriver: ""
    property string netIface: ""
    property string netIp: ""
    property real netRxTotalMb: 0.0
    property real netTxTotalMb: 0.0
    property string netRxStr: "0 B/s"
    property string netTxStr: "0 B/s"
    property real netRxRate: 0.0
    property real netTxRate: 0.0
    property string distroName: "Linux"
    property string kernelVer: ""
    property string uptimeStr: ""
    property int tasksTotalCount: 0
    property int tasksAppsCount: 0
    property int tasksBgCount: 0

    // Clickable Resource Group Expansion (-1 = Overview, 0..3 = Detailed Panel)
    property int expandedResourceIndex: -1
    readonly property int calculatedHeight: 660
    onActiveTabChanged: expandedResourceIndex = -1
    onSearchQueryChanged: expandedResourceIndex = -1

    // Sparkline Live History Arrays
    property var cpuHistory: []
    property var memHistory: []
    property var gpuHistory: []
    property var netHistory: []
    property var uploadHistory: []
    readonly property real networkScale: Math.pow(2, Math.ceil(Math.log2(
        Math.max(128 * 1024, ...netHistory, ...uploadHistory))))

    function pushHistory(arr, val, maxLen) {
        const sample = typeof val === "number" ? val : 0;
        var a = arr ? arr.slice() : [];
        a.push(sample);
        while (a.length > (maxLen || 24)) a.shift();
        return a;
    }

    function formatCpu(rounded, raw) {
        const value = rounded || 0;
        return value === 0 && raw > 0 ? "<0.1%" : value.toFixed(1) + "%";
    }

    property var rawApps: []
    property var rawBackground: []
    property var rawAll: []

    property int activeTab: 0 // 0: Apps, 1: Background, 2: All
    property string sortField: "cpu" // "cpu", "mem", "name"
    property bool sortAsc: false
    property string searchQuery: ""
    property string statusMessage: ""
    property bool snapshotReady: false

    // Expose dynamic list metrics for reactive Notch container height
    readonly property real listViewContentHeight: processList.contentHeight
    readonly property int displayCount: displayProcessModel.count
    property alias searchInput: searchInput

    // Accordion expand/collapse & detail inspector state tracking
    property var expandedPids: ({})
    property var expandedDetailPids: ({})
    property var appsChildrenByPid: ({})
    property var bgChildrenByPid: ({})

    function groupKey(pid, tabOverride) {
        if (typeof pid === "string" && pid.indexOf(":") !== -1) return pid;
        return (tabOverride !== undefined ? tabOverride : activeTab) + ":" + pid;
    }

    function toggleExpand(pid, tabOverride) {
        const key = groupKey(pid, tabOverride);
        var copy = Object.assign({}, expandedPids);
        if (copy[key]) {
            delete copy[key];
        } else {
            copy[key] = true;
        }
        expandedPids = copy;
    }

    function toggleDetail(pid, tabOverride) {
        const key = groupKey(pid, tabOverride);
        var copy = Object.assign({}, expandedDetailPids);
        if (copy[key]) {
            delete copy[key];
        } else {
            copy[key] = true;
        }
        expandedDetailPids = copy;
    }

    function toggleResourceDetail(idx) {
        expandedResourceIndex = (expandedResourceIndex === idx) ? -1 : idx;
    }

    function copyPidToClipboard(pid) {
        if (!pid) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' '" + pid + "' | (wl-copy 2>/dev/null || xclip -selection clipboard 2>/dev/null || true)"]);
        statusMessage = "Copied PID " + pid + " to clipboard";
        statusTimer.restart();
    }

    function jumpToProcess(pid) {
        expandedResourceIndex = -1;
        if (!pid) return;
        for (let i = 0; i < displayProcessModel.count; i++) {
            if (displayProcessModel.get(i).pid === pid) {
                processList.currentIndex = i;
                processList.positionViewAtIndex(i, ListView.Contain);
                const ch = childrenForRow(pid);
                if (ch.length > 0 && !expandedPids[groupKey(pid)]) toggleExpand(pid);
                else if (ch.length === 0 && !expandedDetailPids[groupKey(pid)]) toggleDetail(pid);
                return;
            }
        }
        // Fallback: switch to All tab and focus it
        activeTab = 2;
        searchInput.text = "";
        applyFilterAndSort(true);
        for (let j = 0; j < displayProcessModel.count; j++) {
            if (displayProcessModel.get(j).pid === pid) {
                processList.currentIndex = j;
                processList.positionViewAtIndex(j, ListView.Center);
                const gk = groupKey(pid, 2);
                var dc = Object.assign({}, expandedDetailPids);
                dc[gk] = true;
                expandedDetailPids = dc;
                return;
            }
        }
    }

    function childrenForRow(pid) {
        if (activeTab === 0) return appsChildrenByPid[pid] || [];
        if (activeTab === 1) return bgChildrenByPid[pid] || [];
        return [];
    }

    function topConsumers(metric, limit) {
        const combined = (rawApps || []).concat(rawBackground || []);
        const sorted = combined.slice().sort((a, b) => {
            if (metric === "mem") return (b.mem_mb || 0) - (a.mem_mb || 0);
            return ((b.cpu_raw ?? b.cpu ?? 0) - (a.cpu_raw ?? a.cpu ?? 0)) || ((b.mem_mb || 0) - (a.mem_mb || 0));
        });
        return sorted.slice(0, limit || 3);
    }

    ListModel { id: displayProcessModel }

    function forceSearchFocus() {
        if (searchInput) searchInput.forceActiveFocus();
    }

    function refresh() {
        if (!taskPoller.running) {
            taskPoller.running = true;
        }
    }

    function killProcess(pid, force) {
        if (!pid || pid <= 0 || taskKiller.running) return;
        var modeName = force ? "Force terminating (SIGKILL)" : "Terminating";
        statusMessage = modeName + " PID " + pid + "...";
        statusTimer.restart();

        // Optimistically remove from UI list if top-level app
        for (var i = 0; i < displayProcessModel.count; i++) {
            if (displayProcessModel.get(i).pid === pid) {
                displayProcessModel.remove(i);
                break;
            }
        }

        // Optimistically remove child from children map if child process
        var updatedMap = Object.assign({}, appsChildrenByPid);
        var foundChild = false;
        for (var rootPid in updatedMap) {
            var chList = updatedMap[rootPid] || [];
            var filtered = chList.filter(function(c) { return c.pid !== pid; });
            if (filtered.length !== chList.length) {
                updatedMap[rootPid] = filtered;
                foundChild = true;
                break;
            }
        }
        if (foundChild) appsChildrenByPid = updatedMap;

        taskKiller.command = [
            "python3",
            NotchConfig.scriptsDir + "/task_manager.py",
            "kill",
            pid.toString(),
            force ? "--force" : ""
        ];
        taskKiller.running = true;
    }

    function focusWindow(address, pid) {
        var cleanAddr = address ? String(address).trim() : "";
        if (!cleanAddr && (!pid || pid <= 0)) return;

        var targetSelector = "";
        if (cleanAddr !== "") {
            var formattedAddr = cleanAddr.startsWith("0x") ? cleanAddr : ("0x" + cleanAddr);
            targetSelector = "address:" + formattedAddr;
        } else {
            targetSelector = "pid:" + pid;
        }

        root.collapseToIdle();

        if (cleanAddr !== "" && typeof Hyprland !== "undefined") {
            try {
                Hyprland.dispatch(`hl.dsp.focus({ window = "${targetSelector}" })`);
            } catch(e) {}
        }

        focusDelayTimer.targetSelector = targetSelector;
        focusDelayTimer.restart();
    }

    Timer {
        id: focusDelayTimer
        interval: 45
        repeat: false
        property string targetSelector: ""
        onTriggered: {
            windowFocuser.command = [
                "python3",
                NotchConfig.scriptsDir + "/task_manager.py",
                "focus",
                targetSelector
            ];
            windowFocuser.running = true;
        }
    }

    property int lastRenderedTab: -1
    property string lastSearchQuery: ""
    property string lastSortField: ""
    property bool lastSortAsc: false

    function restoreSelection(pid, fallback) {
        if (pid > 0) {
            for (let index = 0; index < displayProcessModel.count; index++) {
                if (displayProcessModel.get(index).pid === pid) {
                    processList.currentIndex = index;
                    return;
                }
            }
        }
        processList.currentIndex = (fallback !== undefined && fallback >= 0) ? Math.min(fallback, displayProcessModel.count - 1) : -1;
    }

    function applyFilterAndSort(userTriggered) {
        const selectedIndex = processList.currentIndex;
        const selected = selectedIndex >= 0 && selectedIndex < displayProcessModel.count
            ? displayProcessModel.get(selectedIndex).pid : -1;
        var q = searchQuery.toLowerCase().trim();
        var src = (activeTab === 0) ? rawApps : ((activeTab === 1) ? rawBackground : rawAll);
        var filteredList = [];

        for (var i = 0; i < src.length; i++) {
            var p = src[i];
            if (q !== "") {
                var matchesName = p.name && p.name.toLowerCase().indexOf(q) !== -1;
                var matchesDisplay = p.display_name && p.display_name.toLowerCase().indexOf(q) !== -1;
                var matchesTitle = p.title && p.title.toLowerCase().indexOf(q) !== -1;
                var matchesPid = p.pid && p.pid.toString().indexOf(q) !== -1;
                var matchesUser = p.user && p.user.toLowerCase().indexOf(q) !== -1;
                if (!matchesName && !matchesDisplay && !matchesTitle && !matchesPid && !matchesUser) {
                    continue;
                }
            }
            filteredList.push(p);
        }

        // Sort the filtered list
        filteredList.sort(function(a, b) {
            var diff = 0;
            if (sortField === "cpu") {
                diff = (a.cpu_raw ?? a.cpu) - (b.cpu_raw ?? b.cpu);
                if (Math.abs(diff) < 0.001) diff = a.mem_mb - b.mem_mb;
            } else if (sortField === "mem") {
                diff = a.mem_mb - b.mem_mb;
            } else if (sortField === "name") {
                diff = (a.display_name || a.name).localeCompare(b.display_name || b.name);
            }
            return (sortAsc ? diff : -diff) || a.pid - b.pid;
        });

        var tabChanged = (lastRenderedTab !== activeTab);
        var searchChanged = (lastSearchQuery !== q);
        var sortChanged = (lastSortField !== sortField || lastSortAsc !== sortAsc);
        var isInitial = (displayProcessModel.count === 0);

        lastRenderedTab = activeTab;
        lastSearchQuery = q;
        lastSortField = sortField;
        lastSortAsc = sortAsc;

        // If switching tabs or initially empty, populate directly
        if (isInitial || tabChanged) {
            if (tabChanged && !isInitial) tabFade.restart();
            displayProcessModel.clear();
            for (var j = 0; j < filteredList.length; j++) {
                displayProcessModel.append(filteredList[j]);
            }
            restoreSelection(tabChanged ? -1 : selected, -1);
            return;
        }

        // --- IN-PLACE BTOP-STYLE RECONCILIATION ---
        // 1. Build lookup dictionary of new data by PID
        var newMap = {};
        for (var k = 0; k < filteredList.length; k++) {
            newMap[filteredList[k].pid] = filteredList[k];
        }

        // 2. Remove dead processes that no longer exist
        for (var d = displayProcessModel.count - 1; d >= 0; d--) {
            var dPid = displayProcessModel.get(d).pid;
            if (!newMap[dPid]) {
                displayProcessModel.remove(d);
            }
        }

        // 3. Update existing processes in-place without destroying delegates
        var existingPids = {};
        for (var u = 0; u < displayProcessModel.count; u++) {
            var curItem = displayProcessModel.get(u);
            var updatedData = newMap[curItem.pid];
            if (updatedData) {
                existingPids[curItem.pid] = true;
                if (curItem.cpu !== updatedData.cpu) displayProcessModel.setProperty(u, "cpu", updatedData.cpu);
                if (curItem.cpu_raw !== updatedData.cpu_raw) displayProcessModel.setProperty(u, "cpu_raw", updatedData.cpu_raw);
                if (curItem.mem_mb !== updatedData.mem_mb) displayProcessModel.setProperty(u, "mem_mb", updatedData.mem_mb);
                if (curItem.mem_percent !== updatedData.mem_percent) displayProcessModel.setProperty(u, "mem_percent", updatedData.mem_percent);
                if (curItem.mem_bytes !== updatedData.mem_bytes) displayProcessModel.setProperty(u, "mem_bytes", updatedData.mem_bytes);
                if (curItem.title !== updatedData.title) displayProcessModel.setProperty(u, "title", updatedData.title);
                if (curItem.cmd !== updatedData.cmd) displayProcessModel.setProperty(u, "cmd", updatedData.cmd);
                if (curItem.state !== updatedData.state) displayProcessModel.setProperty(u, "state", updatedData.state);
                if (curItem.threads !== updatedData.threads) displayProcessModel.setProperty(u, "threads", updatedData.threads);
                if (curItem.uptime !== updatedData.uptime) displayProcessModel.setProperty(u, "uptime", updatedData.uptime);
                if (curItem.pss_mb !== updatedData.pss_mb) displayProcessModel.setProperty(u, "pss_mb", updatedData.pss_mb);
                if (curItem.proc_count !== updatedData.proc_count) displayProcessModel.setProperty(u, "proc_count", updatedData.proc_count);
                if (curItem.workspace !== updatedData.workspace) displayProcessModel.setProperty(u, "workspace", updatedData.workspace);
                if (curItem.address !== updatedData.address) displayProcessModel.setProperty(u, "address", updatedData.address);
                if (curItem.has_window !== updatedData.has_window) displayProcessModel.setProperty(u, "has_window", updatedData.has_window);
            }
        }

        // 4. Append any newly appeared processes
        for (var a = 0; a < filteredList.length; a++) {
            var newProc = filteredList[a];
            if (!existingPids[newProc.pid]) {
                displayProcessModel.append(newProc);
            }
        }

        // Update the readings in place while the pointer or scrolling is in the list.
        const interacting = processHover.hovered || processList.moving || vbar.pressed;
        if (userTriggered || sortChanged || searchChanged || !interacting) {
            // Snapshot once. Scanning the QML model for every PID was quadratic
            // in expensive JS/QML crossings. Move adjacent runs together.
            const order = [];
            for (let i = 0; i < displayProcessModel.count; ++i)
                order.push(displayProcessModel.get(i).pid);
            for (let target = 0; target < filteredList.length; ++target) {
                const pid = filteredList[target].pid;
                if (order[target] === pid) continue;
                const pos = order.indexOf(pid, target + 1);
                if (pos < 0) continue;
                let count = 1;
                while (pos + count < order.length && order[pos + count] === filteredList[target + count].pid)
                    ++count;
                displayProcessModel.move(pos, target, count);
                order.splice(target, 0, ...order.splice(pos, count));
                target += count - 1;
            }
        }
        restoreSelection(selected, -1);
    }

    Timer {
        id: statusTimer
        interval: 2500
        repeat: false
        onTriggered: taskManagerRoot.statusMessage = ""
    }

    // Auto-refresh timer when module is active
    Timer {
        id: autoRefreshTimer
        interval: 2000
        repeat: true
        running: taskManagerRoot.visible && root.activeMode === "taskmanager"
        onTriggered: {
            if (!taskPoller.running) {
                taskPoller.running = true;
            }
        }
    }

    onVisibleChanged: {
        if (visible && root.activeMode === "taskmanager") {
            refresh();
            Qt.callLater(forceSearchFocus);
        }
    }

    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode === "taskmanager") {
                taskManagerRoot.refresh();
                Qt.callLater(forceSearchFocus);
            }
        }
    }

    Component.onCompleted: {
        refresh();
    }

    // ==========================================
    // BACKEND PROCESSES
    // ==========================================
    Process {
        id: taskPoller
        running: false
        command: [
            "python3",
            NotchConfig.scriptsDir + "/task_manager.py",
            "list"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = this.text.trim();
                if (!raw) return;
                try {
                    var data = JSON.parse(raw);
                    if (data.cpu_total !== undefined) {
                        taskManagerRoot.cpuTotal = data.cpu_total;
                        taskManagerRoot.cpuCount = data.cpu_count || 1;
                        taskManagerRoot.cpuPerCore = data.cpu_per_core || [];
                        taskManagerRoot.physicalCores = data.physical_cores || taskManagerRoot.cpuCount;
                        taskManagerRoot.cpuMaxMhz = data.cpu_max_mhz || 0;
                        taskManagerRoot.cpuMhz = data.cpu_mhz || 0;
                        taskManagerRoot.cpuTemp = (data.cpu_temp !== undefined) ? data.cpu_temp : -1;
                        taskManagerRoot.cpuModel = data.cpu_model || "Processor";
                        taskManagerRoot.threadsTotal = data.threads_total || 0;
                        taskManagerRoot.load1 = data.load_1 || "0.00";
                        taskManagerRoot.load5 = data.load_5 || "0.00";
                        taskManagerRoot.load15 = data.load_15 || "0.00";
                        taskManagerRoot.memUsedGb = data.mem_used_gb || 0;
                        taskManagerRoot.memTotalGb = data.mem_total_gb || 1;
                        taskManagerRoot.memAvailableGb = data.mem_available_gb || 0;
                        taskManagerRoot.memCachedGb = data.mem_cached_gb || 0;
                        taskManagerRoot.memBuffersGb = data.mem_buffers_gb || 0;
                        taskManagerRoot.memFreeGb = data.mem_free_gb || 0;
                        taskManagerRoot.memPercent = data.mem_percent || 0;
                        taskManagerRoot.swapUsedGb = data.swap_used_gb || 0;
                        taskManagerRoot.swapTotalGb = data.swap_total_gb || 0;
                        taskManagerRoot.swapPercent = data.swap_percent || 0;
                        taskManagerRoot.diskUsedGb = data.disk_used_gb || 0;
                        taskManagerRoot.diskTotalGb = data.disk_total_gb || 1;
                        taskManagerRoot.diskFreeGb = data.disk_free_gb || 0;
                        taskManagerRoot.diskPercent = data.disk_percent || 0;
                        taskManagerRoot.diskReadStr = data.disk_read_str || "0 B/s";
                        taskManagerRoot.diskWriteStr = data.disk_write_str || "0 B/s";
                        taskManagerRoot.gpuName = data.gpu_name || "Graphics";
                        taskManagerRoot.gpuUsage = data.gpu_usage || 0;
                        taskManagerRoot.gpuTemp = (data.gpu_temp !== undefined) ? data.gpu_temp : -1;
                        taskManagerRoot.gpuVramUsedMb = data.gpu_vram_used_mb || 0;
                        taskManagerRoot.gpuVramTotalMb = data.gpu_vram_total_mb || 0;
                        taskManagerRoot.gpuClockMhz = data.gpu_clock_mhz || 0;
                        taskManagerRoot.gpuPowerW = (data.gpu_power_w !== undefined) ? data.gpu_power_w : -1;
                        taskManagerRoot.gpuDriver = data.gpu_driver || "";
                        taskManagerRoot.netIface = data.net_iface || "";
                        taskManagerRoot.netIp = data.net_ip || "";
                        taskManagerRoot.netRxTotalMb = data.net_rx_total_mb || 0;
                        taskManagerRoot.netTxTotalMb = data.net_tx_total_mb || 0;
                        taskManagerRoot.netRxStr = data.net_rx_str || "0 B/s";
                        taskManagerRoot.netTxStr = data.net_tx_str || "0 B/s";
                        taskManagerRoot.netRxRate = data.net_rx_rate || 0;
                        taskManagerRoot.netTxRate = data.net_tx_rate || 0;
                        taskManagerRoot.distroName = data.distro || "Linux";
                        taskManagerRoot.kernelVer = data.kernel || "";
                        taskManagerRoot.uptimeStr = data.uptime_str || "";
                        taskManagerRoot.tasksTotalCount = data.tasks_total || 0;
                        taskManagerRoot.tasksAppsCount = data.tasks_apps || 0;
                        taskManagerRoot.tasksBgCount = data.tasks_bg || 0;

                        // Push live history points for sparkline graphs
                        taskManagerRoot.cpuHistory = taskManagerRoot.pushHistory(taskManagerRoot.cpuHistory, taskManagerRoot.cpuTotal, 24);
                        taskManagerRoot.memHistory = taskManagerRoot.pushHistory(taskManagerRoot.memHistory, taskManagerRoot.memPercent, 24);
                        taskManagerRoot.gpuHistory = taskManagerRoot.pushHistory(taskManagerRoot.gpuHistory, taskManagerRoot.gpuUsage, 24);
                        taskManagerRoot.netHistory = taskManagerRoot.pushHistory(taskManagerRoot.netHistory, taskManagerRoot.netRxRate, 24);
                        taskManagerRoot.uploadHistory = taskManagerRoot.pushHistory(taskManagerRoot.uploadHistory, taskManagerRoot.netTxRate, 24);

                        taskManagerRoot.rawApps = data.apps || [];
                        taskManagerRoot.rawBackground = data.background || [];
                        taskManagerRoot.rawAll = data.all || [];

                        // Populate children maps for instant reactive accordion access across tabs
                        var chMap = {};
                        for (var k = 0; k < (data.apps || []).length; k++) {
                            var appObj = data.apps[k];
                            chMap[appObj.pid] = appObj.children || [];
                        }
                        taskManagerRoot.appsChildrenByPid = chMap;

                        var bgMap = {};
                        for (var b = 0; b < (data.background || []).length; b++) {
                            var bgObj = data.background[b];
                            bgMap[bgObj.pid] = bgObj.children || [];
                        }
                        taskManagerRoot.bgChildrenByPid = bgMap;

                        taskManagerRoot.snapshotReady = true;
                        taskManagerRoot.applyFilterAndSort();
                    }
                } catch (e) {
                    console.log("TaskManager JSON parse error:", e);
                }
            }
        }
    }

    Process {
        id: taskKiller
        running: false
        onExited: {
            taskPoller.running = true;
        }
    }

    Process {
        id: windowFocuser
        running: false
    }

    readonly property var resources: [
        {
            name: "Processor", tone: colCpuMetric, level: cpuTotal / 100, icon: "memory",
            value: Math.round(cpuTotal) + "%", compact: Math.round(cpuTotal) + "%",
            detail: [cpuCount + " threads", cpuTemp >= 0 ? Math.round(cpuTemp) + " °C" : "",
                cpuMhz > 0 ? (cpuMhz / 1000).toFixed(1) + " GHz" : ""].filter(Boolean).join(" · "),
            hint: cpuModel + "\nLoad " + load1 + " / " + load5 + " / " + load15,
            series: cpuHistory, ceiling: 100, hot: cpuTotal >= 90
        },
        {
            name: "Memory", tone: colMemory, level: memPercent / 100, icon: "storage",
            value: memUsedGb.toFixed(1) + " GB", compact: Math.round(memPercent) + "%",
            detail: "of " + memTotalGb.toFixed(1) + " GB · " + Math.round(memPercent) + "%",
            hint: swapTotalGb > 0 ? "Swap " + swapUsedGb.toFixed(1) + " / " + swapTotalGb.toFixed(1) + " GB" : "No swap configured",
            series: memHistory, ceiling: 100, hot: memPercent >= 90
        },
        {
            name: "Graphics", tone: colGraphics, level: gpuUsage / 100, icon: "developer_board",
            value: Math.round(gpuUsage) + "%", compact: Math.round(gpuUsage) + "%",
            detail: [gpuName !== "Graphics" ? gpuName.replace(" Laptop GPU", "") : "",
                gpuTemp >= 0 ? Math.round(gpuTemp) + " °C" : ""].filter(Boolean).join(" · "),
            hint: gpuName, series: gpuHistory, ceiling: 100, hot: gpuUsage >= 90
        },
        {
            name: "Network", tone: colNetwork, level: netRxRate / networkScale, icon: "swap_vert",
            value: "↓ " + netRxStr, compact: netRxStr, detail: "↑ " + netTxStr,
            hint: "Disk " + diskUsedGb.toFixed(0) + " / " + diskTotalGb.toFixed(0)
                + " GB used · " + Math.round(diskPercent) + "%",
            series: netHistory, upload: uploadHistory, ceiling: networkScale, hot: false
        }
    ]
    function chartValue(resourceIndex: int, value: real): string {
        if (resourceIndex !== 3) return Math.round(value) + "%";
        if (value >= 1048576) return (value / 1048576).toFixed(1) + " MB/s";
        if (value >= 1024) return (value / 1024).toFixed(1) + " KB/s";
        return Math.round(value) + " B/s";
    }

    function sortBy(field: string): void {
        sortAsc = sortField === field ? !sortAsc : field === "name";
        sortField = field;
        applyFilterAndSort(true);
    }

    function memoryText(mb: real): string {
        return mb >= 1024 ? (mb / 1024).toFixed(1) + " GB" : Math.round(mb) + " MB";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 2
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 9

            Matus.MatusIconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                buttonSize: 32
                iconSize: 17
                iconName: "arrow_back"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: "transparent"
                hoverColor: Theme.glassHighest
                iconColor: Theme.text
                hoverIconColor: Theme.accent
                onClicked: root.switchMode("utility", true)
            }

            TLabel {
                Layout.fillWidth: true
                text: "System Monitor"
                font.pixelSize: 21
                weightAxis: 620
            }

            Rectangle {
                Layout.preferredWidth: 314
                Layout.preferredHeight: 32
                radius: 16
                color: searchInput.activeFocus ? Qt.tint(Theme.glassCard, Qt.alpha(Theme.accent, 0.09)) : Theme.glassCard
                Behavior on color { ColorAnimation { duration: 155 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 4
                    spacing: 8

                    MaterialSymbol {
                        text: "search"
                        iconSize: 17
                        color: searchInput.activeFocus ? Theme.accent : Theme.subtext
                    }

                    TextField {
                        id: searchInput
                        Layout.fillWidth: true
                        padding: 0
                        color: Theme.text
                        font.family: "Google Sans Flex"
                        font.pixelSize: 13
                        placeholderText: "Search processes, windows, users or PID"
                        placeholderTextColor: Theme.subtext
                        background: null
                        selectByMouse: true
                        Accessible.name: "Search processes"

                        onTextChanged: {
                            taskManagerRoot.searchQuery = text;
                            taskManagerRoot.applyFilterAndSort(true);
                        }

                        Keys.onDownPressed: event => {
                            taskManagerRoot.expandedResourceIndex = -1;
                            if (processList.count > 0) {
                                processList.currentIndex = Math.min(processList.count - 1, processList.currentIndex + 1);
                                processList.positionViewAtIndex(processList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }

                        Keys.onUpPressed: event => {
                            taskManagerRoot.expandedResourceIndex = -1;
                            if (processList.count > 0) {
                                processList.currentIndex = Math.max(0, processList.currentIndex - 1);
                                processList.positionViewAtIndex(processList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }

                        Keys.onDeletePressed: event => {
                            const index = processList.currentIndex;
                            if (!resourceDetailDrawer.isOpen && text === "" && index >= 0 && index < displayProcessModel.count) {
                                taskManagerRoot.killProcess(displayProcessModel.get(index).pid,
                                    (event.modifiers & Qt.ShiftModifier) !== 0);
                                event.accepted = true;
                            } else {
                                event.accepted = false;
                            }
                        }
                    }

                    IconAction {
                        glyph: "close"
                        hint: "Clear search"
                        visible: searchInput.text !== ""
                        onTriggered: {
                            searchInput.clear();
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            IconAction {
                glyph: "terminal"
                hint: "Developer dashboard"
                onTriggered: root.switchMode("developer", true)
            }

            TLabel {
                text: taskManagerRoot.uptimeStr ? "Uptime  " + taskManagerRoot.uptimeStr : ""
                color: taskManagerRoot.colSubtext
                font.pixelSize: 11
            }

            Matus.MatusIconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                buttonSize: 32
                iconSize: 17
                iconName: "refresh"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: "transparent"
                hoverColor: Theme.glassHighest
                iconColor: Theme.subtext
                hoverIconColor: Theme.accent
                onClicked: taskManagerRoot.refresh()
            }

            Matus.MatusIconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                buttonSize: 32
                iconSize: 17
                iconName: "close"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: "transparent"
                hoverColor: Theme.glassHighest
                iconColor: Theme.subtext
                hoverIconColor: Theme.error
                onClicked: root.collapseToIdle()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            ColumnLayout {
                Layout.preferredWidth: 208
                Layout.maximumWidth: 208
                Layout.fillHeight: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    Layout.leftMargin: 6
                    spacing: 8
                    MaterialSymbol { text: "computer"; iconSize: 17; color: Theme.accent }
                    TLabel {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: taskManagerRoot.distroName + (taskManagerRoot.kernelVer ? "  ·  " + taskManagerRoot.kernelVer : "")
                        color: Theme.subtext
                        font.pixelSize: 12
                    }
                }

                Repeater {
                    model: taskManagerRoot.resources.length

                    delegate: Rectangle {
                        id: resourceCard
                        required property int index
                        readonly property var resource: taskManagerRoot.resources[index]
                        readonly property bool isExpanded: taskManagerRoot.expandedResourceIndex === index
                        readonly property color tone: resource.hot ? Theme.error : (resource.tone || Theme.accent)
                        readonly property var samples: resource.series || []
                        readonly property real ceiling: resource.ceiling || 100
                        readonly property int slotsCount: 24
                        readonly property int sampleIndex: chartHover.hovered
                            ? Math.min(samples.length - 1, Math.floor(chartHover.point.position.x / Math.max(1, chart.width) * slotsCount) - slotsCount + samples.length)
                            : -1

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: 1
                        radius: isExpanded ? 26 : 20
                        Behavior on radius { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
                        color: Qt.tint(Theme.glassLow, Qt.alpha(tone, isExpanded ? 0.24 : resourceCardHover.hovered ? 0.16 : 0.095))
                        border.width: isExpanded ? 1 : 0
                        border.color: Qt.alpha(tone, 0.65)
                        Accessible.role: Accessible.Button
                        Accessible.name: resource.name + " usage details"
                        Accessible.checkable: true
                        Accessible.checked: isExpanded
                        Accessible.onPressAction: taskManagerRoot.toggleResourceDetail(index)
                        HoverHandler { id: resourceCardHover }
                        Behavior on color { ColorAnimation { duration: 150 } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 5
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Item {
                                    Layout.preferredWidth: 39
                                    Layout.preferredHeight: 39
                                    Matus.MaterialShape {
                                        anchors.fill: parent
                                        color: resourceCard.tone
                                        shape: resourceCardHover.hovered || resourceCard.isExpanded
                                            ? Matus.MaterialShape.Shape.Circle
                                            : [Matus.MaterialShape.Shape.Cookie9Sided, Matus.MaterialShape.Shape.Cookie4Sided,
                                               Matus.MaterialShape.Shape.Cookie6Sided, Matus.MaterialShape.Shape.Clover8Leaf][resourceCard.index]
                                    }
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: resourceCard.resource.icon
                                        color: Theme.bg
                                        iconSize: 20
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    TLabel {
                                        text: resourceCard.resource.name
                                        color: resourceCard.tone
                                        font.pixelSize: 12
                                        weightAxis: 520
                                    }
                                    TLabel {
                                        Layout.fillWidth: true
                                        text: taskManagerRoot.snapshotReady ? resourceCard.resource.value : "—"
                                        font.pixelSize: 23
                                        fontSizeMode: Text.HorizontalFit
                                        minimumPixelSize: 14
                                        weightAxis: 600
                                        tabular: true
                                    }
                                }
                            }
                            TLabel {
                                Layout.fillWidth: true
                                text: chartHover.hovered && resourceCard.sampleIndex >= 0
                                    ? taskManagerRoot.chartValue(resourceCard.index, resourceCard.samples[resourceCard.sampleIndex])
                                        + "   ·   Peak " + taskManagerRoot.chartValue(resourceCard.index, Math.max(...resourceCard.samples))
                                    : resourceCard.resource.detail
                                color: chartHover.hovered ? resourceCard.tone : Theme.subtext
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            Item {
                                id: chart
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 20
                                clip: true
                                HoverHandler { id: chartHover }
                                // Right-align real samples, keeping unobserved intervals empty.
                                Repeater {
                                    model: resourceCard.slotsCount
                                    delegate: Rectangle {
                                        id: bar
                                        required property int index
                                        readonly property int sample: index + resourceCard.samples.length - resourceCard.slotsCount
                                        readonly property real pitch: chart.width / resourceCard.slotsCount
                                        readonly property bool hovered: sample >= 0 && sample === resourceCard.sampleIndex
                                        x: index * pitch + 1.2
                                        width: pitch - 2.4
                                        height: chart.height
                                        radius: width / 2
                                        color: Qt.alpha(resourceCard.tone, hovered ? 0.32 : 0.09)
                                        Rectangle {
                                            visible: bar.sample >= 0
                                            anchors.bottom: parent.bottom
                                            width: parent.width
                                            height: Math.max(1.5, Math.min(1, (resourceCard.samples[bar.sample] || 0) / resourceCard.ceiling) * bar.height)
                                            radius: width / 2
                                            color: bar.hovered ? Theme.text : resourceCard.tone
                                            Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                                        }
                                        Rectangle {
                                            visible: bar.sample >= 0 && !!resourceCard.resource.upload
                                            width: parent.width
                                            height: 2
                                            radius: 1
                                            y: (bar.height - height) * (1 - Math.min(1, (resourceCard.resource.upload?.[bar.sample] || 0) / resourceCard.ceiling))
                                            color: Theme.text
                                            Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: taskManagerRoot.toggleResourceDetail(resourceCard.index)
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.fillHeight: true
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: scopeButtons.implicitWidth + 8
                        Layout.preferredHeight: 40
                        radius: 20
                        color: Theme.glassCard

                        Rectangle {
                            readonly property Item target: tabRepeater.count > taskManagerRoot.activeTab ? tabRepeater.itemAt(taskManagerRoot.activeTab) : null
                            x: 4 + (target?.x ?? 0)
                            y: 4
                            width: target?.width ?? 92
                            height: 32
                            radius: 16
                            color: Theme.accent
                            Behavior on x { NumberAnimation { duration: 215; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: 215; easing.type: Easing.OutCubic } }
                        }
                        Row {
                            id: scopeButtons
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                id: tabRepeater
                                model: ["Apps", "Background", "All"]
                                delegate: ToolButton {
                                    id: scope
                                    required property int index
                                    required property string modelData
                                    readonly property bool selected: taskManagerRoot.activeTab === index
                                    width: index === 1 ? 128 : index === 0 ? 92 : 76
                                    height: 32
                                    text: modelData
                                    Accessible.selected: selected
                                    background: Rectangle {
                                        radius: 16
                                        color: scope.hovered && !scope.selected ? Qt.alpha(Theme.text, 0.08) : "transparent"
                                    }
                                    contentItem: Item {
                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        MaterialSymbol {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: ["apps", "layers", "list"][scope.index]
                                            iconSize: 16
                                            color: scope.selected ? Theme.onAccent : Theme.subtext
                                        }
                                        TLabel {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: scope.text
                                            weightAxis: 520
                                            color: scope.selected ? Theme.onAccent : Theme.text
                                        }
                                    }
                                }
                                onClicked: {
                                        taskManagerRoot.expandedResourceIndex = -1;
                                        if (selected) return;
                                        taskManagerRoot.activeTab = index;
                                        taskManagerRoot.applyFilterAndSort(true);
                                        processList.positionViewAtBeginning();
                                        taskManagerRoot.forceSearchFocus();
                                    }
                                }
                            }
                        }
                    }
                    TLabel {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignRight
                        Layout.rightMargin: 6
                        text: taskManagerRoot.statusMessage || (taskManagerRoot.displayCount + " shown · "
                            + taskManagerRoot.tasksTotalCount + " total")
                        color: taskManagerRoot.statusMessage ? Theme.accent : Theme.subtext
                        font.pixelSize: 12
                        Accessible.role: Accessible.StaticText
                    }

                }

                Rectangle {
                    id: table
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 20
                    color: Theme.glassLow
                    clip: true

                    ColumnLayout {
                        enabled: !resourceDetailDrawer.isOpen
                        visible: opacity > 0
                        opacity: resourceDetailDrawer.isOpen ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: 135 } }
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: taskManagerRoot.tableInset
                            Layout.rightMargin: taskManagerRoot.tableInset
                            Layout.preferredHeight: 34
                            spacing: taskManagerRoot.tableGap

                            SortHeader {
                                field: "name"
                                title: "Process"
                                Layout.fillWidth: true
                                alignLeft: true
                                leftPadding: taskManagerRoot.processNameInset
                            }
                            TLabel {
                                text: "PID"
                                Layout.preferredWidth: taskManagerRoot.pidWidth
                                horizontalAlignment: Text.AlignRight
                                color: Theme.subtext
                                font.pixelSize: 11
                            }
                            SortHeader {
                                field: "cpu"
                                title: "CPU"
                                Layout.preferredWidth: taskManagerRoot.cpuWidth
                            }
                            SortHeader {
                                field: "mem"
                                title: "Memory"
                                Layout.preferredWidth: taskManagerRoot.memoryWidth
                            }
                            Item { Layout.preferredWidth: taskManagerRoot.actionsWidth }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            Layout.leftMargin: taskManagerRoot.tableInset
                            Layout.rightMargin: taskManagerRoot.tableInset
                            color: Qt.alpha(Theme.text, 0.10)
                        }

                        ListView {
                            id: processList
                            NumberAnimation {
                                id: tabFade
                                target: processList
                                property: "opacity"
                                from: 0.35; to: 1
                                duration: 180
                                easing.type: Easing.OutCubic
                            }
                            move: Transition {
                                NumberAnimation { property: "y"; duration: 190; easing.type: Easing.OutCubic }
                            }
                            moveDisplaced: Transition {
                                NumberAnimation { property: "y"; duration: 190; easing.type: Easing.OutCubic }
                            }
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: displayProcessModel
                            currentIndex: -1
                            boundsBehavior: Flickable.StopAtBounds
                            reuseItems: false
                            pixelAligned: true
                            keyNavigationEnabled: false

                            HoverHandler { id: processHover }

                            ScrollBar.vertical: ScrollBar {
                                id: vbar
                                width: 5
                                policy: ScrollBar.AsNeeded
                            }

                            delegate: Column {
                                id: processGroup
                                required property var model
                                required property int index
                                readonly property var childrenForProcess: taskManagerRoot.childrenForRow(model.pid)
                                readonly property bool hasChildren: childrenForProcess.length > 0
                                readonly property bool expanded: hasChildren
                                    && !!taskManagerRoot.expandedPids[taskManagerRoot.groupKey(model.pid)]
                                readonly property bool detailExpanded: !!taskManagerRoot.expandedDetailPids[taskManagerRoot.groupKey(model.pid)]

                                width: ListView.view.width

                                ProcessLine {
                                    width: parent.width
                                    title: processGroup.model.display_name || processGroup.model.name
                                    subtitle: processGroup.model.title !== title && processGroup.model.title !== processGroup.model.name
                                        ? processGroup.model.title : ""
                                    glyph: processGroup.model.icon || "memory"
                                    appIcon: processGroup.model.icon_name || ""
                                    pid: processGroup.model.pid
                                    cpu: processGroup.model.cpu
                                    cpuRaw: processGroup.model.cpu_raw ?? cpu
                                    memory: processGroup.model.mem_mb || 0
                                    memoryPercent: processGroup.model.mem_percent || 0
                                    processUser: processGroup.model.user || ""
                                    groupCount: processGroup.hasChildren ? (processGroup.model.proc_count || (processGroup.childrenForProcess.length + 1)) : 1
                                    canExpand: processGroup.hasChildren
                                    expanded: processGroup.expanded
                                    detailExpanded: processGroup.detailExpanded
                                    selected: processGroup.ListView.isCurrentItem
                                    windowAddress: processGroup.model.address || ""
                                    canFocusWindow: !!processGroup.model.has_window
                                    onSelectedByUser: {
                                        if (processGroup.hasChildren) {
                                            taskManagerRoot.toggleExpand(processGroup.model.pid);
                                        } else {
                                            taskManagerRoot.toggleDetail(processGroup.model.pid);
                                        }
                                    }
                                    onInspectRequested: {
                                        taskManagerRoot.toggleDetail(processGroup.model.pid);
                                    }
                                }

                                ProcessDetailDrawer {
                                    open: processGroup.detailExpanded
                                    width: processGroup.width
                                    pid: processGroup.model.pid
                                    cmd: processGroup.model.cmd || processGroup.model.title || processGroup.model.name || ""
                                    user: processGroup.model.user || ""
                                    stateText: processGroup.model.state || "Running"
                                    threads: processGroup.model.threads || 1
                                    uptime: processGroup.model.uptime || ""
                                    workspace: processGroup.model.workspace || ""
                                    memoryMb: processGroup.model.mem_mb || 0
                                    pssMb: processGroup.model.pss_mb || processGroup.model.mem_mb || 0
                                    canFocusWindow: !!processGroup.model.has_window
                                    windowAddress: processGroup.model.address || ""
                                }

                                Item {
                                    id: childReveal
                                    width: processGroup.width
                                    height: processGroup.expanded ? childRows.implicitHeight : 0
                                    enabled: processGroup.expanded
                                    clip: true
                                    Behavior on height { NumberAnimation { duration: 235; easing.type: Easing.OutCubic } }
                                    Column {
                                        id: childRows
                                        width: parent.width
                                        Repeater {
                                            // A numeric model keeps delegates alive when readings refresh.
                                            model: processGroup.expanded || childReveal.height > 0 ? processGroup.childrenForProcess.length : 0

                                            delegate: Column {
                                                id: childWrapper
                                                readonly property var modelData: processGroup.childrenForProcess[index] ?? ({})
                                                required property int index
                                                readonly property bool childDetailOpen: !!taskManagerRoot.expandedDetailPids["child:" + modelData.pid]

                                                width: processGroup.width

                                                ProcessLine {
                                                    width: parent.width
                                                    nested: true
                                                    lastChild: childWrapper.index === processGroup.childrenForProcess.length - 1
                                                    title: childWrapper.modelData.title || childWrapper.modelData.name || "Subprocess"
                                                    subtitle: childWrapper.modelData.state ? (childWrapper.modelData.state + (childWrapper.modelData.threads ? " · " + childWrapper.modelData.threads + " thr" : "")) : ""
                                                    glyph: childWrapper.modelData.icon || "subdirectory_arrow_right"
                                                    pid: childWrapper.modelData.pid
                                                    cpu: childWrapper.modelData.cpu
                                                    cpuRaw: childWrapper.modelData.cpu_raw ?? cpu
                                                    memory: childWrapper.modelData.mem_mb || 0
                                                    memoryPercent: childWrapper.modelData.mem_percent ?? -1
                                                    processUser: childWrapper.modelData.user || ""
                                                    detailExpanded: childWrapper.childDetailOpen
                                                    onSelectedByUser: taskManagerRoot.toggleDetail("child:" + childWrapper.modelData.pid)
                                                    onInspectRequested: taskManagerRoot.toggleDetail("child:" + childWrapper.modelData.pid)
                                                }

                                                ProcessDetailDrawer {
                                                    open: childWrapper.childDetailOpen
                                                    width: parent.width
                                                    nested: true
                                                    pid: childWrapper.modelData.pid
                                                    cmd: childWrapper.modelData.cmd || childWrapper.modelData.name || ""
                                                    user: childWrapper.modelData.user || ""
                                                    stateText: childWrapper.modelData.state || "Running"
                                                    threads: childWrapper.modelData.threads || 1
                                                    uptime: childWrapper.modelData.uptime || ""
                                                    memoryMb: childWrapper.modelData.mem_mb || 0
                                                    pssMb: childWrapper.modelData.pss_mb || childWrapper.modelData.mem_mb || 0
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            TLabel {
                                anchors.centerIn: parent
                                visible: processList.count === 0
                                text: !taskManagerRoot.snapshotReady ? "Reading processes…"
                                    : taskManagerRoot.searchQuery.trim() ? "No matching processes" : "No processes in this view"
                                color: Theme.subtext
                            }
                        }
                    }

                    // Expanded performance details
                    Rectangle {
                        id: resourceDetailDrawer
                        readonly property int requested: taskManagerRoot.expandedResourceIndex
                        readonly property bool isOpen: requested >= 0 && requested < taskManagerRoot.resources.length
                        // Keep the last graph mounted until the closing animation finishes.
                        property int resIdx: -1
                        onRequestedChanged: if (requested >= 0) resIdx = requested
                        readonly property var activeRes: resIdx >= 0 && resIdx < taskManagerRoot.resources.length ? taskManagerRoot.resources[resIdx] : null
                        readonly property color activeTone: activeRes ? (activeRes.hot ? Theme.error : (activeRes.tone || Theme.accent)) : taskManagerRoot.colCpuMetric
                        readonly property var activeSeries: activeRes ? (activeRes.series || []) : []
                        readonly property real activeCeiling: activeRes ? (activeRes.ceiling || 100) : 100
                        readonly property string hardwareSubtitle: {
                            if (resIdx === 0) return taskManagerRoot.cpuModel;
                            if (resIdx === 1) return taskManagerRoot.memTotalGb.toFixed(1) + " GB System Memory";
                            if (resIdx === 2) return taskManagerRoot.gpuName + (taskManagerRoot.gpuDriver ? (" · Driver " + taskManagerRoot.gpuDriver) : "");
                            if (resIdx === 3) return (taskManagerRoot.netIface || "Network") + (taskManagerRoot.netIp ? (" · " + taskManagerRoot.netIp) : "") + " · Root Disk";
                            return "";
                        }
                        readonly property var specRows: {
                            if (resIdx === 0) return [
                                { k: "Utilization", v: Math.round(taskManagerRoot.cpuTotal) + "%" },
                                { k: "Clock speed", v: taskManagerRoot.cpuMhz > 0 ? (taskManagerRoot.cpuMhz / 1000).toFixed(2) + " GHz" : "—" },
                                { k: "Processes", v: String(taskManagerRoot.tasksTotalCount) },
                                { k: "Threads", v: String(taskManagerRoot.threadsTotal) },
                                { k: "Cores / Logical", v: taskManagerRoot.physicalCores + "C / " + taskManagerRoot.cpuCount + "T" },
                                { k: "Temp / Load", v: (taskManagerRoot.cpuTemp >= 0 ? Math.round(taskManagerRoot.cpuTemp) + " °C · " : "") + taskManagerRoot.load1 }
                            ];
                            if (resIdx === 1) return [
                                { k: "In use", v: taskManagerRoot.memUsedGb.toFixed(2) + " GB" },
                                { k: "Available", v: taskManagerRoot.memAvailableGb.toFixed(2) + " GB" },
                                { k: "Cached", v: taskManagerRoot.memCachedGb.toFixed(2) + " GB" },
                                { k: "Buffers", v: taskManagerRoot.memBuffersGb.toFixed(2) + " GB" },
                                { k: "Swap used", v: taskManagerRoot.swapTotalGb > 0 ? (taskManagerRoot.swapUsedGb.toFixed(1) + " / " + taskManagerRoot.swapTotalGb.toFixed(1) + " GB") : "None" },
                                { k: "Utilization", v: Math.round(taskManagerRoot.memPercent) + "%" }
                            ];
                            if (resIdx === 2) return [
                                { k: "Utilization", v: Math.round(taskManagerRoot.gpuUsage) + "%" },
                                { k: "Dedicated VRAM", v: taskManagerRoot.gpuVramTotalMb > 0 ? (taskManagerRoot.gpuVramUsedMb + " / " + taskManagerRoot.gpuVramTotalMb + " MB") : "Shared" },
                                { k: "Temperature", v: taskManagerRoot.gpuTemp >= 0 ? Math.round(taskManagerRoot.gpuTemp) + " °C" : "—" },
                                { k: "GPU clock", v: taskManagerRoot.gpuClockMhz > 0 ? taskManagerRoot.gpuClockMhz + " MHz" : "—" },
                                { k: "Power draw", v: taskManagerRoot.gpuPowerW >= 0 ? taskManagerRoot.gpuPowerW.toFixed(1) + " W" : "—" },
                                { k: "Driver", v: taskManagerRoot.gpuDriver || "DRM" }
                            ];
                            if (resIdx === 3) return [
                                { k: "Receive", v: taskManagerRoot.netRxStr },
                                { k: "Send", v: taskManagerRoot.netTxStr },
                                { k: "Session RX / TX", v: taskManagerRoot.netRxTotalMb.toFixed(0) + " / " + taskManagerRoot.netTxTotalMb.toFixed(0) + " MB" },
                                { k: "Disk read / write", v: taskManagerRoot.diskReadStr + " · " + taskManagerRoot.diskWriteStr },
                                { k: "Storage used", v: taskManagerRoot.diskUsedGb.toFixed(1) + " / " + taskManagerRoot.diskTotalGb.toFixed(0) + " GB" },
                                { k: "Free space", v: taskManagerRoot.diskFreeGb.toFixed(1) + " GB" }
                            ];
                            return [];
                        }

                        anchors.fill: parent
                        visible: opacity > 0
                        enabled: isOpen
                        opacity: isOpen ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 135 } }
                        color: "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 14

                            // Left pane: Title + Large Sparkline + Per-Core / Composition / VRAM / Disk Bar
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 55
                                Layout.fillHeight: true
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Item {
                                        Layout.preferredWidth: 26
                                        Layout.preferredHeight: 26

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: resourceDetailDrawer.activeRes ? resourceDetailDrawer.activeRes.icon : "memory"
                                            color: resourceDetailDrawer.activeTone
                                            iconSize: 21
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        TLabel {
                                            Layout.fillWidth: true
                                            text: (resourceDetailDrawer.activeRes ? resourceDetailDrawer.activeRes.name : "") + " Performance"
                                            font.pixelSize: 13
                                            weightAxis: 500
                                            elide: Text.ElideRight
                                        }
                                        TLabel {
                                            Layout.fillWidth: true
                                            text: resourceDetailDrawer.hardwareSubtitle
                                            color: Theme.subtext
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    TLabel {
                                        text: resourceDetailDrawer.activeRes ? resourceDetailDrawer.activeRes.value : ""
                                        color: resourceDetailDrawer.activeTone
                                        font.pixelSize: 18
                                        weightAxis: 500
                                        tabular: true
                                    }
                                }

                                // Expanded Utilization Chart
                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.minimumHeight: 68

                                    Item {
                                        id: detailChart
                                        anchors.left: parent.left
                                        anchors.right: detailAxis.left
                                        anchors.rightMargin: 8
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        clip: true

                                        Repeater {
                                            model: 5
                                            delegate: Rectangle {
                                                required property int index
                                                width: detailChart.width
                                                height: 1
                                                y: Math.round(2 + index * Math.max(0, detailChart.height - 4) / 4)
                                                color: Qt.alpha(Theme.text, index === 0 || index === 4 ? 0.14 : 0.08)
                                            }
                                        }

                                        Sparkline {
                                            anchors.fill: parent
                                            values: resourceDetailDrawer.activeSeries
                                            maximum: resourceDetailDrawer.activeCeiling
                                            strokeColor: resourceDetailDrawer.activeTone
                                            strokeWidth: 2.0
                                            fillOpacity: 0.28
                                            showPeakDot: true
                                        }

                                        Sparkline {
                                            anchors.fill: parent
                                            visible: !!(resourceDetailDrawer.activeRes && resourceDetailDrawer.activeRes.upload)
                                            values: (resourceDetailDrawer.activeRes && resourceDetailDrawer.activeRes.upload) || []
                                            maximum: resourceDetailDrawer.activeCeiling
                                            strokeColor: taskManagerRoot.colUpload
                                            strokeWidth: 1.5
                                            showPeakDot: false
                                            fillArea: false
                                        }
                                    }

                                    Item {
                                        id: detailAxis
                                        anchors.right: parent.right
                                        width: 54
                                        height: parent.height

                                        Repeater {
                                            model: 3
                                            delegate: TLabel {
                                                required property int index
                                                width: detailAxis.width
                                                y: Math.max(0, detailAxis.height - height) * index / 2
                                                horizontalAlignment: Text.AlignRight
                                                text: resourceDetailDrawer.resIdx >= 0
                                                    ? taskManagerRoot.chartValue(resourceDetailDrawer.resIdx, resourceDetailDrawer.activeCeiling * (1 - index / 2))
                                                    : ""
                                                color: Theme.subtext
                                                font.pixelSize: 10
                                                tabular: true
                                            }
                                        }
                                    }
                                }

                                // Bottom visual strip tailored per resource (Windows Task Manager style)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 36
                                    radius: 10
                                    color: Qt.alpha(Theme.bg, 0.45)
                                    border.width: 0

                                    // CPU: Per-core live mini bars
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 7
                                        spacing: 4
                                        visible: resourceDetailDrawer.resIdx === 0

                                        TLabel {
                                            text: "Cores"
                                            font.pixelSize: 10
                                            color: Theme.subtext
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 3

                                            Repeater {
                                                model: resourceDetailDrawer.resIdx === 0 && resourceDetailDrawer.visible ? taskManagerRoot.cpuPerCore : []
                                                delegate: Item {
                                                    id: coreBarItem
                                                    required property real modelData
                                                    required property int index
                                                    Layout.fillWidth: true
                                                    Layout.fillHeight: true

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 3
                                                        color: Qt.alpha(Theme.text, 0.08)

                                                        Rectangle {
                                                            anchors.left: parent.left
                                                            anchors.right: parent.right
                                                            anchors.bottom: parent.bottom
                                                            radius: 3
                                                            height: Math.max(2, Math.round(parent.height * Math.max(0, Math.min(1, coreBarItem.modelData / 100))))
                                                            color: coreBarItem.modelData >= 80 ? Theme.error : resourceDetailDrawer.activeTone
                                                            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Memory / GPU / Disk segmented bar
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        anchors.topMargin: 5
                                        anchors.bottomMargin: 5
                                        spacing: 4
                                        visible: resourceDetailDrawer.resIdx > 0

                                        RowLayout {
                                            Layout.fillWidth: true
                                            TLabel {
                                                Layout.fillWidth: true
                                                font.pixelSize: 10
                                                color: Theme.subtext
                                                text: resourceDetailDrawer.resIdx === 1
                                                    ? ("In use " + taskManagerRoot.memUsedGb.toFixed(1) + " GB · Cached " + taskManagerRoot.memCachedGb.toFixed(1) + " GB · Avail " + taskManagerRoot.memAvailableGb.toFixed(1) + " GB")
                                                    : resourceDetailDrawer.resIdx === 2
                                                        ? (taskManagerRoot.gpuVramTotalMb > 0 ? ("VRAM " + taskManagerRoot.gpuVramUsedMb + " / " + taskManagerRoot.gpuVramTotalMb + " MB") : "GPU Compute Activity")
                                                        : ("Root / Disk · " + taskManagerRoot.diskUsedGb.toFixed(1) + " / " + taskManagerRoot.diskTotalGb.toFixed(0) + " GB (" + Math.round(taskManagerRoot.diskPercent) + "%)")
                                                elide: Text.ElideRight
                                            }
                                            TLabel {
                                                font.pixelSize: 10
                                                tabular: true
                                                color: resourceDetailDrawer.activeTone
                                                text: resourceDetailDrawer.resIdx === 1
                                                    ? Math.round(taskManagerRoot.memPercent) + "%"
                                                    : resourceDetailDrawer.resIdx === 2
                                                        ? (taskManagerRoot.gpuVramTotalMb > 0 ? Math.round(taskManagerRoot.gpuVramUsedMb / taskManagerRoot.gpuVramTotalMb * 100) + "%" : Math.round(taskManagerRoot.gpuUsage) + "%")
                                                        : ("R " + taskManagerRoot.diskReadStr + " · W " + taskManagerRoot.diskWriteStr)
                                            }
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 6
                                            radius: 3
                                            color: Qt.alpha(Theme.text, 0.10)
                                            clip: true

                                            Row {
                                                anchors.fill: parent
                                                Rectangle {
                                                    height: parent.height
                                                    width: {
                                                        if (resourceDetailDrawer.resIdx === 1) {
                                                            return parent.width * Math.max(0, Math.min(1, taskManagerRoot.memPercent / 100));
                                                        }
                                                        if (resourceDetailDrawer.resIdx === 2) {
                                                            const vr = taskManagerRoot.gpuVramTotalMb > 0 ? (taskManagerRoot.gpuVramUsedMb / taskManagerRoot.gpuVramTotalMb) : (taskManagerRoot.gpuUsage / 100);
                                                            return parent.width * Math.max(0, Math.min(1, vr));
                                                        }
                                                        return parent.width * Math.max(0, Math.min(1, taskManagerRoot.diskPercent / 100));
                                                    }
                                                    color: resourceDetailDrawer.activeTone
                                                }
                                                Rectangle {
                                                    visible: resourceDetailDrawer.resIdx === 1
                                                    height: parent.height
                                                    width: {
                                                        const tot = Math.max(0.1, taskManagerRoot.memTotalGb);
                                                        const frac = Math.max(0, Math.min(1 - (taskManagerRoot.memPercent / 100), taskManagerRoot.memCachedGb / tot));
                                                        return parent.width * frac;
                                                    }
                                                    color: Qt.alpha(resourceDetailDrawer.activeTone, 0.35)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Vertical subtle divider
                            Rectangle {
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                color: Qt.alpha(Theme.text, 0.08)
                            }

                            // Right pane: Hardware details and process shortcuts
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 45
                                Layout.maximumHeight: 490
                                Layout.fillHeight: true
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true

                                    TLabel {
                                        Layout.fillWidth: true
                                        text: "Hardware details"
                                        font.pixelSize: 15
                                        weightAxis: 500
                                        color: Theme.subtext
                                    }

                                    Matus.MatusIconButton {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        buttonSize: 32
                                        iconSize: 15
                                        iconName: "close"
                                        restShape: Matus.MaterialShape.Shape.Circle
                                        morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                                        engage: Matus.MatusIconButton.Engage.Leap
                                        bgColor: Theme.glassCard
                                        hoverColor: Theme.glassHighest
                                        iconColor: Theme.subtext
                                        hoverIconColor: resourceDetailDrawer.activeTone
                                        onClicked: taskManagerRoot.expandedResourceIndex = -1
                                    }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    rowSpacing: 14
                                    columnSpacing: 10
                                    uniformCellWidths: true

                                    Repeater {
                                        model: resourceDetailDrawer.specRows
                                        delegate: ColumnLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 1

                                            TLabel {
                                                Layout.fillWidth: true
                                                text: modelData.k
                                                font.pixelSize: 12
                                                color: Theme.subtext
                                                elide: Text.ElideRight
                                            }
                                            TLabel {
                                                Layout.fillWidth: true
                                                text: modelData.v
                                                font.pixelSize: 16
                                                fontSizeMode: Text.HorizontalFit
                                                minimumPixelSize: 11
                                                weightAxis: 550
                                                tabular: true
                                                color: Theme.text
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                // Top Consumers strip (clickable to jump to process below)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    TLabel {
                                        text: resourceDetailDrawer.resIdx === 1 ? "Top memory consumers" : "Top CPU consumers"
                                        font.pixelSize: 12
                                        color: Theme.subtext
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Repeater {
                                            model: resourceDetailDrawer.isOpen ? taskManagerRoot.topConsumers(resourceDetailDrawer.resIdx === 1 ? "mem" : "cpu", 5) : []
                                            delegate: Rectangle {
                                                id: topChip
                                                required property var modelData
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 32
                                                radius: 8
                                                color: topChipMouse.containsMouse
                                                    ? Theme.glassHighest
                                                    : Theme.glassCard
                                                Behavior on color { ColorAnimation { duration: 110 } }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 5

                                                    TLabel {
                                                        Layout.fillWidth: true
                                                        text: topChip.modelData.display_name || topChip.modelData.name
                                                        font.pixelSize: 12
                                                        weightAxis: 500
                                                        elide: Text.ElideRight
                                                    }

                                                    TLabel {
                                                        font.pixelSize: 12
                                                        tabular: true
                                                        color: resourceDetailDrawer.activeTone
                                                        Layout.minimumWidth: implicitWidth
                                                        text: resourceDetailDrawer.resIdx === 1
                                                            ? taskManagerRoot.memoryText(topChip.modelData.mem_mb || 0)
                                                            : taskManagerRoot.formatCpu(topChip.modelData.cpu, topChip.modelData.cpu_raw)
                                                    }
                                                }

                                                MouseArea {
                                                    id: topChipMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: taskManagerRoot.jumpToProcess(topChip.modelData.pid)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component SortHeader: ToolButton {
        id: header
        required property string field
        required property string title
        property bool alignLeft: false
        readonly property bool sorted: taskManagerRoot.sortField === field
        Layout.preferredHeight: 32
        padding: 0
        hoverEnabled: true
        Accessible.name: sorted ? title + (taskManagerRoot.sortAsc ? ", ascending" : ", descending") : "Sort by " + title
        onClicked: taskManagerRoot.sortBy(field)

        background: Rectangle {
            radius: 6
            color: header.hovered || header.visualFocus ? Qt.alpha(Theme.text, 0.07) : "transparent"
        }

        contentItem: TLabel {
            text: header.title + (header.sorted ? (taskManagerRoot.sortAsc ? "  ↑" : "  ↓") : "")
            horizontalAlignment: header.alignLeft ? Text.AlignLeft : Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 11
            weightAxis: 480
            color: header.sorted ? Theme.accent : Theme.subtext
        }
    }

    component ProcessDetailDrawer: Item {
        id: drawer
        required property int pid
        property string cmd: ""
        property string user: ""
        property string stateText: "Running"
        property int threads: 1
        property string uptime: ""
        property string workspace: ""
        property real memoryMb: 0
        property real pssMb: 0
        property bool canFocusWindow: false
        property string windowAddress: ""
        property bool nested: false

        required property bool open
        height: open ? drawerCard.implicitHeight + 8 : 0
        visible: height > 0
        enabled: open
        clip: true
        Behavior on height { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }

        // Do not build a hidden six-field inspector and four actions for every
        // process row. Keep it alive until the closing animation finishes.
        Loader {
            id: drawerCard
            active: drawer.open || drawer.height > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: taskManagerRoot.tableInset + (drawer.nested ? 42 : 32)
            anchors.rightMargin: taskManagerRoot.tableInset
            y: 4
            sourceComponent: ColumnLayout {
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Repeater {
                        model: ["State", "Threads", "RSS", "User", "Elapsed", "Workspace"]
                        delegate: Column {
                            required property int index
                            required property string modelData
                            readonly property string reading: [drawer.stateText, String(drawer.threads),
                                taskManagerRoot.memoryText(drawer.memoryMb), drawer.user, drawer.uptime, drawer.workspace][index]
                            visible: reading !== ""
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: 3
                            TLabel { text: parent.modelData; color: Theme.subtext; font.pixelSize: 11 }
                            TLabel {
                                width: parent.width
                                text: parent.reading
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                weightAxis: 550
                                tabular: true
                            }
                        }
                    }
                }
                TLabel {
                    Layout.fillWidth: true
                    text: drawer.cmd || ("PID " + drawer.pid)
                    textFormat: Text.PlainText
                    font.pixelSize: 11
                    color: Theme.subtext
                    elide: Text.ElideMiddle
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["Focus", "Copy PID", "End task", "Force quit"]
                        delegate: Button {
                            id: actionButton
                            required property int index
                            required property string modelData
                            visible: index !== 0 || drawer.canFocusWindow
                            enabled: index < 2 || !taskKiller.running
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 32
                            text: modelData
                            background: Rectangle {
                                radius: 16
                                color: actionButton.index === 0 ? Theme.text
                                    : actionButton.index === 3 ? Qt.alpha(Theme.error, 0.14) : Theme.glassHighest
                                opacity: actionButton.down ? 0.58 : actionButton.hovered ? 1 : 0.84
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                            }
                            contentItem: TLabel {
                                text: actionButton.text
                                weightAxis: 540
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                color: actionButton.index === 0 ? Theme.bg : actionButton.index >= 2 ? Theme.error : Theme.text
                            }
                            onClicked: {
                                if (index === 0) taskManagerRoot.focusWindow(drawer.windowAddress, drawer.pid);
                                else if (index === 1) taskManagerRoot.copyPidToClipboard(drawer.pid);
                                else taskManagerRoot.killProcess(drawer.pid, index === 3);
                            }
                        }
                    }
                }
            }
        }
    }

    component ProcessLine: Rectangle {
        id: line
        required property string title
        required property string glyph
        required property int pid
        required property real cpu
        required property real cpuRaw
        required property real memory
        property string subtitle: ""
        property string appIcon: ""
        property string windowAddress: ""
        property string processUser: ""
        property real memoryPercent: -1
        property int groupCount: 1
        property bool canFocusWindow: false
        property bool canExpand: false
        property bool expanded: false
        property bool detailExpanded: false
        property bool nested: false
        property bool lastChild: false
        property bool selected: false
        readonly property int childIndent: 28
        readonly property bool showActions: selected || lineHover.hovered || detailExpanded
        signal selectedByUser()
        signal inspectRequested()

        height: nested ? 37 : 48
        radius: nested ? 0 : 15
        color: selected || detailExpanded ? Qt.alpha(Theme.accent, 0.12)
            : lineHover.hovered ? Qt.alpha(Theme.text, 0.065)
            : nested ? Qt.alpha(Theme.bg, 0.36)
            : expanded ? Qt.alpha(Theme.text, 0.035) : "transparent"
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        HoverHandler { id: lineHover }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: line.selectedByUser()
            onDoubleClicked: {
                if (line.canFocusWindow) taskManagerRoot.focusWindow(line.windowAddress, line.pid);
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: taskManagerRoot.tableInset
            anchors.rightMargin: taskManagerRoot.tableInset
            spacing: taskManagerRoot.tableGap

            RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 6

                Item {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    IconAction {
                        anchors.centerIn: parent
                        visible: line.canExpand
                        glyph: "chevron_right"
                        rotation: line.expanded ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        hint: line.expanded ? "Collapse group" : "Expand group"
                        onTriggered: line.selectedByUser()
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: !line.canExpand && !line.nested
                        text: line.detailExpanded ? "expand_more" : "chevron_right"
                        iconSize: 15
                        color: line.detailExpanded ? Theme.accent : Theme.subtext
                        opacity: line.detailExpanded || lineHover.hovered ? 0.9 : 0.25
                    }
                }

                Item {
                    visible: line.nested
                    Layout.preferredWidth: line.childIndent - 6
                    Layout.fillHeight: true

                    Rectangle {
                        x: 2
                        width: 1
                        height: line.lastChild ? parent.height / 2 : parent.height
                        color: Qt.alpha(Theme.accent, 0.33)
                    }

                    Rectangle {
                        x: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 1
                        color: Qt.alpha(Theme.accent, 0.33)
                    }
                }

                IrisIcon {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    icon: line.appIcon || line.glyph
                    isApp: line.appIcon !== ""
                    iconSize: line.nested ? 18 : 26
                    color: Theme.subtext
                    fallbackSymbol: line.glyph
                }

                ColumnLayout {
                    id: titleCol
                    Layout.fillWidth: true
                    spacing: 1

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: Math.max(titleLbl.implicitHeight, countBadge.visible ? countBadge.height : 0)

                        TLabel {
                            id: titleLbl
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, Math.max(0, parent.width - (countBadge.visible ? countBadge.width + 6 : 0)))
                            text: line.title
                            textFormat: Text.PlainText
                            color: line.selected || line.detailExpanded ? Theme.accent : Theme.text
                            weightAxis: line.nested ? 430 : 550
                            font.pixelSize: line.nested ? 12 : 14
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            id: countBadge
                            visible: line.groupCount > 1
                            anchors.left: titleLbl.right
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: badgeLbl.implicitWidth + 10
                            height: 16
                            radius: 8
                            color: line.expanded ? Qt.alpha(Theme.accent, 0.22) : Qt.alpha(Theme.text, 0.08)
                            Behavior on color { ColorAnimation { duration: 160 } }

                            TLabel {
                                id: badgeLbl
                                anchors.centerIn: parent
                                text: String(line.groupCount)
                                font.pixelSize: 10
                                weightAxis: 500
                                tabular: true
                                color: line.expanded ? Theme.accent : Theme.subtext
                            }
                        }
                    }

                    TLabel {
                        Layout.fillWidth: true
                        visible: line.subtitle !== ""
                        text: line.subtitle
                        textFormat: Text.PlainText
                        color: Qt.alpha(Theme.subtext, 0.80)
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            ValueCell {
                text: String(line.pid)
                cellWidth: taskManagerRoot.pidWidth
                textColor: Theme.subtext
            }
            ValueCell {
                text: taskManagerRoot.formatCpu(line.cpu, line.cpuRaw)
                cellWidth: taskManagerRoot.cpuWidth
                textColor: line.cpu >= 75 ? Theme.error : (line.cpu > 0 ? Theme.text : Theme.subtext)
                fraction: line.nested ? -1 : line.cpu / 100
            }
            ValueCell {
                text: taskManagerRoot.memoryText(line.memory)
                cellWidth: taskManagerRoot.memoryWidth
                textColor: Theme.text
                fraction: line.memoryPercent < 0 ? -1 : line.memoryPercent / 100
            }

            RowLayout {
                Layout.preferredWidth: taskManagerRoot.actionsWidth
                spacing: 2

                IconAction {
                    width: 28
                    height: 28
                    glyph: "info"
                    hint: line.detailExpanded ? "Hide process details" : "Inspect process details"
                    opacity: line.showActions ? 1 : 0
                    enabled: line.showActions
                    Behavior on opacity { NumberAnimation { duration: 130 } }
                    onTriggered: line.inspectRequested()
                }

                IconAction {
                    width: 28
                    height: 28
                    glyph: "open_in_new"
                    hint: "Focus window"
                    opacity: line.canFocusWindow && line.showActions ? 1 : 0
                    enabled: line.canFocusWindow && line.showActions
                    Accessible.ignored: !enabled
                    onTriggered: taskManagerRoot.focusWindow(line.windowAddress, line.pid)
                }

                IconAction {
                    width: 28
                    height: 28
                    glyph: "stop_circle"
                    hint: "End process · Right-click to force quit"
                    destructive: true
                    opacity: line.showActions ? (enabled ? 1 : 0.35) : 0
                    enabled: line.showActions && !taskKiller.running
                    Accessible.ignored: !line.showActions
                    onTriggered: force => taskManagerRoot.killProcess(line.pid, force)
                }
            }
        }
    }

    component ValueCell: Item {
        id: cell
        required property string text
        required property int cellWidth
        property color textColor: Theme.text
        property real fraction: -1

        Layout.preferredWidth: cellWidth
        Layout.fillHeight: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 9
            y: Math.round(parent.height / 2 + 10)
            height: 3
            radius: 1.5
            visible: cell.fraction >= 0
            color: Qt.alpha(Theme.text, 0.09)
            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, cell.fraction))
                height: parent.height
                radius: 1.5
                color: cell.cellWidth === taskManagerRoot.cpuWidth ? taskManagerRoot.colCpuMetric : taskManagerRoot.colMemory
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            }
        }
        TLabel {
            anchors.right: parent.right
            anchors.rightMargin: cell.cellWidth === taskManagerRoot.pidWidth ? 0 : 11
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: cell.fraction >= 0 ? -3 : 0
            text: cell.text
            color: cell.textColor
            font.pixelSize: 12
            weightAxis: 500
            tabular: true
        }
    }

    component IconAction: Rectangle {
        Behavior on opacity { NumberAnimation { duration: 135 } }
        id: action
        required property string glyph
        required property string hint
        property bool destructive: false
        signal triggered(bool force)

        width: 32
        height: 32
        implicitWidth: width
        implicitHeight: height
        radius: ButtonShape.radius(height, pointer.containsPress, false)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        opacity: enabled ? 1 : 0.35
        color: Qt.alpha(destructive ? Theme.error : Theme.text, ButtonShape.state(pointer.containsPress, pointer.containsMouse))
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        Accessible.role: Accessible.Button
        Accessible.name: hint
        Accessible.onPressAction: action.triggered(false)

        MaterialSymbol {
            anchors.centerIn: parent
            scale: pointer.pressed ? 0.9 : pointer.containsMouse ? 1.12 : 1
            Behavior on scale { NumberAnimation { duration: 105 } }
            text: action.glyph
            iconSize: 17
            color: pointer.containsMouse
                ? (action.destructive ? Theme.error : Theme.accent) : Theme.subtext
        }

        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: action.destructive ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
            onClicked: event => action.triggered(action.destructive
                && (event.button === Qt.RightButton || (event.modifiers & Qt.ShiftModifier) !== 0))
        }
    }
}
