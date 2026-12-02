pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"
import "matusnip" as Matus

FocusScope {
    id: taskManagerRoot
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    Keys.onEscapePressed: (event) => {
        root.collapseToIdle();
        event.accepted = true;
    }

    component TLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: taskManagerRoot.colText
    }

    readonly property color colText: Theme.text
    readonly property color colSubtext: Theme.subtext
    readonly property int tableInset: 14
    readonly property int tableGap: 10
    readonly property int pidWidth: 76
    readonly property int cpuWidth: 88
    readonly property int memoryWidth: 100
    readonly property int actionsWidth: 72
    readonly property int processNameInset: 65

    // System Metrics & State
    property real cpuTotal: 0.0
    property int cpuCount: 1
    property real cpuMhz: 0
    property real cpuTemp: -1
    property string cpuModel: "Processor"
    property string load1: "0.00"
    property string load5: "0.00"
    property string load15: "0.00"
    property real memUsedGb: 0.0
    property real memTotalGb: 0.0
    property real memPercent: 0.0
    property real swapUsedGb: 0.0
    property real swapTotalGb: 0.0
    property real swapPercent: 0.0
    property real diskUsedGb: 0.0
    property real diskTotalGb: 0.0
    property real diskFreeGb: 0.0
    property real diskPercent: 0.0
    property string gpuName: "Graphics"
    property real gpuUsage: 0.0
    property real gpuTemp: -1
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
        var a = (arr && arr.length > 0) ? arr.slice() : [sample];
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

    // Accordion expand/collapse state tracking
    property var expandedPids: ({})
    property var appsChildrenByPid: ({})

    function toggleExpand(pid) {
        var copy = Object.assign({}, expandedPids);
        if (copy[pid]) {
            delete copy[pid];
        } else {
            copy[pid] = true;
        }
        expandedPids = copy;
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
        if (!address && !pid) return;
        var rawAddr = address ? address.trim() : pid.toString();
        var formattedAddr = rawAddr.startsWith("0x") ? rawAddr : ("0x" + rawAddr);

        root.collapseToIdle();

        if (typeof Hyprland !== "undefined") {
            try {
                Hyprland.dispatch(`focuswindow address:${formattedAddr}`);
            } catch(e) {}
        }

        focusDelayTimer.targetAddress = formattedAddr;
        focusDelayTimer.restart();
    }

    Timer {
        id: focusDelayTimer
        interval: 35
        repeat: false
        property string targetAddress: ""
        onTriggered: {
            windowFocuser.command = [
                "python3",
                NotchConfig.scriptsDir + "/task_manager.py",
                "focus",
                targetAddress
            ];
            windowFocuser.running = true;
        }
    }

    property int lastRenderedTab: -1
    property string lastSearchQuery: ""
    property string lastSortField: ""
    property bool lastSortAsc: false

    function restoreSelection(pid, fallback) {
        for (let index = 0; index < displayProcessModel.count; index++) {
            if (displayProcessModel.get(index).pid === pid) {
                processList.currentIndex = index;
                return;
            }
        }
        processList.currentIndex = Math.min(fallback, displayProcessModel.count - 1);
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
            displayProcessModel.clear();
            for (var j = 0; j < filteredList.length; j++) {
                displayProcessModel.append(filteredList[j]);
            }
            restoreSelection(tabChanged ? -1 : selected, 0);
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
                if (curItem.proc_count !== updatedData.proc_count) displayProcessModel.setProperty(u, "proc_count", updatedData.proc_count);
                if (curItem.workspace !== updatedData.workspace) displayProcessModel.setProperty(u, "workspace", updatedData.workspace);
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
            // Re-order displayProcessModel to match filteredList order using model.move()
            for (var target = 0; target < filteredList.length; target++) {
                var targetPid = filteredList[target].pid;
                var currentPos = -1;
                for (var scan = target; scan < displayProcessModel.count; scan++) {
                    if (displayProcessModel.get(scan).pid === targetPid) {
                        currentPos = scan;
                        break;
                    }
                }
                if (currentPos !== -1 && currentPos !== target) {
                    displayProcessModel.move(currentPos, target, 1);
                }
            }
        }
        restoreSelection(selected, searchChanged ? 0 : Math.max(0, selectedIndex));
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
                        taskManagerRoot.cpuMhz = data.cpu_mhz || 0;
                        taskManagerRoot.cpuTemp = (data.cpu_temp !== undefined) ? data.cpu_temp : -1;
                        taskManagerRoot.cpuModel = data.cpu_model || "Processor";
                        taskManagerRoot.load1 = data.load_1 || "0.00";
                        taskManagerRoot.load5 = data.load_5 || "0.00";
                        taskManagerRoot.load15 = data.load_15 || "0.00";
                        taskManagerRoot.memUsedGb = data.mem_used_gb || 0;
                        taskManagerRoot.memTotalGb = data.mem_total_gb || 1;
                        taskManagerRoot.memPercent = data.mem_percent || 0;
                        taskManagerRoot.swapUsedGb = data.swap_used_gb || 0;
                        taskManagerRoot.swapTotalGb = data.swap_total_gb || 0;
                        taskManagerRoot.swapPercent = data.swap_percent || 0;
                        taskManagerRoot.diskUsedGb = data.disk_used_gb || 0;
                        taskManagerRoot.diskTotalGb = data.disk_total_gb || 1;
                        taskManagerRoot.diskFreeGb = data.disk_free_gb || 0;
                        taskManagerRoot.diskPercent = data.disk_percent || 0;
                        taskManagerRoot.gpuName = data.gpu_name || "Graphics";
                        taskManagerRoot.gpuUsage = data.gpu_usage || 0;
                        taskManagerRoot.gpuTemp = (data.gpu_temp !== undefined) ? data.gpu_temp : -1;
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

                        // Populate children map for instant reactive accordion access
                        var chMap = {};
                        for (var k = 0; k < (data.apps || []).length; k++) {
                            var appObj = data.apps[k];
                            chMap[appObj.pid] = appObj.children || [];
                        }
                        taskManagerRoot.appsChildrenByPid = chMap;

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
            name: "Processor", tone: Theme.accent, level: cpuTotal / 100, icon: "memory", shape: Matus.MaterialShape.Shape.Cookie9Sided,
            value: Math.round(cpuTotal) + "%", compact: Math.round(cpuTotal) + "%",
            detail: [cpuCount + " threads", cpuTemp >= 0 ? Math.round(cpuTemp) + " °C" : "",
                cpuMhz > 0 ? (cpuMhz / 1000).toFixed(1) + " GHz" : ""].filter(Boolean).join(" · "),
            hint: cpuModel + "\nLoad " + load1 + " / " + load5 + " / " + load15,
            series: cpuHistory, ceiling: 100, hot: cpuTotal >= 90
        },
        {
            name: "Memory", tone: Theme.m3.tertiary || Theme.accent, level: memPercent / 100, icon: "storage", shape: Matus.MaterialShape.Shape.Cookie4Sided,
            value: memUsedGb.toFixed(1) + " GB", compact: Math.round(memPercent) + "%",
            detail: "of " + memTotalGb.toFixed(1) + " GB · " + Math.round(memPercent) + "%",
            hint: swapTotalGb > 0 ? "Swap " + swapUsedGb.toFixed(1) + " / " + swapTotalGb.toFixed(1) + " GB" : "No swap configured",
            series: memHistory, ceiling: 100, hot: memPercent >= 90
        },
        {
            name: "Graphics", tone: "#b8a6ed", level: gpuUsage / 100, icon: "developer_board", shape: Matus.MaterialShape.Shape.Cookie6Sided,
            value: Math.round(gpuUsage) + "%", compact: Math.round(gpuUsage) + "%",
            detail: gpuTemp >= 0 ? Math.round(gpuTemp) + " °C" : "",
            hint: gpuName, series: gpuHistory, ceiling: 100, hot: gpuUsage >= 90
        },
        {
            name: "Network", tone: "#8fc6ec", level: netRxRate / networkScale, icon: "swap_vert", shape: Matus.MaterialShape.Shape.Clover4Leaf,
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

            IconAction {
                glyph: "arrow_back"
                hint: "Back to Control Center"
                onTriggered: root.switchMode("utility", true)
            }

            TLabel {
                Layout.fillWidth: true
                text: "Task Manager"
                font.pixelSize: 19
                weightAxis: 500
            }

            TLabel {
                text: taskManagerRoot.uptimeStr ? "Up " + taskManagerRoot.uptimeStr : ""
                color: taskManagerRoot.colSubtext
                font.pixelSize: 11
            }

            IconAction {
                glyph: "refresh"
                hint: "Refresh process list"
                onTriggered: taskManagerRoot.refresh()
            }

            IconAction {
                glyph: "close"
                hint: "Close Task Manager"
                onTriggered: root.collapseToIdle()
            }
        }

        GridLayout {
            id: resourceGrid
            Layout.fillWidth: true
            Layout.minimumHeight: 156
            Layout.preferredHeight: 156
            Layout.maximumHeight: 156
            columns: 4
            rows: 1
            rowSpacing: 8
            columnSpacing: 8
            uniformCellWidths: true
            uniformCellHeights: true

            Repeater {
                model: taskManagerRoot.resources.length

                delegate: Rectangle {
                    id: resourceCard
                    required property int index
                    readonly property var resource: taskManagerRoot.resources[index]
                    readonly property color tone: resource.hot ? Theme.error : Theme.accent
                    readonly property var samples: resource.series || []
                    readonly property real ceiling: resource.ceiling || 100
                    readonly property int sampleIndex: samples.length > 1
                        ? Math.max(0, Math.min(samples.length - 1,
                            Math.round(chartHover.point.position.x / Math.max(1, chart.width) * (samples.length - 1))))
                        : -1

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 156
                    Layout.preferredHeight: 156
                    radius: 14
                    color: resourceCardHover.hovered ? Theme.surfaceHighest : Theme.surfaceHigh
                    border.width: 1
                    border.color: Qt.alpha(Theme.text, 0.075)
                    Accessible.name: resource.name + " usage history"
                    ToolTip.text: resource.hint
                    ToolTip.visible: resourceCardHover.hovered && taskManagerRoot.snapshotReady
                    ToolTip.delay: 450
                    HoverHandler { id: resourceCardHover }
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7

                            Item {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24

                                Matus.MaterialShape {
                                    anchors.fill: parent
                                    shape: resourceCard.resource.shape
                                    color: Qt.alpha(resourceCard.tone, 0.15)
                                }

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: resourceCard.resource.icon
                                    color: resourceCard.tone
                                    iconSize: 14
                                }
                            }

                            TLabel {
                                Layout.fillWidth: true
                                text: resourceCard.resource.name
                                color: Theme.text
                                font.pixelSize: 12
                                weightAxis: 480
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            TLabel {
                                Layout.fillWidth: true
                                text: taskManagerRoot.snapshotReady ? resourceCard.resource.value : "—"
                                font.pixelSize: 19
                                weightAxis: 500
                                tabular: true
                                elide: Text.ElideRight
                            }

                        }

                        TLabel {
                            Layout.fillWidth: true
                            text: resourceCard.resource.detail || " "
                            color: Theme.subtext
                            font.pixelSize: 10
                            tabular: true
                            elide: Text.ElideRight
                        }

                        Item {
                            id: resourcePlot
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 42
                            readonly property int samplePosition: resourceCard.sampleIndex

                            Item {
                                id: chart
                                anchors.left: parent.left
                                anchors.right: axis.left
                                anchors.rightMargin: 6
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                clip: true

                                Repeater {
                                    model: 3
                                    delegate: Rectangle {
                                        required property int index
                                        width: chart.width
                                        height: 1
                                        y: Math.round(2 + index * Math.max(0, chart.height - 4) / 2)
                                        color: Qt.alpha(Theme.text, 0.11)
                                    }
                                }

                                Sparkline {
                                    anchors.fill: parent
                                    values: resourceCard.samples
                                    maximum: resourceCard.ceiling
                                    strokeColor: resourceCard.tone
                                    strokeWidth: 1.8
                                    fillOpacity: 0.27
                                    showPeakDot: false
                                }

                                Sparkline {
                                    anchors.fill: parent
                                    visible: !!resourceCard.resource.upload
                                    values: resourceCard.resource.upload || []
                                    maximum: resourceCard.ceiling
                                    strokeColor: Theme.subtext
                                    strokeWidth: 1.3
                                    showPeakDot: false
                                    fillArea: false
                                }

                                HoverHandler { id: chartHover }

                                Rectangle {
                                    visible: chartHover.hovered && resourceCard.sampleIndex >= 0
                                    width: 1
                                    height: parent.height
                                    x: width / 2 + (parent.width - width)
                                        * Math.max(0, resourceCard.sampleIndex)
                                        / Math.max(1, resourceCard.samples.length - 1)
                                    color: Qt.alpha(resourceCard.tone, 0.55)
                                }
                            }

                            Item {
                                id: axis
                                anchors.right: parent.right
                                width: 52
                                height: parent.height

                                Repeater {
                                    model: 3
                                    delegate: TLabel {
                                        required property int index
                                        width: axis.width
                                        y: Math.max(0, axis.height - height) * index / 2
                                        horizontalAlignment: Text.AlignRight
                                        text: taskManagerRoot.chartValue(resourceCard.index,
                                            resourceCard.ceiling * (1 - index / 2))
                                        color: Theme.subtext
                                        font.pixelSize: 9
                                        tabular: true
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            TLabel {
                                Layout.fillWidth: true
                                text: resourceCard.samples.length < 2 ? "Collecting…"
                                    : chartHover.hovered && resourceCard.sampleIndex >= 0
                                        ? taskManagerRoot.chartValue(resourceCard.index,
                                            resourceCard.samples[resourceCard.sampleIndex])
                                        : resourceCard.samples.length + " samples"
                                color: Theme.subtext
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }

                            TLabel {
                                visible: resourceCard.samples.length > 1
                                text: "Peak " + taskManagerRoot.chartValue(resourceCard.index,
                                    Math.max(0, ...resourceCard.samples))
                                color: resourceCard.tone
                                font.pixelSize: 9
                                tabular: true
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: scopeButtons.implicitWidth + 8
                Layout.preferredHeight: 40
                radius: 11
                color: Theme.surfaceHigh

                Row {
                    id: scopeButtons
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: ["Apps", "Background", "All"]

                        delegate: ToolButton {
                            id: scope
                            required property int index
                            required property string modelData
                            readonly property bool selected: taskManagerRoot.activeTab === index

                            text: modelData
                            width: index === 1 ? 96 : 60
                            height: 32
                            padding: 0
                            hoverEnabled: true
                            Accessible.selected: selected

                            background: Rectangle {
                                radius: 8
                                color: scope.selected ? Theme.accent
                                    : scope.hovered || scope.visualFocus ? Theme.surfaceHighest : "transparent"
                                opacity: scope.down ? 0.82 : 1
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            }

                            contentItem: TLabel {
                                text: scope.text
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                color: scope.selected ? Theme.onAccent : Theme.text
                                weightAxis: 480
                            }

                            onClicked: {
                                taskManagerRoot.activeTab = index;
                                taskManagerRoot.applyFilterAndSort(true);
                                processList.positionViewAtBeginning();
                                taskManagerRoot.forceSearchFocus();
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 11
                color: searchInput.activeFocus ? Theme.surfaceHighest : Theme.surfaceHigh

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
                        placeholderText: "Search by name, window, user, or PID"
                        placeholderTextColor: Theme.subtext
                        background: null
                        selectByMouse: true
                        Accessible.name: "Search processes"

                        onTextChanged: {
                            taskManagerRoot.searchQuery = text;
                            taskManagerRoot.applyFilterAndSort(true);
                        }

                        Keys.onDownPressed: event => {
                            if (processList.count > 0) {
                                processList.currentIndex = Math.min(processList.count - 1, processList.currentIndex + 1);
                                processList.positionViewAtIndex(processList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }

                        Keys.onUpPressed: event => {
                            if (processList.count > 0) {
                                processList.currentIndex = Math.max(0, processList.currentIndex - 1);
                                processList.positionViewAtIndex(processList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }

                        Keys.onDeletePressed: event => {
                            const index = processList.currentIndex;
                            if (text === "" && index >= 0 && index < displayProcessModel.count) {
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
        }

        Rectangle {
            id: table
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 14
            color: Theme.surfaceHigh
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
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
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: displayProcessModel
                    boundsBehavior: Flickable.StopAtBounds
                    reuseItems: true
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
                        readonly property var childrenForProcess: taskManagerRoot.appsChildrenByPid[model.pid] || []
                        readonly property bool expanded: taskManagerRoot.activeTab === 0
                            && !!taskManagerRoot.expandedPids[model.pid]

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
                            canExpand: taskManagerRoot.activeTab === 0 && processGroup.childrenForProcess.length > 0
                            expanded: processGroup.expanded
                            selected: processList.currentIndex === processGroup.index
                            windowAddress: processGroup.model.address || ""
                            canFocusWindow: !!processGroup.model.has_window
                            onSelectedByUser: processList.currentIndex = processGroup.index
                        }

                        Repeater {
                            model: processGroup.expanded ? processGroup.childrenForProcess : []

                            delegate: ProcessLine {
                                required property var modelData
                                required property int index
                                width: processGroup.width
                                nested: true
                                lastChild: index === processGroup.childrenForProcess.length - 1
                                title: modelData.title || modelData.name || "Subprocess"
                                glyph: modelData.icon || "subdirectory_arrow_right"
                                pid: modelData.pid
                                cpu: modelData.cpu
                                cpuRaw: modelData.cpu_raw ?? cpu
                                memory: modelData.mem_mb || 0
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
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            Layout.preferredHeight: 18

            TLabel {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: taskManagerRoot.statusMessage || (taskManagerRoot.displayCount + " shown · "
                    + taskManagerRoot.tasksTotalCount + " total")
                color: taskManagerRoot.statusMessage ? Theme.accent : Theme.subtext
                font.pixelSize: 11
                Accessible.role: Accessible.StaticText
            }

            TLabel {
                text: taskManagerRoot.distroName + (taskManagerRoot.kernelVer ? " · " + taskManagerRoot.kernelVer : "")
                color: Theme.subtext
                font.pixelSize: 11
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
            horizontalAlignment: header.alignLeft ? Text.AlignLeft : Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 11
            weightAxis: 480
            color: header.sorted ? Theme.accent : Theme.subtext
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
        property bool canFocusWindow: false
        property bool canExpand: false
        property bool expanded: false
        property bool nested: false
        property bool lastChild: false
        property bool selected: false
        readonly property int childIndent: 28
        readonly property bool showActions: selected || lineHover.hovered
        signal selectedByUser()

        height: nested ? 35 : 45
        radius: 8
        color: selected ? Qt.alpha(Theme.accent, 0.12)
            : lineHover.hovered ? Qt.alpha(Theme.text, 0.06)
            : nested ? Qt.alpha(Theme.bg, 0.38)
            : expanded ? Qt.alpha(Theme.text, 0.035) : "transparent"
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        HoverHandler { id: lineHover }

        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 20
            radius: width / 2
            visible: line.selected
            color: Theme.accent
        }

        MouseArea {
            anchors.fill: parent
            onClicked: line.selectedByUser()
            onDoubleClicked: {
                if (line.canFocusWindow) taskManagerRoot.focusWindow(line.windowAddress, line.pid);
                else if (line.canExpand) taskManagerRoot.toggleExpand(line.pid);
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
                        glyph: line.expanded ? "expand_more" : "chevron_right"
                        hint: line.expanded ? "Hide subprocesses" : "Show subprocesses"
                        onTriggered: {
                            line.selectedByUser();
                            taskManagerRoot.toggleExpand(line.pid);
                        }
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
                    Layout.preferredWidth: 21
                    Layout.preferredHeight: 22
                    icon: line.appIcon || line.glyph
                    isApp: line.appIcon !== ""
                    iconSize: 20
                    color: Theme.subtext
                    fallbackSymbol: line.glyph
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    TLabel {
                        Layout.fillWidth: true
                        text: line.title
                        textFormat: Text.PlainText
                        color: line.selected ? Theme.accent : Theme.text
                        weightAxis: line.nested ? 430 : 480
                        font.pixelSize: line.nested ? 12 : 13
                        elide: Text.ElideRight
                    }

                    TLabel {
                        Layout.fillWidth: true
                        visible: line.subtitle !== ""
                        text: line.subtitle
                        textFormat: Text.PlainText
                        color: Theme.subtext
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }
            }

            ValueCell {
                text: String(line.pid)
                cellWidth: taskManagerRoot.pidWidth
                color: Theme.subtext
                hint: line.processUser ? "User: " + line.processUser : ""
            }
            ValueCell {
                text: taskManagerRoot.formatCpu(line.cpu, line.cpuRaw)
                cellWidth: taskManagerRoot.cpuWidth
                color: line.cpu >= 50 ? Theme.error : line.cpu > 0 ? Theme.text : Theme.subtext
                fraction: line.nested ? -1 : line.cpu / 100
                meterTone: line.cpu >= 50 ? Theme.error : Theme.accent
            }
            ValueCell {
                text: taskManagerRoot.memoryText(line.memory)
                cellWidth: taskManagerRoot.memoryWidth
                hint: line.memoryPercent >= 0 ? line.memoryPercent.toFixed(1) + "% of system memory" : ""
                fraction: line.memoryPercent < 0 ? -1 : line.memoryPercent / 100
                meterTone: taskManagerRoot.resources[1].tone
            }

            RowLayout {
                Layout.preferredWidth: taskManagerRoot.actionsWidth
                spacing: 8

                IconAction {
                    glyph: "open_in_new"
                    hint: "Focus window"
                    opacity: line.canFocusWindow && line.showActions ? 1 : 0
                    enabled: line.canFocusWindow && line.showActions
                    Accessible.ignored: !enabled
                    onTriggered: taskManagerRoot.focusWindow(line.windowAddress, line.pid)
                }

                IconAction {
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

    component ValueCell: TLabel {
        id: cell
        required property int cellWidth
        property string hint: ""
        property real fraction: -1
        property color meterTone: Theme.accent
        Layout.preferredWidth: cellWidth
        horizontalAlignment: Text.AlignRight
        font.pixelSize: 12
        tabular: true
        ToolTip.text: hint
        ToolTip.visible: valueHover.hovered && cell.hint !== ""
        ToolTip.delay: 500
        HoverHandler { id: valueHover }

        Rectangle {
            visible: cell.fraction >= 0
            anchors.top: parent.bottom
            anchors.topMargin: 2
            anchors.right: parent.right
            width: 36
            height: 2
            radius: 1
            color: Qt.alpha(cell.meterTone, 0.17)

            Rectangle {
                width: cell.fraction > 0 ? Math.max(2, parent.width * Math.min(1, cell.fraction)) : 0
                height: parent.height
                radius: 1
                color: cell.meterTone
            }
        }
    }

    component IconAction: Rectangle {
        id: action
        required property string glyph
        required property string hint
        property bool destructive: false
        signal triggered(bool force)

        width: 32
        height: 32
        implicitWidth: width
        implicitHeight: height
        radius: 8
        opacity: enabled ? 1 : 0.35
        color: pointer.containsMouse
            ? Qt.alpha(destructive ? Theme.error : Theme.accent, pointer.pressed ? 0.24 : 0.12) : "transparent"
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        Accessible.role: Accessible.Button
        Accessible.name: hint
        Accessible.onPressAction: action.triggered(false)
        ToolTip.text: hint
        ToolTip.visible: pointer.containsMouse
        ToolTip.delay: 500

        MaterialSymbol {
            anchors.centerIn: parent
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
