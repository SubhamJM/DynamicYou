import QtQuick
import QtQuick.Controls
import Quickshell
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
    readonly property bool glassCards: Dynamic.Prefs.modulesGlassEnabled
    readonly property color cRaised: glassCards ? Dynamic.Theme.glassCard : Dynamic.Theme.m3.surface_container
    readonly property color cPressed: glassCards ? Qt.alpha(cText, 0.14) : Dynamic.Theme.m3.surface_container_high
    readonly property color cOnSelected: Dynamic.Theme.text

    // ========================================================
    // PUBLIC INTERFACES & SHELL COMPATIBILITY CONTRACT
    // ========================================================
    property alias searchInput: searchInputField
    property alias searchWidget: searchWidgetProxy
    property var allApps: (typeof root !== "undefined" && root.cachedApps && root.cachedApps.length > 0) ? root.cachedApps : []

    property string activeMode: "apps" // "apps" | "commands" | "calc" | "web"
    readonly property string effectiveMode: resolveMode(searchInputField.text, activeMode)

    function resolveMode(raw: string, selected: string): string {
        if (raw.startsWith("?")) return "web";
        if (raw.startsWith("=")) return "calc";
        return selected;
    }
    readonly property int calculatedCount: resultsModel.count
    readonly property bool browsing: searchInputField.text.trim() === ""
    readonly property int selectedIndex: resultsList.currentIndex
    readonly property int visibleRowLimit: 7

    property real calculatedListHeight: 48
    readonly property var searchApps: allApps.map(app => Object.assign({}, app, {result: appResult(app)}))
    readonly property real targetWidth: 476
    readonly property int panelMargin: 14
    readonly property int sectionGap: 14
    readonly property int searchHeight: 48
    readonly property int resultsInset: 0
    readonly property int itemGap: 8
    readonly property int resultHeight: 57
    readonly property int calculationHeight: 64
    readonly property real targetHeight: 2 * panelMargin + searchHeight
        + sectionGap + calculatedListHeight + 2 * resultsInset

    readonly property var launcherModes: [
        { id: "apps", label: "Apps", icon: "apps" },
        { id: "commands", label: "Commands", icon: "terminal" },
        { id: "calc", label: "Calculator", icon: "calculate" },
        { id: "web", label: "Web", icon: "travel_explore" }
    ]

    component MIcon: Text {
        property bool filled: false
        property int weightAxis: 480
        font.family: Dynamic.Theme.fontFamilyIcon
        font.pixelSize: 16
        font.variableAxes: filled ? ({ "FILL": 1 }) : ({})
        renderType: Text.NativeRendering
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
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: launcher.cText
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
                resultsList.currentIndex = resultsModel.count > 0 ? 0 : -1;
                resultsList.positionViewAtBeginning();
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
        flushMode();
        const count = resultsModel.count;
        if (count === 0) return false;
        const next = (selectedIndex + step + count) % count;
        resultsList.currentIndex = next;
        resultsList.positionViewAtIndex(next, ListView.Contain);
        return true;
    }

    function activateSelected(): bool {
        flushMode();
        var raw = searchInputField.text.trim().toLowerCase();
        if (["wallhaven", "pixiv"].includes(raw)) {
            searchInputField.clear();
            if (typeof root !== "undefined" && typeof root.switchMode === "function") {
                root.switchMode(raw, true);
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
        const rawEntry = row.rawEntry;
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
        } else if (k === "wallhaven" || k === "pixiv") {
            searchInputField.clear();
            if (typeof root !== "undefined" && typeof root.switchMode === "function") {
                root.switchMode(k, true);
            }
            return true;
        } else if (k === "cmd") {
            Quickshell.execDetached(["sh", "-c", String(row.payload)]);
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
            flushMode();
            searchWidgetProxy.appResults.selectFirst();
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

    function selectMode(mode: string): void {
        const query = searchInputField.text;
        if (/^[?=]/.test(query))
            searchInputField.text = query.substring(1);
        launcher.activeMode = mode;
        searchInputField.forceActiveFocus();
    }

    // Only cross-fade when changing modes. Ordinary typing updates the existing list.
    property string displayMode: "apps"
    function flushMode(): void {
        if (!modeExit.running) return;
        modeExit.stop();
        applyResults();
        modeEnter.restart();
    }

    function cycleMode(delta: int): void {
        const modes = launcher.launcherModes;
        const current = modes.findIndex(mode => mode.id === launcher.effectiveMode);
        selectMode(modes[(current + delta + modes.length) % modes.length].id);
    }

    // ========================================================
    // KEYBOARD EVENTS
    // ========================================================
    Keys.onEscapePressed: collapse()
    Keys.onDownPressed: navDown()
    Keys.onUpPressed: navUp()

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

    Keys.onPressed: event => {
        if (!(event.modifiers & Qt.ControlModifier)) return;
        if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
            navDown();
            event.accepted = true;
        } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
            navUp();
            event.accepted = true;
        }
    }

    onSearchAppsChanged: if (searchInputField && resultsList) rebuildResults()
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

    function rankedApps(apps) {
        return apps.map(app => ({ app, score: AppUsage.getScore(app.id) }))
            .sort((a, b) => b.score - a.score || a.app.name.localeCompare(b.app.name))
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

    function rebuildResults(): void {
        if (displayMode !== resolveMode(searchInputField.text, activeMode) && resultsList.visible && root.activeMode === "launcher") {
            if (!modeExit.running) {
                modeEnter.stop();
                modeExit.start();
            }
            return;
        }
        if (modeExit.running) {
            modeExit.stop();
            modeEnter.restart();
        }
        applyResults();
    }

    function applyResults(): void {
        var raw = searchInputField.text;
        var trimmed = raw.trim();
        var q = trimmed.toLowerCase();
        const mode = resolveMode(raw, launcher.activeMode);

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

        if (q === "pix" || q === "pixi" || q === "pixiv") {
            rows.push({
                kind: "pixiv", title: "Pixiv", subtitle: "Browse illustrations and wallpapers",
                payload: "pixiv", exec: "", iconName: "", glyph: "palette",
                actionText: "Open", rawEntry: null
            });
        }

        // 1.5. Wallhaven Online Wallpapers Quick-Action
        if (!q.startsWith(">") && q.includes("wallhaven")) {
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
            const appsList = launcher.searchApps;
            if (appsList && appsList.length > 0) {
                if (q === "") {
                    for (const app of rankedApps(appsList))
                        rows.push(app.result);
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
                        rows.push(result.app.result);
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
            var cmdQuery = trimmed;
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

        launcher.displayMode = mode;
        // ScriptModel retains delegates for the same desktop entries as they move.
        resultsModel.values = rows;
        const count = Math.min(visibleRowLimit, rows.length);
        let measured = Math.max(0, count - 1) * itemGap;
        for (let i = 0; i < count; ++i)
            measured += rows[i].kind === "calc" && rows[i].payload !== "" ? calculationHeight : resultHeight;
        launcher.calculatedListHeight = measured || resultHeight;
        searchWidgetProxy.appResults.selectFirst();
    }

    ScriptModel {
        id: resultsModel
        readonly property int count: values.length
        function get(i: int): var { return values[i]; }
    }

    Item {
        id: mainContainer
        anchors.fill: parent
        anchors.margins: launcher.panelMargin

        Rectangle {
            id: headerBox
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: launcher.searchHeight
            radius: height / 2
            color: launcher.cRaised
            border.width: launcher.glassCards ? 1 : 0
            border.color: Qt.alpha(launcher.cText, 0.10)
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: searchInputField.forceActiveFocus() }

            Matus.MatusIconButton {
                id: modeIcon
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: 32
                iconSize: 17
                flat: true
                nudgeOnHover: false
                iconColor: launcher.cAccent
                hoverIconColor: launcher.cText
                rippleColor: launcher.cAccent
                iconName: launcher.effectiveMode === "apps" ? "search" : currentMode.icon
                readonly property var currentMode: launcher.launcherModes.find(mode => mode.id === launcher.effectiveMode)
                Accessible.name: currentMode.label + ". Switch view"
                onClicked: launcher.cycleMode(1)
            }

            TextInput {
                id: searchInputField
                anchors.left: modeIcon.right
                anchors.leftMargin: 10
                anchors.right: clearSearch.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                focus: true
                activeFocusOnTab: true
                font.family: "Google Sans Flex"
                font.pixelSize: 16
                font.weight: Font.Medium
                color: launcher.cText
                selectionColor: launcher.cAccent
                selectedTextColor: launcher.cOnAccent

                onTextChanged: launcher.rebuildResults()
                Keys.forwardTo: [launcher]

                LLabel {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: searchInputField.text === "" && !searchInputField.inputMethodComposing
                    text: {
                        switch (launcher.effectiveMode) {
                        case "commands": return "Type a command…";
                        case "calc": return "Enter a calculation…";
                        case "web": return "Search the web…";
                        default: return "Search apps";
                        }
                    }
                    color: launcher.cSubtext
                    font.pixelSize: 16
                    elide: Text.ElideRight
                }
            }

            Matus.MatusIconButton {
                id: clearSearch
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: 32
                iconSize: 15
                iconName: "close"
                Accessible.name: "Clear search"
                visible: searchInputField.text !== ""
                flat: true
                iconColor: launcher.cSubtext
                hoverIconColor: launcher.cText
                rippleColor: launcher.cAccent
                onClicked: {
                    searchInputField.clear();
                    searchInputField.forceActiveFocus();
                }
            }
        }



        NumberAnimation {
            id: modeExit
            target: resultsList
            property: "opacity"
            to: 0
            duration: 200
            easing.bezierCurve: [0.3, 0, 1, 1, 1, 1]
            onFinished: {
                launcher.applyResults();
                modeEnter.start();
            }
        }
        NumberAnimation {
            id: modeEnter
            target: resultsList
            property: "opacity"
            to: 1
            duration: 200
            easing.bezierCurve: [0, 0, 0, 1, 1, 1]
        }

        // Match the calendar and control center panels over the shared bar blur.
        Rectangle {
            anchors.fill: resultsList
            visible: launcher.glassCards
            radius: 16
            color: Dynamic.Theme.glassCard
        }

        ListView {
            id: resultsList
            property point lastPointerPosition: Qt.point(-1, -1)
            anchors.top: headerBox.bottom
            anchors.topMargin: launcher.sectionGap
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            clip: true
            scale: 0.9 + 0.1 * opacity
            enabled: !modeExit.running
            boundsBehavior: Flickable.StopAtBounds
            model: resultsModel
            currentIndex: 0
            keyNavigationEnabled: false
            spacing: launcher.itemGap
            highlightFollowsCurrentItem: false
            highlight: Rectangle {
                width: resultsList.width
                height: resultsList.currentItem?.height ?? launcher.resultHeight
                y: resultsList.currentItem?.y ?? 0
                radius: 16
                color: launcher.glassCards ? Dynamic.Theme.glassHighest : Qt.alpha(launcher.cText, 0.08)
                Behavior on y {
                    enabled: !resultsList.moving
                    NumberAnimation { duration: 500; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] }
                }
            }
            add: Transition {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] }
            }
            move: Transition {
                NumberAnimation { property: "y"; duration: 500; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 200; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
            }

            ScrollBar.vertical: ScrollBar {
                active: resultsList.moving || resultsList.contentHeight > resultsList.height
                policy: resultsList.contentHeight > resultsList.height
                    ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                width: 4
                contentItem: Rectangle {
                    radius: 2
                    color: Qt.alpha(Dynamic.Theme.text, 0.25)
                }
            }

            delegate: Item {
                id: rowDelegate
                required property int index
                required property var modelData
                width: resultsList.width
                height: isCalcHero ? launcher.calculationHeight : launcher.resultHeight

                readonly property bool isSelected: resultsList.currentIndex === index
                readonly property bool isCalcHero: rowDelegate.modelData.kind === "calc" && rowDelegate.modelData.title !== "Calculator ready" && rowDelegate.modelData.title !== "Invalid expression"

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: rowMouse.pressed ? launcher.cPressed : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Rectangle {
                        id: rowIconSlot
                        x: 12
                        width: 34
                        height: 34
                        radius: 9
                        color: appIconImg.visible ? "transparent"
                            : rowDelegate.isSelected ? Qt.alpha(launcher.cAccent, 0.14)
                            : launcher.cRaised
                        anchors.verticalCenter: parent.verticalCenter
                        z: 2

                        IconImage {
                            id: appIconImg
                            anchors.centerIn: parent
                            width: 33
                            height: 33
                            asynchronous: true
                            visible: rowDelegate.modelData.iconName !== "" && status === Image.Ready
                            source: /youtube[\s_-]*music|ytmusic|ytmdesktop|pear[\s_-]*desktop/i.test(rowDelegate.modelData.title + " " + rowDelegate.modelData.iconName)
                                ? Qt.resolvedUrl("../assets/icons/youtube-music.svg")
                                : rowDelegate.modelData.iconName !== "" ? Quickshell.iconPath(rowDelegate.modelData.iconName, true) : ""
                        }

                        MIcon {
                            anchors.centerIn: parent
                            font.pixelSize: rowDelegate.isCalcHero ? 22 : 19
                            filled: rowDelegate.isSelected || rowDelegate.isCalcHero
                            visible: rowDelegate.modelData.iconName === "" || appIconImg.status !== Image.Ready
                            text: rowDelegate.modelData.glyph !== "" ? rowDelegate.modelData.glyph : "apps"
                            color: rowDelegate.isSelected ? launcher.cOnSelected : launcher.cSubtext
                        }
                    }

                    Column {
                        id: textBlock
                        anchors.left: rowIconSlot.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: favorite.visible ? 46 : 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        z: 2

                        LLabel {
                            width: parent.width
                            text: rowDelegate.modelData.title
                            color: rowDelegate.isSelected ? launcher.cOnSelected : launcher.cText
                            font.pixelSize: rowDelegate.isCalcHero ? 22 : 14
                            weightAxis: 500
                            textFormat: Text.PlainText
                            tabular: rowDelegate.isCalcHero
                            elide: Text.ElideRight
                        }

                        LLabel {
                            width: parent.width
                            text: rowDelegate.modelData.subtitle
                            color: launcher.glassCards ? Qt.alpha(launcher.cText, 0.84) : launcher.cSubtext
                            font.pixelSize: 12
                            textFormat: Text.PlainText
                            weightAxis: 420
                            elide: Text.ElideRight
                            visible: rowDelegate.modelData.subtitle !== ""
                        }
                    }

                }

                MIcon {
                    id: favorite
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: rowDelegate.modelData.kind === "app"
                        && root.appDock.pinnedIds.includes(rowDelegate.modelData.appId)
                    filled: true
                    text: "favorite"
                    font.pixelSize: 18
                    color: launcher.cAccent
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: mouse => {
                        const pointer = rowMouse.mapToGlobal(mouse.x, mouse.y);
                        const previous = resultsList.lastPointerPosition;
                        if (pointer.x === previous.x && pointer.y === previous.y) return;
                        resultsList.lastPointerPosition = pointer;
                        resultsList.currentIndex = index;
                    }
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: event => {
                        if (index < 0 || !resultsModel.get(index) || rowDelegate.modelData.title !== resultsModel.get(index).title) return;
                        if (event.button === Qt.RightButton) {
                            if (rowDelegate.modelData.kind === "app")
                                root.appDock.togglePin(rowDelegate.modelData.appId)
                            return
                        }
                        launcher.activateItem(resultsModel.get(index), index)
                    }
                }
            }

            LLabel {
                anchors.centerIn: parent
                visible: resultsModel.count === 0
                text: launcher.browsing ? "No apps found" : "No results found"
                color: launcher.cSubtext
            }
        }
    }

    Component.onCompleted: applyResults()
}
