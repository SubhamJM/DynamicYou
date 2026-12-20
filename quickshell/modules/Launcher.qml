// MatuShell 206e582f, adapted to Dynamic You. GPL-3.0, see licenses/MatuShell.txt.
import "matusnip"
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import qs.services
import "../" as Dynamic
import "lucidlauncher" as Lucid

FocusScope {
    id: launcher
    focus: true
    activeFocusOnTab: true

    width: parent ? parent.width : 620
    height: parent ? parent.height : 500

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
    readonly property int visibleRowLimit: 8

    property real calculatedListHeight: 48
    readonly property var searchApps: allApps.map(app => Object.assign({}, app, {result: appResult(app)}))
    readonly property real targetWidth: 476
    readonly property int panelMargin: 14
    readonly property int resultHeight: 48
    property point lastCursorPos: Qt.point(-1, -1)
    readonly property int calculationHeight: 64
    readonly property color cAccent: Dynamic.Theme.accent
    readonly property color cOnAccent: Dynamic.Theme.onAccent
    readonly property color cText: Dynamic.Theme.text
    readonly property color cSubtext: Dynamic.Theme.subtext
    readonly property bool glassCards: Dynamic.Prefs.modulesGlassEnabled
    readonly property color cRaised: glassCards ? Qt.rgba(
        Dynamic.Theme.text.r * 0.08 + Dynamic.Theme.m3.surface_container.r * 0.92,
        Dynamic.Theme.text.g * 0.08 + Dynamic.Theme.m3.surface_container.g * 0.92,
        Dynamic.Theme.text.b * 0.08 + Dynamic.Theme.m3.surface_container.b * 0.92,
        0.38
    ) : Dynamic.Theme.m3.surface_container
    readonly property color cPressed: glassCards ? Qt.alpha(Dynamic.Theme.text, 0.14) : Dynamic.Theme.m3.surface_container_high
    readonly property color cSelected: Qt.alpha(Dynamic.Theme.accent, 0.12)
    readonly property color cOnSelected: Dynamic.Theme.text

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

    readonly property real targetHeight: 2 * panelMargin + searchInputField.height + 8 + calculatedListHeight

    readonly property var launcherModes: [
        { id: "apps", label: "Apps", icon: "apps" },
        { id: "commands", label: "Commands", icon: "terminal" },
        { id: "calc", label: "Calculator", icon: "calculate" },
        { id: "web", label: "Web", icon: "travel_explore" }
    ]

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
                resultsList.listView.positionViewAtBeginning();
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

        // ScriptModel retains delegates for the same desktop entries as they move.
        resultsModel.values = rows;
        const count = Math.min(visibleRowLimit, rows.length);
        let measured = 0;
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

        TextField {
            id: searchInputField
            focus: true

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 44
            placeholderText: {
                if (launcher.effectiveMode === "commands")
                    return "Type a command…"

                if (launcher.effectiveMode === "calc") return "Enter a calculation…"
                if (launcher.effectiveMode === "web") return "Search the web…"
                return "Search apps…"
            }
            placeholderTextColor: launcher.cSubtext
            color: launcher.cText
            font.family: "Google Sans Flex"
            font.pixelSize: 16
            font.variableAxes: ({ "wght": 500 })
            renderType: Text.NativeRendering
            verticalAlignment: Text.AlignVCenter
            leftPadding: Math.round(14 * Theming.spacingMultiplier)
            rightPadding: clearSearch.visible ? clearSearch.width + 12 : leftPadding
            selectedTextColor: Theming.primaryOn
            selectionColor: Theming.primary
            background: Rectangle {
                radius: 14
                color: launcher.cRaised

                Behavior on color {
                    MatusColorAnim {
                        type: MatusAnim.FastEffects
                    }
                }
            }
            onTextChanged: launcher.rebuildResults()
            Keys.forwardTo: [launcher]

            MatusIconButton {
                id: clearSearch
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: 32
                nudgeOnHover: false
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

        LauncherList {
            id: resultsList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: searchInputField.bottom
            anchors.topMargin: 8
            height: launcher.calculatedListHeight
            maxVisibleItems: launcher.visibleRowLimit
            model: resultsModel
            delegate: ResultRow {
                list: resultsList
            }
            MatusText {
                anchors.centerIn: parent
                visible: resultsModel.count === 0
                text: launcher.browsing ? "No apps found" : "No results found"
                color: Theming.withAlpha(Theming.surfaceOn, Theming.opacityHint)
            }
        }
    }

    component ResultRow: Item {
        id: row

        required property int index
        required property var modelData
        property LauncherList list
        width: row.list ? row.list.width : 0
        height: isCalcHero ? launcher.calculationHeight : launcher.resultHeight

        readonly property bool isSelected: row.list.currentIndex === row.index
        readonly property bool isCalcHero: row.modelData.kind === "calc" && row.modelData.payload !== ""

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 10
            color: {
                if (row.isSelected)
                    return rowMouse.pressed ? Qt.alpha(launcher.cAccent, 0.18) : launcher.cSelected;
                if (rowMouse.pressed)
                    return launcher.cPressed;
                return "transparent";
            }
            Behavior on color {
                MatusColorAnim { type: MatusAnim.FastEffects }
            }
            Rectangle {
                id: rowIconSlot
                x: 10
                width: 32
                height: 32
                radius: 9
                color: appIconImg.visible ? "transparent"
                    : row.isSelected ? Qt.alpha(launcher.cAccent, 0.14)
                    : launcher.cRaised
                anchors.verticalCenter: parent.verticalCenter
                z: 2

                IconImage {
                    id: appIconImg
                    anchors.centerIn: parent
                    width: 27
                    height: 27
                    visible: row.modelData.iconName !== "" && status === Image.Ready
                    source: /youtube[\s_-]*music|ytmusic|ytmdesktop|pear[\s_-]*desktop/i.test(row.modelData.title + " " + row.modelData.iconName)
                        ? Qt.resolvedUrl("../assets/icons/youtube-music.svg")
                        : row.modelData.iconName !== "" ? Quickshell.iconPath(row.modelData.iconName, true) : ""
                }

                MIcon {
                    anchors.centerIn: parent
                    font.pixelSize: row.isCalcHero ? 22 : 19
                    filled: row.isSelected || row.isCalcHero
                    visible: row.modelData.iconName === "" || appIconImg.status !== Image.Ready
                    text: row.modelData.glyph !== "" ? row.modelData.glyph : "apps"
                    color: row.isSelected ? launcher.cOnSelected : launcher.cSubtext
                }
            }

            Column {
                id: textBlock
                anchors.left: rowIconSlot.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 13
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                z: 2

                LLabel {
                    width: parent.width
                    text: row.modelData.title
                    color: row.isSelected ? launcher.cOnSelected : launcher.cText
                    font.pixelSize: row.isCalcHero ? 22 : 14
                    weightAxis: 500
                    textFormat: Text.PlainText
                    tabular: row.isCalcHero
                    elide: Text.ElideRight
                }

                LLabel {
                    width: parent.width
                    text: row.modelData.subtitle
                    color: row.isSelected ? Qt.alpha(launcher.cText, 0.76) : launcher.cSubtext
                    font.pixelSize: 12
                    textFormat: Text.PlainText
                    weightAxis: 420
                    elide: Text.ElideRight
                    visible: row.modelData.subtitle !== ""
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
            visible: row.index + 1 < row.list.count
            opacity: row.isSelected || row.list.currentIndex === row.index + 1 ? 0 : 1
            Behavior on opacity {
                MatusAnim { type: MatusAnim.FastEffects }
            }
        }

        MouseArea {
            id: rowMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.name: row.modelData.title
            Accessible.description: row.modelData.subtitle
            Accessible.role: Accessible.ListItem
            Accessible.selected: row.isSelected
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: event => {
                if (row.index < 0 || resultsModel.get(row.index)?.title !== row.modelData.title) return
                if (event.button === Qt.RightButton) {
                    if (row.modelData.kind === "app") root.appDock.togglePin(row.modelData.appId)
                    return
                }
                if (row.list)
                    row.list.currentIndex = row.index
                launcher.activateItem(row.modelData, row.index)
            }
            onPositionChanged: function (mouse) {
                var globalPos = mapToGlobal(mouse.x, mouse.y)
                if (globalPos.x === launcher.lastCursorPos.x && globalPos.y === launcher.lastCursorPos.y)
                    return
                launcher.lastCursorPos = globalPos
                if (row.list && row.list.currentIndex !== row.index)
                    row.list.currentIndex = row.index
            }
        }
    }

    Component.onCompleted: rebuildResults()
}
