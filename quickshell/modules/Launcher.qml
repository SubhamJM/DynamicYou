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
    readonly property color cCardBg: Dynamic.Theme.m3.surface_container_low
    readonly property color cRaised: Dynamic.Theme.m3.surface_container
    readonly property color cPressed: Dynamic.Theme.m3.surface_container_high
    readonly property color cSelected: Dynamic.Theme.m3.primary_container
    readonly property color cOnSelected: Dynamic.Theme.m3.on_primary_container

    // ========================================================
    // PUBLIC INTERFACES & SHELL COMPATIBILITY CONTRACT
    // ========================================================
    property alias searchInput: searchInputField
    property alias searchWidget: searchWidgetProxy
    property var allApps: (typeof root !== "undefined" && root.cachedApps && root.cachedApps.length > 0) ? root.cachedApps : []

    property string activeMode: "apps" // "apps" | "commands" | "calc" | "web"
    readonly property string effectiveMode: resolveMode(searchInputField.text, activeMode)

    function resolveMode(raw: string, selected: string): string {
        if (raw.startsWith(">")) return "commands";
        if (raw.startsWith("?")) return "web";
        if (raw.startsWith("=")) return "calc";
        return selected;
    }
    readonly property int calculatedCount: resultsModel.count
    readonly property bool browsing: searchInputField.text.trim() === ""
    readonly property int selectedIndex: resultsList.currentIndex
    readonly property int visibleRowLimit: 8

    property real calculatedListHeight: 48
    property var rowRawEntries: []
    readonly property real targetWidth: 520
    readonly property int panelMargin: 14
    readonly property int sectionGap: 8
    readonly property int searchHeight: 44
    readonly property int modeHeight: 38
    readonly property int resultsInset: 4
    readonly property int hintsHeight: 22
    readonly property int resultHeight: 48
    readonly property int calculationHeight: 64
    readonly property real targetHeight: 2 * panelMargin + hintsHeight + searchHeight + modeHeight
        + 3 * sectionGap + calculatedListHeight + 2 * resultsInset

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
        const count = resultsModel.count;
        if (count === 0) return false;
        const next = (selectedIndex + step + count) % count;
        resultsList.currentIndex = next;
        resultsList.positionViewAtIndex(next, ListView.Contain);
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
            searchWidgetProxy.appResults.selectFirst();
        }
        modeReveal.restart();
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
        if (/^[>?=]/.test(query))
            searchInputField.text = query.substring(1);
        launcher.activeMode = mode;
        searchInputField.forceActiveFocus();
    }

    onEffectiveModeChanged: {
        if (resultsList) modeReveal.restart();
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

    function rebuildResults() {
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
                    for (const app of rankedApps(appsList))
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
        var visibleCount = Math.min(launcher.visibleRowLimit, rows.length);
        var measuredH = 0;
        for (var k = 0; k < rows.length; k++) {
            var entry = rows[k];
            rawEntries.push(entry.rawEntry || null);
            var cleanEntry = Object.assign({}, entry);
            delete cleanEntry.rawEntry;
            resultsModel.append(cleanEntry);
            if (k < visibleCount) {
                var hero = entry.kind === "calc" && entry.title !== "Calculator ready" && entry.title !== "Invalid expression";
                measuredH += hero ? launcher.calculationHeight : launcher.resultHeight;
            }
        }
        launcher.rowRawEntries = rawEntries;
        if (rows.length === 0) measuredH = launcher.resultHeight;
        launcher.calculatedListHeight = measuredH;
        if (resultsModel.count > 0) {
            searchWidgetProxy.appResults.selectFirst();
        }
    }

    ListModel {
        id: resultsModel
    }

    component KeyHint: Row {
        id: hint
        required property string shortcut
        required property string label
        spacing: 5

        Rectangle {
            width: keyText.implicitWidth + 10
            height: 18
            anchors.verticalCenter: parent.verticalCenter
            radius: 5
            color: launcher.cCardBg

            LLabel {
                id: keyText
                anchors.centerIn: parent
                text: hint.shortcut
                font.family: "monospace"
                font.pixelSize: 10
            }
        }

        LLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: hint.label
            color: launcher.cSubtext
            font.pixelSize: 11
        }
    }

    Item {
        id: mainContainer
        anchors.fill: parent
        anchors.margins: launcher.panelMargin

        Item {
            id: shortcuts
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: launcher.hintsHeight

            Row {
                anchors.left: parent.left
                anchors.leftMargin: launcher.resultsInset + 1
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                KeyHint { shortcut: "↑↓"; label: "Navigate" }
                KeyHint { shortcut: "Tab"; label: "Switch view" }
            }

            KeyHint {
                anchors.right: parent.right
                anchors.rightMargin: launcher.resultsInset + 1
                anchors.verticalCenter: parent.verticalCenter
                visible: launcher.selectedIndex >= 0 && launcher.selectedIndex < resultsModel.count
                shortcut: "Enter"
                label: {
                    const i = launcher.selectedIndex;
                    if (i < 0 || i >= resultsModel.count) return "Open";
                    return resultsModel.get(i).actionText || "Open";
                }
            }
        }

        Rectangle {
            id: headerBox
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: launcher.searchHeight
            radius: 14
            color: launcher.cRaised
            border.width: 1
            border.color: searchInputField.activeFocus ? Qt.alpha(launcher.cAccent, 0.28)
                : Qt.alpha(launcher.cText, 0.07)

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
                font.variableAxes: ({ "wght": 500 })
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
                        default: return "Search apps…";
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
                buttonSize: 28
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

        Rectangle {
            id: modes
            anchors.top: headerBox.bottom
            anchors.topMargin: launcher.sectionGap
            anchors.left: parent.left
            anchors.right: parent.right
            height: launcher.modeHeight
            radius: 12
            color: launcher.cCardBg

            Row {
                id: modeRow
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3

                Repeater {
                    model: launcher.launcherModes
                    delegate: AbstractButton {
                        id: modeButton
                        required property var modelData
                        readonly property bool selected: launcher.effectiveMode === modelData.id
                        width: (modeRow.width - modeRow.spacing * (launcher.launcherModes.length - 1)) / launcher.launcherModes.length
                        height: modeRow.height
                        hoverEnabled: true
                        focusPolicy: Qt.NoFocus
                        text: modelData.label
                        Accessible.selected: selected
                        onClicked: launcher.selectMode(modelData.id)

                        background: Rectangle {
                            radius: 9
                            color: modeButton.selected ? launcher.cSelected
                                : modeButton.hovered ? launcher.cRaised : "transparent"
                            Behavior on color { ColorAnimation { duration: 130 } }
                        }

                        contentItem: Item {
                            Row {
                                anchors.centerIn: parent
                                spacing: 6

                                MIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modeButton.modelData.icon
                                    font.pixelSize: 14
                                    color: modeButton.selected ? launcher.cOnSelected : launcher.cSubtext
                                }

                                LLabel {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modeButton.text
                                    font.pixelSize: 12
                                    color: modeButton.selected ? launcher.cOnSelected : launcher.cText
                                }
                            }
                        }
                    }
                }
            }
        }

        NumberAnimation {
            id: modeReveal
            target: resultsList
            property: "opacity"
            from: 0.55
            to: 1
            duration: 140
            easing.type: Easing.OutCubic
        }

        Item {
            id: resultsArea
            anchors.top: modes.bottom
            anchors.topMargin: launcher.sectionGap
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: shortcuts.top
            anchors.bottomMargin: launcher.sectionGap
        }

        ListView {
            id: resultsList
            property point lastPointerPosition: Qt.point(-1, -1)
            anchors.fill: resultsArea
            anchors.margins: launcher.resultsInset
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: resultsModel
            currentIndex: 0
            keyNavigationEnabled: false
            highlightMoveDuration: 140
            highlightMoveVelocity: -1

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
                width: resultsList.width
                height: isCalcHero ? launcher.calculationHeight : launcher.resultHeight

                readonly property bool isSelected: resultsList.currentIndex === index
                readonly property bool isCalcHero: model.kind === "calc" && model.title !== "Calculator ready" && model.title !== "Invalid expression"

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 10
                    color: {
                        if (rowDelegate.isSelected)
                            return rowMouse.pressed ? Qt.tint(launcher.cSelected, Qt.alpha(launcher.cOnSelected, 0.12)) : launcher.cSelected;
                        if (rowMouse.pressed)
                            return launcher.cPressed;
                        return "transparent";
                    }
                    Behavior on color {
                        Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                    }

                    Rectangle {
                        id: rowIconSlot
                        x: 10
                        width: 32
                        height: 32
                        radius: 9
                        color: appIconImg.visible ? "transparent"
                            : rowDelegate.isSelected ? Qt.tint(launcher.cSelected, Qt.alpha(launcher.cOnSelected, 0.09))
                            : launcher.cRaised
                        anchors.verticalCenter: parent.verticalCenter
                        z: 2

                        IconImage {
                            id: appIconImg
                            anchors.centerIn: parent
                            width: 27
                            height: 27
                            visible: model.iconName !== "" && status === Image.Ready
                            source: model.iconName !== "" ? Quickshell.iconPath(model.iconName, true) : ""
                        }

                        MIcon {
                            anchors.centerIn: parent
                            font.pixelSize: rowDelegate.isCalcHero ? 22 : 19
                            filled: rowDelegate.isSelected || rowDelegate.isCalcHero
                            visible: model.iconName === "" || appIconImg.status !== Image.Ready
                            text: model.glyph !== "" ? model.glyph : "apps"
                            color: rowDelegate.isSelected ? launcher.cOnSelected : launcher.cSubtext
                        }
                    }

                    Column {
                        id: textBlock
                        anchors.left: rowIconSlot.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        z: 2

                        LLabel {
                            width: parent.width
                            text: model.title
                            color: rowDelegate.isSelected ? launcher.cOnSelected : launcher.cText
                            font.pixelSize: rowDelegate.isCalcHero ? 22 : 14
                            weightAxis: 500
                            textFormat: Text.PlainText
                            tabular: rowDelegate.isCalcHero
                            elide: Text.ElideRight
                        }

                        LLabel {
                            width: parent.width
                            text: model.subtitle
                            color: rowDelegate.isSelected ? Qt.alpha(launcher.cOnSelected, 0.82) : launcher.cSubtext
                            font.pixelSize: 12
                            textFormat: Text.PlainText
                            weightAxis: 420
                            elide: Text.ElideRight
                            visible: model.subtitle !== ""
                        }
                    }

                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 55
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.alpha(launcher.cText, 0.055)
                    visible: index + 1 < resultsModel.count && !rowDelegate.isSelected
                        && resultsList.currentIndex !== index + 1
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
                    onClicked: launcher.activateItem(resultsModel.get(index), index)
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

    Component.onCompleted: rebuildResults()
}
