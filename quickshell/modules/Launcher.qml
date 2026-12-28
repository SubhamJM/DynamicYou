// MatuShell 206e582f, adapted to Dynamic You. GPL-3.0, see licenses/MatuShell.txt.
import "matusnip"
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import qs.services
import "../" as Dynamic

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

    readonly property int calculatedCount: resultsModel.count
    readonly property bool browsing: searchInputField.text.trim() === ""
    readonly property int selectedIndex: resultsList.currentIndex
    readonly property int visibleRowLimit: 7

    property real calculatedListHeight: 48
    readonly property var searchApps: allApps
    readonly property real targetWidth: 532
    readonly property int panelMargin: 14
    property real availableWidth: width
    readonly property int resultHeight: 52
    property point lastCursorPos: Qt.point(-1, -1)
    readonly property color cAccent: Dynamic.Theme.accent
    readonly property color cOnAccent: Dynamic.Theme.onAccent
    readonly property color cText: Dynamic.Theme.text
    readonly property color cSubtext: Dynamic.Theme.subtext
    readonly property color cRaised: Dynamic.Theme.glassCard
    readonly property color cPressed: Dynamic.Theme.glassHighest
    readonly property color cSelected: cAccent
    readonly property color cOnSelected: cOnAccent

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
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: launcher.cText
    }

    readonly property real targetHeight: 2 * panelMargin + searchInputField.height + 8 + calculatedListHeight

    readonly property var shortcuts: [
        ["Quick Settings","utility/settings","settings","bar glass dock blur auto hide"],
        ["Control Center","utility","tune","controls volume brightness"],
        ["Wi-Fi","wifi","wifi","internet network wifi ethernet"],
        ["Bluetooth","bluetooth","bluetooth","headphones pairing"],
        ["Hotspot","hotspot","wifi_tethering","tethering"],
        ["Sound mixer","mixer","tune","app volumes audio routing per app volume mixer"],
        ["Audio output","utility/audio","volume_up","speaker sound microphone devices"],
        ["Night Light","utility/nightlight","nightlight","blue light"],
        ["VPN","utility/vpn","vpn_lock","privacy"],
        ["Power & battery","battery","battery_full","charge refresh rate performance"],
        ["Developer dashboard","developer","terminal","dev git repos ports servers tcp"],
        ["Phone link","phone","phonelink","kde connect share files phone ring send"],
        ["Ambient sounds","ambient","nature","rain thunder storm forest birds cafe café fireplace night soundscape sleep ambient sounds"],
        ["Identify music","recognize","graphic_eq","songrec shazam recognize song music recognition"],
        ["Focus profiles","profiles","workspaces","layouts"],
        ["Live crop","liveCrop","crop_free","window region pin peek"],
        ["Scrolling screenshot","scrollShot","unfold_more","long capture page stitch screen"],
        ["Workspace overview","overview","view_carousel","windows switcher"],
        ["Themes","theme","palette","appearance colours colors"],
        ["Wallpapers","wallpaper","wallpaper","background"],
        ["Notifications","notifications","notifications","history"],
        ["Notepad","notes","edit_note","tasks notes scratchpad"],
        ["Task Manager","taskmanager","monitoring","processes memory cpu"],
        ["Calendar","calendar/calendar","calendar_month","reminders"],
        ["Weather","calendar/today","partly_cloudy_day","forecast today"],
        ["Timer","calendar/timer","hourglass_top","pomodoro"],
        ["Stopwatch","calendar/stopwatch","timer","laps"],
        ["World clock","calendar/world","public","time zones"],
        ["Media player","music","music_note","music playback"],
        ["Annotate screen","annotate","draw","draw highlight pen live ink desktop"],
        ["Screen recorder","recorder","videocam","record video"],
        ["Keyboard shortcuts","cheatsheet","keyboard","keybinds"],
        ["Translate","translate","translate","translation"],
        ["Extract text","imageText","document_scanner","ocr"],
        ["Device hub","deviceHub","devices","phone"],
        ["File shelf","shelf","shelves","drag drop"]
    ].map(s => ({kind:"setting", title:s[0], payload:s[1], glyph:s[2], iconName:"",
        subtitle:"Dynamic You", actionText:"Open", keywords:(s[0]+" "+s[3]).toLowerCase()}))

    readonly property string providerScript: Quickshell.shellPath("scripts/launcher_search.py")
    property var localRows: []
    property string localKey: ""
    property string providerError: ""
    // Keep one object across keystrokes so the delegate never leaves the list.
    readonly property var webRow: ({
        kind: "web", key: "web", title: "Search the web", subtitle: "",
        payload: "", exec: "", iconName: "", glyph: "travel_explore",
        actionText: "Search", rawEntry: null
    })
    readonly property string query: searchInputField.text.trim()
    function canSearchWeb(text: string): bool {
        return text.length > 0 && !isLocalPath(text)
    }
    property bool waitingEnter: false
    property bool moved: false
    function isLocalPath(q: string): bool {
        return q === "~" || q.includes("/")
    }
    readonly property string wanted: {
        const q = searchInputField.text.trim()
        return q.length >= 2 || isLocalPath(q) ? q : ""
    }
    readonly property bool pending: !!wanted && localKey !== wanted
    onWantedChanged: {
        providerDelay.stop()
        providerError = ""
        localKey = ""
        localRows = []
        if (wanted) providerDelay.restart()

    }
    Timer {
        id: providerDelay
        interval: 60
        onTriggered: {
            if (!launcher.pending || provider.running) return
            provider.key = launcher.wanted
            provider.command = ["python3", launcher.providerScript]
            provider.running = true
        }
    }
    Process {
        id: provider
        property string key
        stdinEnabled: true
        onStarted: write(key + "\n")
        stdout: StdioCollector { id: output }
        onExited: (code, status) => {
            if (key !== launcher.wanted) {
                if (launcher.pending) providerDelay.restart()
                return
            }
            try {
                launcher.localRows = JSON.parse(output.text)
            } catch (err) {
                launcher.localRows = []
                launcher.providerError = "Search unavailable"
            }
            launcher.localKey = key
            launcher.rebuildResults(true)
            if (launcher.waitingEnter) {
                launcher.waitingEnter = false
                if (!launcher.providerError && launcher.visible && root.activeMode === "launcher") launcher.activateSelected()
            }
        }
    }


    Timer {
        id: filterDelay
        interval: 60
        onTriggered: launcher.rebuildResults()
    }

    function flushFilter() {
        if (!filterDelay.running) return;
        filterDelay.stop();
        rebuildResults();
    }

    function refreshQuery() {
        waitingEnter = false
        moved = false
        // textChanged can fire before derived bindings reflect the new text.
        const current = searchInputField.text.trim()
        if (!current || canSearchWeb(current) !== (resultsModel.get(0)?.kind === "web")) {
            filterDelay.stop()
            rebuildResults()
        } else filterDelay.restart()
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
                resultsList.currentIndex = !resultsModel.count ? -1
                    : resultsModel.count > 1 && resultsModel.get(0).kind === "web" ? 1 : 0;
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
        flushFilter();
        moved = true; waitingEnter = false;
        const count = resultsModel.count;
        if (count === 0) return false;
        const next = (selectedIndex + step + count) % count;
        resultsList.currentIndex = next;
        resultsList.positionViewAtIndex(next, ListView.Contain);
        return true;
    }

    function activateSelected(): bool {
        flushFilter();
        if (pending && resultsModel.count === 0) {
            waitingEnter = true;
            return true;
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
        if (k === "web") {
            if (!launcher.canSearchWeb(launcher.query)) return false;
            Qt.openUrlExternally("https://www.google.com/search?q=" + encodeURIComponent(launcher.query));
        } else if (k === "setting") {
            const [page, section] = row.payload.split("/");
            if (page === "utility") root.openUtility(section || "", true);
            else if (page === "calendar") root.openClockTab(section);
            else if (page === "annotate") root.toggleAnnotation();
            else if (page === "overview") root.showWorkspaceOverview();
            else root.switchMode(page, true);
            return true;
        } else if (k === "file") {
            Quickshell.execDetached(["kitty", "--class", "yazi", "-e", "yazi", row.payload]);
        } else if (k === "app") {
            if (rawEntry && typeof rawEntry.execute === "function") {
                rawEntry.execute();
            } else if (row.exec && row.exec !== "") {
                Quickshell.execDetached(["sh", "-c", row.exec]);
            } else {
                return false;
            }
            AppUsage.recordLaunch(row.appId);
        } else if (k === "wallhaven" || k === "pixiv") {
            searchInputField.clear();
            if (typeof root !== "undefined" && typeof root.switchMode === "function") {
                root.switchMode(k, true);
            }
            return true;
        }

        collapse();
        return true;
    }

    function collapse() {
        waitingEnter = false;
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

    Keys.onEscapePressed: collapse()
    Keys.onDownPressed: navDown()
    Keys.onUpPressed: navUp()

    Keys.onReturnPressed: activateSelected()
    Keys.onEnterPressed: activateSelected()

    Keys.onTabPressed: navDown()
    Keys.onBacktabPressed: navUp()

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

    Connections {
        target: AppUsage
        function onLaunchDataChanged() {
            if (launcher.browsing)
                launcher.rebuildResults();
        }
    }

    // ========================================================
    // SEARCH & FILTER LOGIC
    // ========================================================
    function matchScore(app, q) {
        var name = app.searchName;
        if (name.indexOf(q) === 0) return 100;
        if (name.indexOf(" " + q) !== -1) return 90;
        if (name.indexOf(q) !== -1) return 80;

        if (app.initials && app.initials.indexOf(q) === 0) return 70;
        if (app.searchComment.indexOf(q) !== -1) return 50;
        if (app.searchExec.indexOf(q) !== -1) return 40;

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

    function rebuildResults(preserve = false): void {
        var raw = searchInputField.text;
        var trimmed = raw.trim();
        var q = trimmed.toLowerCase();
        const local = trimmed && launcher.localKey === trimmed ? launcher.localRows : [];
        let rows = [];

        if (["pix", "pixi", "pixiv"].includes(q)) {
            rows.push({
                kind: "pixiv", title: "Pixiv", subtitle: "Browse illustrations and wallpapers",
                payload: "pixiv", exec: "", iconName: "", glyph: "palette",
                actionText: "Open", rawEntry: null
            });
        }

        // 1.5. Wallhaven Online Wallpapers Quick-Action
        if (q.includes("wallhaven")) {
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

        if (!launcher.isLocalPath(q)) {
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

        }

        const words = q.split(/\s+/);
        const settings = launcher.shortcuts.filter(r => words.every(w => r.keywords.includes(w)))
            .sort((a,b) => Number(b.title.toLowerCase().startsWith(q)) - Number(a.title.toLowerCase().startsWith(q)));
        if (launcher.isLocalPath(q)) {
            rows = local;
        } else if (q) {
            const apps = rows;
            const normalized = q.replace(/[ -]/g, "");
            const best = settings.filter(r => r.title.toLowerCase().replace(/[ -]/g, "") === normalized
                || (q.length >= 3 && r.keywords.split(" ").includes(q)));
            const more = settings.filter(r => !best.includes(r));
            const exact = local.filter(r => r.title.toLowerCase() === q);
            const files = local.filter(r => !exact.includes(r));
            // The async file provider must not displace the primary app or shortcut.
            rows = [...best, ...apps.slice(0,1), ...more.slice(0,2), ...apps.slice(1,3),
                    ...exact, ...files.slice(0,3), ...apps.slice(3), ...more.slice(2), ...files.slice(3,8)];
        }
        if (launcher.canSearchWeb(trimmed)) rows.unshift(launcher.webRow);
        const prior = preserve && launcher.moved ? resultsModel.get(launcher.selectedIndex) : null;
        // ScriptModel retains delegates for the same desktop entries as they move.
        const seen = new Set();
        const unique = [];
        for (const row of rows) {
            const identity = row.kind === "app" ? (row.appId || row.title + ":" + row.payload) : row.payload;
            const key = row.kind === "web" ? "web" : row.kind + ":" + identity;
            if (seen.has(key)) continue;
            seen.add(key);
            if (row.key !== key) row.key = key;
            unique.push(row);
        }
        resultsModel.values = unique;
        rows = unique;
        const count = Math.min(visibleRowLimit, rows.length);
        launcher.calculatedListHeight = Math.max(1, count) * resultHeight;
        const previousIndex = prior ? rows.findIndex(r => r.kind === prior.kind && r.title === prior.title && r.payload === prior.payload) : -1;
        if (previousIndex >= 0) {
            resultsList.currentIndex = previousIndex;
            resultsList.positionViewAtIndex(previousIndex, ListView.Contain);
        } else searchWidgetProxy.appResults.selectFirst();
    }

    ScriptModel {
        id: resultsModel
        objectProp: "key"
        comparisonMode: ObjectComparison.Identity
        readonly property int count: values.length
        function get(i: int): var { return values[i]; }
    }

    Item {
        id: mainContainer
        // Follow the island edges at native text size, including interrupted opens.
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: launcher.panelMargin
        width: Math.max(0, Math.min(parent.width, launcher.availableWidth) - 2 * launcher.panelMargin)
        height: Math.max(0, parent.height - 2 * launcher.panelMargin)

        TextField {
            id: searchInputField
            focus: true

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 44
            placeholderText: "Search apps, files and settings…"
            placeholderTextColor: launcher.cSubtext
            color: launcher.cText
            font.family: "Google Sans Flex"
            font.pixelSize: 16
            font.variableAxes: ({ "wght": 500 })
            renderType: Text.NativeRendering
            verticalAlignment: Text.AlignVCenter
            leftPadding: 43
            rightPadding: 12 + (clearSearch.visible ? 34 : 0)
            selectedTextColor: Theming.primaryOn
            selectionColor: Theming.primary
            background: Rectangle {
                radius: height/2
                color: launcher.cRaised
            }
            MIcon {
                anchors.left: parent.left
                anchors.leftMargin: 13
                anchors.verticalCenter: parent.verticalCenter
                text: "search"
                font.pixelSize: 19
                color: launcher.cSubtext
            }
            onTextChanged: launcher.refreshQuery()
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
            rowHeight: launcher.resultHeight
            // Fade with the shell width only. Filtering changes height, never opacity.
            opacity: Math.min(1, Math.max(0, (launcher.availableWidth / Math.max(1, launcher.width) - 0.68) / 0.30))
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
                text: launcher.pending ? "Searching…" : launcher.providerError || "No results found"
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
        height: launcher.resultHeight

        readonly property bool isSelected: row.list.currentIndex === row.index

        // Adapted from MatuShell's connected LauncherRowBackground.
        ListView.onPooled: surface.animate = false
        ListView.onReused: {
            row.opacity = 1
            surface.animate = false
            Qt.callLater(() => surface.animate = true)
        }
        Rectangle {
            id: surface
            property bool animate: true
            readonly property int current: row.list?.currentIndex ?? -1
            anchors.fill: parent
            anchors.topMargin: 1
            anchors.bottomMargin: 1
            topLeftRadius: row.isSelected || row.index === 0 || current === row.index-1 ? 15 : 5
            topRightRadius: topLeftRadius
            bottomLeftRadius: row.isSelected || row.index === resultsModel.count-1 || current === row.index+1 ? 15 : 5
            bottomRightRadius: bottomLeftRadius
            color: row.isSelected ? launcher.cSelected : rowMouse.pressed ? launcher.cPressed : launcher.cRaised
            Behavior on color { enabled: surface.animate; MatusColorAnim { type: MatusAnim.FastEffects } }
            Behavior on topLeftRadius { enabled: surface.animate; MatusAnim { type: MatusAnim.FastSpatial } }
            Behavior on bottomLeftRadius { enabled: surface.animate; MatusAnim { type: MatusAnim.FastSpatial } }
            LLabel {
                id: actionHint
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.kind === "app" ? (row.isSelected ? "↵" : "") : row.modelData.actionText || ""
                color: row.isSelected ? launcher.cOnSelected : launcher.cSubtext
                font.pixelSize: row.modelData.kind === "app" ? 17 : 12
                weightAxis: 500
            }
            Rectangle {
                id: rowIconSlot
                x: 10
                width: 32
                height: 32
                radius: 9
                color: appIconImg.visible ? "transparent"
                    : row.isSelected ? Qt.alpha(launcher.cOnSelected, 0.08)
                    : launcher.cRaised
                anchors.verticalCenter: parent.verticalCenter
                z: 2

                IconImage {
                    id: appIconImg
                    anchors.centerIn: parent
                    width: 27
                    height: 27
                    visible: row.modelData.iconName !== "" && status === Image.Ready
                    source: row.modelData.kind === "app" && /youtube[\s_-]*music|ytmusic|ytmdesktop|pear[\s_-]*desktop/i.test(row.modelData.title + " " + row.modelData.iconName)
                        ? Qt.resolvedUrl("../assets/icons/youtube-music.svg")
                        : row.modelData.iconName !== "" ? Quickshell.iconPath(row.modelData.iconName, true) : ""
                }

                MIcon {
                    anchors.centerIn: parent
                    font.pixelSize: 19
                    filled: row.isSelected
                    visible: row.modelData.iconName === "" || appIconImg.status !== Image.Ready
                    text: row.modelData.glyph !== "" ? row.modelData.glyph : "apps"
                    color: row.isSelected ? launcher.cOnSelected : launcher.cSubtext
                }
            }

            Column {
                id: textBlock
                anchors.left: rowIconSlot.right
                anchors.leftMargin: 12
                anchors.right: actionHint.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                z: 2

                LLabel {
                    width: parent.width
                    text: row.modelData.title
                    color: row.isSelected ? launcher.cOnSelected : launcher.cText
                    font.pixelSize: 14
                    weightAxis: 560
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }

                LLabel {
                    width: parent.width
                    text: row.modelData.kind === "web" ? launcher.query : row.modelData.subtitle
                    color: row.isSelected ? Qt.alpha(launcher.cOnSelected, 0.81) : launcher.cSubtext
                    font.pixelSize: 12
                    textFormat: Text.PlainText
                    weightAxis: 420
                    elide: Text.ElideRight
                    visible: text !== ""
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
            visible: row.index + 1 < row.list.count && row.y + row.height < row.list.contentY + row.list.height - 1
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
                if ((filterDelay.running && row.modelData.kind !== "web") || row.index < 0 || resultsModel.get(row.index)?.key !== row.modelData.key) return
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
                launcher.moved = true; launcher.waitingEnter = false
                if (row.list && row.list.currentIndex !== row.index)
                    row.list.currentIndex = row.index
            }
        }
    }

    Component.onCompleted: rebuildResults()
}
