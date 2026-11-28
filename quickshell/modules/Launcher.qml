import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import "../" as Dynamic
import "lucidlauncher" as Lucid
import "matusnip" as Matus

FocusScope {
    id: launcher
    focus: true
    activeFocusOnTab: true

    width: parent ? parent.width : 620
    height: parent ? parent.height : 500

    readonly property color cAccent: Dynamic.Theme.accent
    readonly property color cOnAccent: Dynamic.Theme.onAccent
    readonly property color cText: Dynamic.Theme.text
    readonly property color cSubtext: Dynamic.Theme.subtext
    readonly property color cSubtextDim: Dynamic.Theme.subtextDim
    readonly property color cCardBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.45)
    readonly property color cTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color cTileHoverBg: Matus.Theming.surfaceContainerHighest
    readonly property color cSelectedBg: Qt.alpha(Dynamic.Theme.accent, 0.16)

    // ========================================================
    // PUBLIC INTERFACES & SHELL COMPATIBILITY CONTRACT
    // ========================================================
    property alias searchInput: searchInputField
    property alias searchWidget: searchWidgetProxy
    property var allApps: (typeof root !== "undefined" && root.cachedApps && root.cachedApps.length > 0) ? root.cachedApps : []

    property string activeMode: "apps" // "apps" | "commands" | "calc" | "web"
    readonly property string effectiveMode: {
        var raw = searchInputField.text;
        if (raw.startsWith(">")) return "commands";
        if (raw.startsWith("?")) return "web";
        if (raw.startsWith("=")) return "calc";
        return launcher.activeMode;
    }
    readonly property int calculatedCount: resultsModel.count
    readonly property bool browsing: searchInputField.text.trim() === ""
    readonly property int topAppLimit: 6
    readonly property bool showTopApps: browsing && effectiveMode === "apps"
    property int selectedTileIndex: 0
    readonly property int selectedIndex: showTopApps ? selectedTileIndex : resultsList.currentIndex
    readonly property var runningAppIds: showTopApps
        ? new Set(ToplevelManager.toplevels.values.map(window => desktopId(window.appId))) : null

    property real calculatedListHeight: 112
    property var rowRawEntries: []
    readonly property real targetWidth: 620
    readonly property real targetHeight: {
        // 28 (14+14 outer margins) + 38 (header) + 10 + 34 (modeBar) + 10 = 120 fixed chrome
        if (showTopApps) return 208;
        return Math.min(480, Math.max(172, 120 + calculatedListHeight));
    }

    readonly property var launcherModes: [
        { id: "apps", label: "Apps", icon: "apps" },
        { id: "commands", label: "Commands", icon: "terminal" },
        { id: "calc", label: "Calculator", icon: "calculate" },
        { id: "web", label: "Web", icon: "travel_explore" }
    ]

    readonly property int modeIndex: {
        for (var i = 0; i < launcherModes.length; i++) {
            if (launcherModes[i].id === launcher.effectiveMode) return i;
        }
        return 0;
    }

    component MIcon: Text {
        property bool filled: false
        property int weightAxis: 480
        font.family: Dynamic.Theme.fontFamilyIcon
        font.pixelSize: 16
        font.variableAxes: ({
            "FILL": filled ? 1 : 0,
            "GRAD": Dynamic.Theme.fontIconGrad,
            "opsz": 20,
            "wght": weightAxis
        })
        renderType: Text.CurveRendering
        font.hintingPreference: Font.PreferNoHinting
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: launcher.cText
    }

    component LLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: launcher.cText
    }

    function desktopId(id) {
        return (id || "").toLowerCase().replace(/\.desktop$/, "");
    }

    // ========================================================
    // SEARCH WIDGET PROXY (For shell.qml IPC and status checks)
    // ========================================================
    QtObject {
        id: searchWidgetProxy

        readonly property int realResultCount: resultsModel.count
        readonly property real contentTargetWidth: launcher.targetWidth
        readonly property real contentTargetHeight: launcher.targetHeight
        readonly property real collapsedHeight: 180

        readonly property var searchBar: QtObject {
            readonly property var searchInput: searchInputField
        }

        readonly property var appResults: QtObject {
            readonly property int count: resultsModel.count
            readonly property int currentIndex: launcher.selectedIndex
            function selectFirst() {
                if (launcher.showTopApps) launcher.selectedTileIndex = 0;
                else if (resultsModel.count > 0) resultsList.currentIndex = 0;
            }
        }

        readonly property var searchKeyRouter: QtObject {
            function dispatch(action) {
                if (action === "navigateDown") {
                    return launcher.navDown();
                } else if (action === "navigateUp") {
                    return launcher.navUp();
                }
                return false;
            }
        }

        function activateSelected() {
            return launcher.activateSelected();
        }

        function setSearchingText(query) {
            launcher.processSearch(query);
        }

        function focusSearchInput() {
            searchInputField.forceActiveFocus();
        }
    }

    // ========================================================
    // NAVIGATION & ACTIVATION FUNCTIONS
    // ========================================================
    function navDown(): bool {
        return moveSelection(1);
    }

    function navUp(): bool {
        return moveSelection(-1);
    }

    function moveSelection(step: int): bool {
        const count = resultsModel.count;
        if (count === 0) return false;
        const next = (selectedIndex + step + count) % count;
        if (showTopApps) {
            selectedTileIndex = next;
        } else {
            resultsList.currentIndex = next;
            resultsList.positionViewAtIndex(next, ListView.Contain);
        }
        return true;
    }

    function activateSelected(): bool {
        var raw = searchInputField.text.trim().toLowerCase();
        if (raw === "wallhaven" || raw === ">wallhaven") {
            searchInputField.clear();
            if (typeof root !== "undefined" && typeof root.switchMode === "function") {
                root.switchMode("wallhaven", true);
                return true;
            }
        }
        if (resultsModel.count === 0) return false;
        var idx = selectedIndex;
        if (idx < 0 || idx >= resultsModel.count) idx = 0;
        return activateItem(resultsModel.get(idx), idx);
    }

    function activateItem(row, rowIndex): bool {
        if (!row) return false;

        var idx = (rowIndex !== undefined && rowIndex >= 0) ? rowIndex : selectedIndex;
        var rawEntry = (idx >= 0 && idx < launcher.rowRawEntries.length) ? launcher.rowRawEntries[idx] : null;
        var k = row.kind;
        if (k === "app") {
            if (rawEntry && typeof rawEntry.execute === "function") {
                rawEntry.execute();
            } else if (row.exec && row.exec !== "") {
                Quickshell.execDetached(["sh", "-c", row.exec]);
            } else {
                return false;
            }
            AppUsage.recordLaunch(row.appId);
        } else if (k === "calc") {
            Quickshell.execDetached(["wl-copy", "--", String(row.payload)]);
        } else if (k === "run") {
            Quickshell.execDetached(["sh", "-c", String(row.payload)]);
        } else if (k === "runterm") {
            Quickshell.execDetached([
                "sh", "-c",
                "exec xdg-terminal-exec sh -c \"$1; echo; printf 'Done. Press Return to close...'; read _\"",
                "sh", String(row.payload)
            ]);
        } else if (k === "web") {
            Qt.openUrlExternally(String(row.payload));
        } else if (k === "wallhaven") {
            searchInputField.clear();
            if (typeof root !== "undefined" && typeof root.switchMode === "function") {
                root.switchMode("wallhaven", true);
            }
            return true;
        } else if (k === "cmd") {
            if (row.payload === "settings") {
                if (typeof root !== "undefined" && typeof root.openSettings === "function") {
                    root.openSettings("");
                }
            } else {
                Quickshell.execDetached(["sh", "-c", String(row.payload)]);
            }
        }

        collapse();
        return true;
    }

    function collapse() {
        try {
            if (typeof GlobalStates !== "undefined") {
                GlobalStates.overviewOpen = false;
            }
        } catch (e) {}
        try {
            if (typeof root !== "undefined" && typeof root.collapseToIdle === "function") {
                root.collapseToIdle();
            }
        } catch (e) {}
    }

    function onOpened() {
        try {
            if (typeof GlobalStates !== "undefined") {
                GlobalStates.overviewOpen = true;
            }
        } catch (e) {}
        if (browsing) {
            if (activeMode !== "apps") activeMode = "apps";
            selectedTileIndex = 0;
        }
        searchInputField.forceActiveFocus();
        Qt.callLater(() => {
            searchInputField.forceActiveFocus();
            searchInputField.cursorPosition = searchInputField.text.length;
        });
    }

    function processSearch(query) {
        var q = query || "";
        if (searchInputField.text !== q) searchInputField.text = q;
    }

    function cycleMode(delta) {
        var modes = ["apps", "commands", "calc", "web"];
        var at = modes.indexOf(launcher.activeMode);
        if (at === -1) at = 0;
        launcher.activeMode = modes[(at + delta + modes.length) % modes.length];
        searchInputField.forceActiveFocus();
    }

    // ========================================================
    // KEYBOARD EVENTS
    // ========================================================
    Keys.onEscapePressed: collapse()
    Keys.onDownPressed: navDown()
    Keys.onUpPressed: navUp()

    Keys.onLeftPressed: event => {
        if (showTopApps) event.accepted = navUp();
        else event.accepted = false;
    }

    Keys.onRightPressed: event => {
        if (showTopApps) event.accepted = navDown();
        else event.accepted = false;
    }

    Keys.onReturnPressed: activateSelected()
    Keys.onEnterPressed: activateSelected()

    Keys.onTabPressed: (event) => {
        cycleMode(1);
        event.accepted = true;
    }

    Keys.onBacktabPressed: (event) => {
        cycleMode(-1);
        event.accepted = true;
    }

    onAllAppsChanged: rebuildResults()
    onActiveModeChanged: rebuildResults()

    Connections {
        target: AppUsage
        function onLaunchDataChanged() {
            if (launcher.browsing && launcher.activeMode === "apps")
                launcher.rebuildResults();
        }
    }

    // ========================================================
    // SEARCH & FILTER LOGIC
    // ========================================================
    readonly property var systemCommands: [
        { name: "Lock Screen", desc: "Lock desktop session", payload: "hyprlock", glyph: "lock" },
        { name: "Dynamic You Settings", desc: "Open dynamic notch configuration", payload: "settings", glyph: "settings" },
        { name: "Take Screenshot (Area)", desc: "Capture selective screen region", payload: "grimblast copy area", glyph: "screenshot_monitor" },
        { name: "Take Screenshot (Full)", desc: "Capture full monitor screen", payload: "grimblast copy screen", glyph: "screenshot_monitor" },
        { name: "Open Terminal", desc: "Launch default command line terminal", payload: "xdg-terminal-exec", glyph: "terminal" },
        { name: "Reload Notch Theme", desc: "Refresh the selected theme colors", payload: "qs ipc call notch reloadTheme", glyph: "palette" },
        { name: "Suspend System", desc: "Put system to sleep", payload: "systemctl suspend", glyph: "bedtime" },
        { name: "Reboot System", desc: "Restart the operating system", payload: "systemctl reboot", glyph: "restart_alt" },
        { name: "Power Off", desc: "Shutdown computer", payload: "systemctl poweroff", glyph: "power_settings_new" },
        { name: "Exit Hyprland", desc: "Terminate Wayland compositor session", payload: "hyprctl dispatch exit", glyph: "logout" }
    ]

    function matchScore(app, q) {
        var name = (app.name || "").toLowerCase();
        if (name.indexOf(q) === 0) return 100;
        if (name.indexOf(" " + q) !== -1) return 90;
        if (name.indexOf(q) !== -1) return 80;

        var words = name.split(/[\s\-_]+/);
        if (words.length > 1) {
            var initials = "";
            for (var w = 0; w < words.length; w++) {
                if (words[w].length > 0) initials += words[w][0];
            }
            if (initials.indexOf(q) === 0) return 70;
        }

        var comment = (app.comment || "").toLowerCase();
        if (comment.indexOf(q) !== -1) return 50;

        var exec = (app.exec || "").toLowerCase();
        if (exec.indexOf(q) !== -1) return 40;

        var ci = 0;
        for (var i = 0; i < name.length && ci < q.length; i++) {
            if (name.charAt(i) === q.charAt(ci)) ci++;
        }
        if (ci === q.length) return 20;

        return -1;
    }

    function topApps(apps) {
        return apps.map(app => ({ app, score: AppUsage.getScore(app.id) }))
            .sort((a, b) => b.score - a.score || a.app.name.localeCompare(b.app.name))
            .slice(0, topAppLimit)
            .map(result => result.app);
    }

    function appResult(app) {
        return {
            kind: "app",
            title: app.name || "",
            subtitle: app.comment || "",
            payload: app.exec || "",
            exec: app.exec || "",
            iconName: app.iconName || "",
            glyph: "apps",
            actionText: "",
            appId: app.id || "",
            rawEntry: app.rawEntry || null
        };
    }

    function rebuildResults() {
        var raw = searchInputField.text;
        var trimmed = raw.trim();
        var q = trimmed.toLowerCase();
        var mode = launcher.activeMode;

        if (raw.startsWith(">") && mode !== "commands") {
            mode = "commands";
        } else if (raw.startsWith("?") && mode !== "web") {
            mode = "web";
        }

        var rows = [];

        // 1. Calculator Check (Lucid DockCalc)
        var calcExpr = raw.startsWith("=") ? raw.substring(1).trim() : raw.trim();
        var calcResult = (mode === "calc" || mode === "apps") ? Lucid.DockCalc.evaluate(calcExpr) : "";
        if (calcResult !== "") {
            rows.push({
                kind: "calc",
                title: calcResult,
                subtitle: "= " + calcExpr,
                payload: calcResult,
                exec: "",
                iconName: "",
                glyph: "calculate",
                actionText: "Copy",
                rawEntry: null
            });
        }

        // 1.5. Wallhaven Online Wallpapers Quick-Action
        if (q.indexOf("wallhaven") !== -1) {
            rows.push({
                kind: "wallhaven",
                title: "Wallhaven Wallpapers",
                subtitle: "Browse and set online wallpapers from wallhaven.cc",
                payload: "wallhaven",
                exec: "",
                iconName: "",
                glyph: "wallpaper",
                actionText: "Open",
                rawEntry: null
            });
        }

        // 2. Mode Handling
        if (mode === "apps") {
            var appsList = launcher.allApps;
            if (!appsList || appsList.length === 0) {
                if (typeof root !== "undefined" && root.cachedApps) appsList = root.cachedApps;
            }

            if (appsList && appsList.length > 0) {
                if (q === "") {
                    for (const app of topApps(appsList))
                        rows.push(appResult(app));
                } else {
                    var scored = [];
                    for (var s = 0; s < appsList.length; s++) {
                        var item = appsList[s];
                        var score = matchScore(item, q);
                        if (score >= 0) {
                            scored.push({ app: item, score: score });
                        }
                    }
                    scored.sort(function(a, b) {
                        if (a.score !== b.score) return b.score - a.score;
                        return a.app.name.localeCompare(b.app.name);
                    });
                    for (const result of scored)
                        rows.push(appResult(result.app));
                }
            }

            if (q !== "" && calcResult === "") {
                rows.push({
                    kind: "web",
                    title: "Search Web for \"" + trimmed + "\"",
                    subtitle: "Open default web browser",
                    payload: "https://www.google.com/search?q=" + encodeURIComponent(trimmed),
                    exec: "",
                    iconName: "",
                    glyph: "travel_explore",
                    actionText: "Search",
                    rawEntry: null
                });
            }
        } else if (mode === "commands") {
            var cmdQuery = raw.startsWith(">") ? raw.substring(1).trim() : trimmed;
            var cmdQ = cmdQuery.toLowerCase();

            if (cmdQuery !== "") {
                rows.push({
                    kind: "run",
                    title: "Run: " + cmdQuery,
                    subtitle: "Execute command in background",
                    payload: cmdQuery,
                    exec: cmdQuery,
                    iconName: "",
                    glyph: "play_arrow",
                    actionText: "Run",
                    rawEntry: null
                });
                rows.push({
                    kind: "runterm",
                    title: "Run in terminal: " + cmdQuery,
                    subtitle: "Execute command inside terminal window",
                    payload: cmdQuery,
                    exec: cmdQuery,
                    iconName: "",
                    glyph: "terminal",
                    actionText: "Terminal",
                    rawEntry: null
                });
            }

            for (var c = 0; c < systemCommands.length; c++) {
                var sys = systemCommands[c];
                if (cmdQ === "" || sys.name.toLowerCase().indexOf(cmdQ) !== -1 || sys.desc.toLowerCase().indexOf(cmdQ) !== -1) {
                    rows.push({
                        kind: "cmd",
                        title: sys.name,
                        subtitle: sys.desc,
                        payload: sys.payload,
                        exec: sys.payload,
                        iconName: "",
                        glyph: sys.glyph,
                        actionText: "Run",
                        rawEntry: null
                    });
                }
            }
        } else if (mode === "calc") {
            if (calcResult === "") {
                if (trimmed !== "") {
                    rows.push({
                        kind: "calc",
                        title: "Invalid expression",
                        subtitle: "Try typing: 24 * 7, sqrt(144), 15% of 80, 2^8",
                        payload: "",
                        exec: "",
                        iconName: "",
                        glyph: "calculate",
                        actionText: "",
                        rawEntry: null
                    });
                } else {
                    rows.push({
                        kind: "calc",
                        title: "Calculator ready",
                        subtitle: "Type any math expression (e.g. 128 * 4, pi * 2, sqrt(256))",
                        payload: "",
                        exec: "",
                        iconName: "",
                        glyph: "calculate",
                        actionText: "",
                        rawEntry: null
                    });
                }
            }
        } else if (mode === "web") {
            var wq = raw.startsWith("?") ? raw.substring(1).trim() : trimmed;
            if (wq !== "") {
                var isUrl = wq.indexOf("://") !== -1 || /^[a-zA-Z0-9\-]+\.[a-zA-Z]{2,}/.test(wq);
                if (isUrl) {
                    var fullUrl = wq.indexOf("://") !== -1 ? wq : ("https://" + wq);
                    rows.push({
                        kind: "web",
                        title: "Open: " + wq,
                        subtitle: "Navigate directly to URL",
                        payload: fullUrl,
                        exec: "",
                        iconName: "",
                        glyph: "public",
                        actionText: "Open",
                        rawEntry: null
                    });
                }
                rows.push({
                    kind: "web",
                    title: "Google Search: \"" + wq + "\"",
                    subtitle: "Search web using default browser",
                    payload: "https://www.google.com/search?q=" + encodeURIComponent(wq),
                    exec: "",
                    iconName: "",
                    glyph: "travel_explore",
                    actionText: "Search",
                    rawEntry: null
                });
            } else {
                rows.push({
                    kind: "web",
                    title: "Web Search",
                    subtitle: "Type search keywords or a web URL",
                    payload: "",
                    exec: "",
                    iconName: "",
                    glyph: "travel_explore",
                    actionText: "",
                    rawEntry: null
                });
            }
        }

        var rawEntries = [];
        resultsModel.clear();
        var visibleCount = Math.min(launcher.topAppLimit, rows.length);
        var measuredH = 0;
        for (var k = 0; k < rows.length; k++) {
            var entry = rows[k];
            rawEntries.push(entry.rawEntry || null);
            var cleanEntry = Object.assign({}, entry);
            delete cleanEntry.rawEntry;
            resultsModel.append(cleanEntry);
            if (k < visibleCount) {
                var hero = entry.kind === "calc" && entry.title !== "Calculator ready" && entry.title !== "Invalid expression";
                measuredH += (hero ? 62 : 50);
            }
        }
        launcher.rowRawEntries = rawEntries;
        if (visibleCount > 1) {
            measuredH += (visibleCount - 1) * 6;
        } else if (rows.length === 0) {
            measuredH = 104;
        }
        launcher.calculatedListHeight = measuredH;
        if (resultsModel.count > 0) {
            searchWidgetProxy.appResults.selectFirst();
        }
    }

    ListModel {
        id: resultsModel
    }

    // ========================================================
    // UI LAYOUT: ZENITH + MATUSHELL LAUNCHER
    // ========================================================
    Item {
        id: mainContainer
        anchors.fill: parent
        anchors.margins: 14

        // ----------------------------------------------------
        // 1. TOP BORDERLESS SEARCH BAR
        // ----------------------------------------------------
        Rectangle {
            id: headerBox
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 38
            radius: 19
            color: searchInputField.activeFocus
                ? Qt.alpha(Dynamic.Theme.text, 0.085)
                : Qt.alpha(Dynamic.Theme.text, 0.055)
            Behavior on color { ColorAnimation { duration: 120 } }

            MIcon {
                id: searchLeadingIcon
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 17
                filled: searchInputField.activeFocus
                color: searchInputField.activeFocus ? launcher.cAccent : launcher.cSubtext
                text: {
                    if (launcher.effectiveMode === "commands") return "terminal";
                    if (launcher.effectiveMode === "calc") return "calculate";
                    if (launcher.effectiveMode === "web") return "travel_explore";
                    return "search";
                }
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            TextInput {
                id: searchInputField
                anchors.left: searchLeadingIcon.right
                anchors.leftMargin: 10
                anchors.right: trailingControls.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                focus: true
                activeFocusOnTab: true
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Normal
                renderType: Text.QtRendering
                font.hintingPreference: Font.PreferNoHinting
                color: launcher.cText
                selectionColor: launcher.cAccent
                selectedTextColor: launcher.cOnAccent

                onTextChanged: launcher.rebuildResults()
                Keys.forwardTo: [launcher]

                LLabel {
                    id: placeholder
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: searchInputField.text === "" && !searchInputField.inputMethodComposing
                    text: {
                        if (launcher.effectiveMode === "commands") return "Type command or prefix with '>'…";
                        if (launcher.effectiveMode === "calc") return "Enter calculation (e.g. 54 * 12)…";
                        if (launcher.effectiveMode === "web") return "Search the web or type a URL…";
                        return "Search apps, calculate, or run commands…";
                    }
                    color: Qt.alpha(launcher.cText, 0.40)
                    font.pixelSize: 13
                    weightAxis: 420
                }
            }

            Row {
                id: trailingControls
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Rectangle {
                    id: countBadge
                    height: 22
                    width: countText.implicitWidth + 12
                    radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.alpha(Dynamic.Theme.text, 0.08)
                    visible: !launcher.showTopApps && resultsModel.count > 0

                    LLabel {
                        id: countText
                        anchors.centerIn: parent
                        text: {
                            var n = resultsModel.count;
                            if (launcher.effectiveMode === "apps" && searchInputField.text === "") {
                                return n + (n === 1 ? " app" : " apps");
                            }
                            return n + (n === 1 ? " result" : " results");
                        }
                        color: launcher.cSubtext
                        font.pixelSize: 11
                        weightAxis: 440
                        tabular: true
                    }
                }

                Matus.MatusIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: 24
                    iconSize: 14
                    iconName: "close"
                    flat: true
                    iconColor: launcher.cSubtext
                    hoverIconColor: launcher.cText
                    rippleColor: launcher.cAccent
                    visible: searchInputField.text.length > 0
                    onClicked: {
                        searchInputField.text = "";
                        searchInputField.forceActiveFocus();
                    }
                }
            }
        }

        // ----------------------------------------------------
        // 2. ALWAYS-PRESENT SLIDING PILL MODE BAR
        // ----------------------------------------------------
        Rectangle {
            id: modeBar
            anchors.top: headerBox.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            height: 34
            radius: 17
            color: Qt.alpha(Dynamic.Theme.text, 0.055)

            readonly property real segW: (width - 6) / Math.max(1, launcher.launcherModes.length)

            Rectangle {
                x: 3 + launcher.modeIndex * modeBar.segW
                y: 3
                width: modeBar.segW
                height: parent.height - 6
                radius: 14
                color: launcher.cAccent

                Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 3

                Repeater {
                    model: launcher.launcherModes

                    delegate: Item {
                        required property var modelData
                        readonly property bool isActive: launcher.effectiveMode === modelData.id
                        width: modeBar.segW
                        height: modeBar.height - 6

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            MIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: 15
                                filled: isActive
                                text: modelData.icon
                                color: isActive ? launcher.cOnAccent : (modeMouse.containsMouse ? launcher.cText : launcher.cSubtext)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            LLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                font.pixelSize: 12
                                weightAxis: isActive ? 480 : 420
                                color: isActive ? launcher.cOnAccent : (modeMouse.containsMouse ? launcher.cText : launcher.cSubtext)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var txt = searchInputField.text;
                                if (txt.startsWith(">") || txt.startsWith("?") || txt.startsWith("=")) {
                                    searchInputField.text = txt.substring(1);
                                }
                                launcher.activeMode = modelData.id;
                                searchInputField.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // ----------------------------------------------------
        // 3. TOP APPS BROWSE ROW (Clean Box-Free Icons + Subtle Indicator)
        // ----------------------------------------------------
        Item {
            id: browseTilesContainer
            anchors.top: modeBar.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            height: 88
            visible: launcher.showTopApps

            readonly property real tileWidth: width / Math.max(1, resultsModel.count)

            RowLayout {
                id: browseTilesRow
                anchors.fill: parent
                spacing: 0

                Repeater {
                    model: launcher.showTopApps ? resultsModel : null

                    delegate: Item {
                        id: tile
                        required property int index
                        required property string title
                        required property string iconName
                        required property string appId
                        readonly property bool selected: launcher.selectedTileIndex === index
                        readonly property bool running: launcher.runningAppIds?.has(launcher.desktopId(appId)) ?? false

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 10
                            spacing: 7

                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 38
                                height: 38

                                IconImage {
                                    id: suggestionIcon
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    asynchronous: true
                                    source: tile.iconName ? Quickshell.iconPath(tile.iconName, true) : ""
                                    visible: status === Image.Ready
                                    scale: tileMouse.pressed ? 0.92 : ((tile.selected || tileMouse.containsMouse) ? 1.08 : 1.0)
                                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                                }

                                MIcon {
                                    anchors.centerIn: parent
                                    visible: !suggestionIcon.visible
                                    text: "apps"
                                    font.pixelSize: 28
                                    color: tile.selected ? launcher.cAccent : launcher.cText
                                    scale: tileMouse.pressed ? 0.92 : ((tile.selected || tileMouse.containsMouse) ? 1.08 : 1.0)
                                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                                }

                                // Running dot tucked cleanly at top-right of icon
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    visible: tile.running
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: tile.selected ? launcher.cAccent : Qt.alpha(launcher.cAccent, 0.80)
                                }
                            }

                            LLabel {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: tile.title
                                color: tile.selected ? launcher.cText : launcher.cSubtext
                                font.pixelSize: 11
                                weightAxis: tile.selected ? 470 : 420
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: launcher.selectedTileIndex = tile.index
                            onClicked: launcher.activateItem(resultsModel.get(tile.index), tile.index)
                        }
                    }
                }
            }

            // Box-free subtle accent pill under the active item
            Rectangle {
                visible: resultsModel.count > 0
                x: launcher.selectedTileIndex * browseTilesContainer.tileWidth + (browseTilesContainer.tileWidth - width) / 2
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                width: 18
                height: 3
                radius: 1.5
                color: launcher.cAccent

                Behavior on x {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
            }
        }

        // ----------------------------------------------------
        // 4. RESULTS LIST (Uniform Tonal Rows, Zero Nested Bubbles)
        // ----------------------------------------------------
        ListView {
            id: resultsList
            anchors.top: modeBar.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            visible: !launcher.showTopApps
            model: visible ? resultsModel : null
            currentIndex: 0

            ScrollBar.vertical: ScrollBar {
                active: resultsList.moving || resultsList.contentHeight > resultsList.height
                policy: !launcher.showTopApps && resultsList.contentHeight > resultsList.height
                    ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                width: 4
                contentItem: Rectangle {
                    radius: 2
                    color: Qt.alpha(Dynamic.Theme.text, 0.25)
                }
            }

            delegate: Item {
                id: rowDelegate
                width: resultsList.width
                height: isCalcHero ? 62 : 50

                readonly property bool isSelected: resultsList.currentIndex === index
                readonly property bool isCalcHero: model.kind === "calc" && model.title !== "Calculator ready" && model.title !== "Invalid expression"
                property bool isHovered: false

                Rectangle {
                    anchors.fill: parent
                    radius: isCalcHero ? 16 : 15
                    color: rowDelegate.isSelected
                        ? launcher.cSelectedBg
                        : (rowDelegate.isCalcHero ? Qt.alpha(launcher.cAccent, 0.10) : (rowDelegate.isHovered ? launcher.cTileHoverBg : launcher.cTileBg))
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Matus.MatusRipple {
                        id: rowRipple
                        anchors.fill: parent
                        cornerRadius: parent.radius
                        rippleColor: launcher.cAccent
                    }

                    // Clean 28px Leading Icon Slot (zero nested grey circles)
                    Item {
                        id: rowIconSlot
                        x: 12
                        width: 28
                        height: 28
                        anchors.verticalCenter: parent.verticalCenter
                        z: 2

                        IconImage {
                            id: appIconImg
                            anchors.centerIn: parent
                            width: 28
                            height: 28
                            visible: model.iconName !== "" && status === Image.Ready
                            source: model.iconName !== "" ? Quickshell.iconPath(model.iconName, true) : ""
                        }

                        MIcon {
                            anchors.centerIn: parent
                            font.pixelSize: rowDelegate.isCalcHero ? 22 : 19
                            filled: rowDelegate.isSelected || rowDelegate.isCalcHero
                            visible: model.iconName === "" || appIconImg.status !== Image.Ready
                            text: model.glyph !== "" ? model.glyph : "apps"
                            color: (rowDelegate.isSelected || rowDelegate.isCalcHero) ? launcher.cAccent : launcher.cSubtext
                        }
                    }

                    Column {
                        id: textBlock
                        anchors.left: rowIconSlot.right
                        anchors.leftMargin: 12
                        anchors.right: actionTag.visible ? actionTag.left : parent.right
                        anchors.rightMargin: actionTag.visible ? 10 : 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        z: 2

                        LLabel {
                            width: parent.width
                            text: model.title
                            color: launcher.cText
                            font.pixelSize: rowDelegate.isCalcHero ? 18 : 13
                            weightAxis: (rowDelegate.isSelected || rowDelegate.isCalcHero) ? 480 : 440
                            tabular: rowDelegate.isCalcHero
                            elide: Text.ElideRight
                        }

                        LLabel {
                            width: parent.width
                            text: model.subtitle
                            color: launcher.cSubtext
                            font.pixelSize: 11
                            weightAxis: 420
                            elide: Text.ElideRight
                            visible: model.subtitle !== ""
                        }
                    }

                    // Subtle Tonal Action Pill (keeps modeBar as single loud accent focus)
                    Rectangle {
                        id: actionTag
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        width: actionLabel.implicitWidth + 14
                        radius: 12
                        z: 2
                        visible: model.actionText !== "" && (rowDelegate.isSelected || rowDelegate.isCalcHero || rowDelegate.isHovered)
                        color: rowDelegate.isSelected
                            ? Qt.alpha(launcher.cAccent, 0.20)
                            : Qt.alpha(Dynamic.Theme.text, 0.08)

                        LLabel {
                            id: actionLabel
                            anchors.centerIn: parent
                            text: model.actionText + " ↵"
                            color: rowDelegate.isSelected ? launcher.cAccent : launcher.cSubtext
                            font.pixelSize: 11
                            weightAxis: 460
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        rowDelegate.isHovered = true;
                        resultsList.currentIndex = index;
                    }
                    onExited: rowDelegate.isHovered = false
                    onPressed: (mouse) => rowRipple.triggerRipple(mouse.x, mouse.y)
                    onClicked: launcher.activateItem(resultsModel.get(index), index)
                }
            }

            // Empty State View
            Item {
                anchors.centerIn: parent
                width: parent.width - 32
                height: 100
                visible: resultsModel.count === 0

                Column {
                    anchors.centerIn: parent
                    spacing: 6

                    MIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 24
                        text: "search_off"
                        color: launcher.cAccent
                    }

                    LLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No results found"
                        color: launcher.cText
                        font.pixelSize: 13
                        weightAxis: 460
                    }

                    LLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Try math (25 * 4), '>' for commands, or '?' for web"
                        color: launcher.cSubtext
                        font.pixelSize: 11
                        weightAxis: 420
                    }
                }
            }
        }
    }

    Component.onCompleted: rebuildResults()
}
