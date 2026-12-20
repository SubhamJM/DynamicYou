import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import "../"
import "matusnip" as Matus

FocusScope {
    id: wallModule
    anchors.fill: parent
    focus: true

    property alias wallpaperGrid: wallStrip
    property string lastAppliedWallpaper: ""
    property bool userInteracted: false

    property var presets: []
    readonly property var currentPreset: presets.find(p => p.rawName === Theme.currentThemeName)
    readonly property var tones: currentPreset?.shades ?? []

    Process {
        running: true
        command: ["python3", NotchConfig.scriptsDir + "/theme_scanner.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { wallModule.presets = JSON.parse(text); }
                catch (err) { console.warn("Could not load wallpaper palettes", err); }
            }
        }
    }

    // Master & Filtered Models
    ListModel { id: fullWallpaperModel }
    ListModel { id: displayModel }

    property string sortMode: "recent" // "recent" | "oldest" | "name_asc" | "name_desc" | "shuffle"
    property bool sortOpen: false
    property bool sourcesOpen: false
    property int filterGeneration: 0
    property string customPathDraft: ""
    property string activeScanDir: (Quickshell.env("HOME") || "") + "/Pictures/Wallpapers"
    readonly property string sourceKey: customBrowsePath || ("theme:" + Theme.currentThemeName)
    onSourceKeyChanged: {
        if (!wallModule.initialized) return;
        fullWallpaperModel.clear();
        displayModel.clear();
        wallModule.userInteracted = false;
        wallModule.scanWallpapers(true);
    }
    property bool initialized: false
    readonly property string customBrowsePath: String(Config.options.wallpaperSelector.activePath ?? "")

    readonly property color cAccent: Theme.accent
    readonly property color cOnAccent: Theme.onAccent
    readonly property color cText: Theme.text
    readonly property color cSubtext: Matus.Theming.surfaceVariantOn
    readonly property color cCardBg: Matus.Theming.surfaceContainer
    readonly property color cCardRaised: Matus.Theming.surfaceContainerHigh
    readonly property color cSelected: Matus.Theming.primaryContainer
    readonly property color cOnSelected: Matus.Theming.primaryContainerOn

    readonly property var sortOptions: [
        { mode: "recent", label: "Most Recent", shortLabel: "Recent", icon: "schedule" },
        { mode: "oldest", label: "Oldest First", shortLabel: "Oldest", icon: "history" },
        { mode: "name_asc", label: "Name (A to Z)", shortLabel: "A–Z", icon: "sort_by_alpha" },
        { mode: "name_desc", label: "Name (Z to A)", shortLabel: "Z–A", icon: "sort_by_alpha" },
        { mode: "shuffle", label: "Random / Shuffle", shortLabel: "Shuffle", icon: "shuffle" }
    ]

    readonly property var currentSortOption: {
        for (var i = 0; i < sortOptions.length; i++) {
            if (sortOptions[i].mode === sortMode) return sortOptions[i];
        }
        return sortOptions[0];
    }

    component WLabel: Text {
        property int weightAxis: 440
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(600, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: wallModule.cText
    }

    function normalizeDirectory(path) {
        let normalized = String(path ?? "").trim();
        if (normalized.startsWith("file://")) normalized = decodeURIComponent(normalized.slice(7));
        const home = Quickshell.env("HOME") || "";
        if (normalized === "~") normalized = home;
        else if (normalized.startsWith("~/")) normalized = home + normalized.slice(1);
        if (normalized !== "/") normalized = normalized.replace(/\/+$/, "");
        return normalized;
    }

    function openCustomDirectory(path) {
        const normalized = wallModule.normalizeDirectory(path);
        if (!normalized) return;
        Config.options.wallpaperSelector.activePath = normalized;
        wallModule.customPathDraft = normalized;
        wallModule.sourcesOpen = false;
        wallModule.userInteracted = false;
        wallModule.forceActiveFocus();
    }

    function resetWallpaperFolder() {
        Config.options.wallpaperSelector.activePath = "";
        wallModule.customPathDraft = "";
        wallModule.sourcesOpen = false;
        wallModule.userInteracted = false;
        wallModule.forceActiveFocus();
    }

    function filterWallpapers() {
        const generation = ++wallModule.filterGeneration;
        const selectedPath = wallModule.userInteracted && wallStrip.currentIndex >= 0 && wallStrip.currentIndex < displayModel.count
            ? displayModel.get(wallStrip.currentIndex).path : "";
        displayModel.clear();

        var matched = [];
        var actWall = selectedPath || wallModule.lastAppliedWallpaper;

        for (var i = 0; i < fullWallpaperModel.count; i++) {
            var item = fullWallpaperModel.get(i);
            matched.push({
                "path": item.path,
                "name": item.name,
                "thumb": item.thumb,
                "mtime": item.mtime || 0,
                "temp": item.temp
            });
        }

        if (wallModule.sortMode === "name_asc") {
            matched.sort((a, b) => a.name.localeCompare(b.name));
        } else if (wallModule.sortMode === "name_desc") {
            matched.sort((a, b) => b.name.localeCompare(a.name));
        } else if (wallModule.sortMode === "oldest") {
            matched.sort((a, b) => (a.mtime || 0) - (b.mtime || 0));
        } else if (wallModule.sortMode === "shuffle") {
            for (var s = matched.length - 1; s > 0; s--) {
                var r = Math.floor(Math.random() * (s + 1));
                var tmp = matched[s];
                matched[s] = matched[r];
                matched[r] = tmp;
            }
        } else {
            matched.sort((a, b) => (b.mtime || 0) - (a.mtime || 0));
        }

        var targetIdx = 0;
        for (var m = 0; m < matched.length; m++) {
            displayModel.append(matched[m]);
            if (actWall !== "" && matched[m].path === actWall) {
                targetIdx = m;
            }
        }

        if (displayModel.count > 0 && wallStrip && generation === wallModule.filterGeneration) {
            wallStrip.setIndexImmediate(targetIdx);
        }
    }

    function dismissOrCollapse() {
        if (wallModule.sortOpen || wallModule.sourcesOpen) {
            wallModule.sortOpen = false;
            wallModule.sourcesOpen = false;
            wallModule.forceActiveFocus();
        } else if (typeof root !== "undefined") {
            root.collapseToIdle();
        }
    }

    Keys.onLeftPressed: (event) => {
        wallModule.userInteracted = true;
        if (wallStrip) wallStrip.step(-1);
        event.accepted = true;
    }
    Keys.onRightPressed: (event) => {
        wallModule.userInteracted = true;
        if (wallStrip) wallStrip.step(1);
        event.accepted = true;
    }
    Keys.onUpPressed: (event) => {
        wallModule.userInteracted = true;
        if (wallStrip) wallStrip.step(-1);
        event.accepted = true;
    }
    Keys.onDownPressed: (event) => {
        wallModule.userInteracted = true;
        if (wallStrip) wallStrip.step(1);
        event.accepted = true;
    }
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Home) {
            wallModule.userInteracted = true;
            if (wallStrip && displayModel.count > 0) wallStrip.setIndexImmediate(0);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            wallModule.userInteracted = true;
            if (wallStrip && displayModel.count > 0) wallStrip.setIndexImmediate(displayModel.count - 1);
            event.accepted = true;
        }
    }
    Keys.onSpacePressed: (event) => {
        if (!wallModule.sourcesOpen && wallStrip) wallStrip.activateCurrent();
        event.accepted = true;
    }
    Keys.onReturnPressed: (event) => {
        if (wallStrip) wallStrip.activateCurrent();
        event.accepted = true;
    }
    Keys.onEnterPressed: (event) => {
        if (wallStrip) wallStrip.activateCurrent();
        event.accepted = true;
    }
    Keys.onEscapePressed: (event) => {
        wallModule.dismissOrCollapse();
        event.accepted = true;
    }
    readonly property string appliedTone: Theme.rawThemeColors.scheme_id
        ?? (Theme.rawThemeColors.material_roles ? currentPreset?.savedShade : "Original") ?? "Original"
    property string requestedTone: ""
    readonly property string selectedTone: requestedTone || appliedTone

    function selectTone(label) {
        if (!currentPreset) return;
        requestedTone = label;
        Theme.queueShade(currentPreset.rawName, label);
    }

    Connections {
        target: Theme
        function onPresetApplyFinished(success) {
            if (!success && !Theme.pendingShade) wallModule.requestedTone = "";
        }
        function onRawThemeColorsChanged() {
            if (wallModule.requestedTone === wallModule.appliedTone)
                wallModule.requestedTone = "";
        }
        function onCurrentThemeNameChanged() { wallModule.requestedTone = ""; }
    }

    function cycleTone(event, step) {
        if (sourcesOpen || sortOpen || !tones.length) {
            event.accepted = false;
            return;
        }
        event.accepted = true;
        if (event.isAutoRepeat) return;
        const index = tones.findIndex(t => t.label === selectedTone);
        selectTone(tones[(index + step + tones.length) % tones.length].label);
    }
    Keys.onTabPressed: event => cycleTone(event, (event.modifiers & Qt.ShiftModifier) ? -1 : 1)
    Keys.onBacktabPressed: event => cycleTone(event, -1)

    function loadCachedWallpapers() {
        if (wallModule.customBrowsePath || root.cachedWallpaperTheme !== Theme.currentThemeName) return;
        if (typeof root !== "undefined" && root.cachedWallpapers && root.cachedWallpapers.length > 0) {
            if (root.cachedActiveWallpaper) wallModule.lastAppliedWallpaper = root.cachedActiveWallpaper;
            if (fullWallpaperModel.count === 0) {
                fullWallpaperModel.clear();
                for (var j = 0; j < root.cachedWallpapers.length; j++) {
                    var cItem = root.cachedWallpapers[j];
                    fullWallpaperModel.append({
                        "name": cItem.name || cItem.fileName || "",
                        "path": cItem.path || cItem.filePath || "",
                        "thumb": cItem.thumb || "",
                        "mtime": cItem.mtime || 0,
                        "temp": cItem.temp || false
                    });
                }
                wallModule.filterWallpapers();
            }
        }
    }

    function openPicker() {
        wallModule.userInteracted = false;
        wallModule.sortOpen = false;
        wallModule.sourcesOpen = false;
        if (fullWallpaperModel.count === 0) {
            wallModule.loadCachedWallpapers();
        } else if (wallStrip && displayModel.count > 0) {
            var activeIdx = 0;
            for (var i = 0; i < displayModel.count; i++) {
                if (wallModule.lastAppliedWallpaper !== "" && displayModel.get(i).path === wallModule.lastAppliedWallpaper) {
                    activeIdx = i;
                    break;
                }
            }
            wallStrip.setIndexImmediate(activeIdx);
        }
        wallModule.scanWallpapers(false);
        Qt.callLater(() => wallModule.forceActiveFocus());
    }

    Component.onCompleted: {
        initialized = true;
        wallModule.openPicker();
    }

    onVisibleChanged: {
        if (visible && fullWallpaperModel.count === 0 && !wallpaperScanner.running) {
            wallModule.openPicker();
        }
    }

    Connections {
        target: (typeof root !== "undefined") ? root : null
        function onActiveModeChanged() {
            if (root.activeMode === "wallpaper") {
                wallModule.openPicker();
            } else {
                wallModule.sortOpen = false;
                wallModule.sourcesOpen = false;
            }
        }
    }

    function scanWallpapers(force) {
        if (wallpaperScanner.running) {
            if (force) wallpaperScanner.rescan = true;
            return;
        }
        wallpaperScanner.refreshThumbnails = true;
        wallpaperScanner.running = true;
    }

    Process {
        id: wallpaperScanner
        property bool refreshThumbnails: true
        property bool rescan: false
        command: ["python3", Quickshell.shellPath("scripts/wallpaper_library.py"),
                  Theme.currentThemeName, wallModule.normalizeDirectory(wallModule.customBrowsePath)]
        onExited: {
            if (rescan) {
                rescan = false;
                Qt.callLater(() => wallModule.scanWallpapers(true));
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (wallpaperScanner.rescan || !text.trim()) return;
                const data = JSON.parse(text);
                wallModule.activeScanDir = data.folder;
                const scanned = data.entries;
                const activeFromQuery = data.active;
                if (!wallModule.customBrowsePath) {
                    root.cachedWallpapers = scanned;
                    root.cachedWallpaperTheme = Theme.currentThemeName;
                    root.cachedActiveWallpaper = activeFromQuery;
                }

                var prevActive = wallModule.lastAppliedWallpaper;
                var activeChanged = activeFromQuery !== "" && activeFromQuery !== prevActive;
                if (activeFromQuery !== "") {
                    wallModule.lastAppliedWallpaper = activeFromQuery;
                }

                var samePaths = (scanned.length === fullWallpaperModel.count);
                if (samePaths) {
                    for (var s = 0; s < scanned.length; s++) {
                        if (fullWallpaperModel.get(s).path !== scanned[s].path) {
                            samePaths = false;
                            break;
                        }
                    }
                }

                if (samePaths && fullWallpaperModel.count > 0) {
                    var thumbByPath = {};
                    for (var k = 0; k < scanned.length; k++) {
                        var item = scanned[k];
                        var existing = fullWallpaperModel.get(k);
                        if (existing.thumb !== item.thumb) {
                            fullWallpaperModel.setProperty(k, "thumb", item.thumb);
                        }
                        if (existing.mtime !== item.mtime) {
                            fullWallpaperModel.setProperty(k, "mtime", item.mtime);
                        }
                        thumbByPath[item.path] = item;
                    }
                    for (var d = 0; d < displayModel.count; d++) {
                        var dm = displayModel.get(d);
                        var updated = thumbByPath[dm.path];
                        if (updated && dm.thumb !== updated.thumb) {
                            displayModel.setProperty(d, "thumb", updated.thumb);
                        }
                    }
                    if (activeChanged && !wallModule.userInteracted && wallStrip && displayModel.count > 0) {
                        for (var a = 0; a < displayModel.count; a++) {
                            if (displayModel.get(a).path === activeFromQuery) {
                                wallStrip.setIndexImmediate(a);
                                break;
                            }
                        }
                    }
                } else {
                    fullWallpaperModel.clear();
                    for (var n = 0; n < scanned.length; n++) {
                        fullWallpaperModel.append(scanned[n]);
                    }
                    wallModule.filterWallpapers();
                }

                if (wallpaperScanner.refreshThumbnails && scanned.some(item => !item.thumb))
                    thumbsRunner.running = true;
            }
        }
    }

    Process {
        id: folderChooser
        running: false
        command: [
            "bash", "-c",
            "start_dir=\"$1\"; [ -d \"$start_dir\" ] || start_dir=\"$HOME/Pictures\"; " +
            "if command -v zenity >/dev/null 2>&1; then " +
            "zenity --file-selection --directory --filename=\"$start_dir/\" --title='Select Wallpaper Folder' 2>/dev/null; " +
            "elif command -v kdialog >/dev/null 2>&1; then " +
            "kdialog --title 'Select Wallpaper Folder' --getexistingdirectory \"$start_dir\" 2>/dev/null; fi",
            "sh",
            wallModule.customBrowsePath.length > 0
                ? wallModule.customBrowsePath
                : (Quickshell.env("HOME") || "") + "/Pictures"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const selected = this.text.trim();
                if (selected) wallModule.openCustomDirectory(selected);
            }
        }
    }

    Timer {
        id: thumbsPollTimer
        interval: 2200
        repeat: true
        running: thumbsRunner.running
        onTriggered: {
            if (!wallpaperScanner.running) {
                wallpaperScanner.refreshThumbnails = false;
                wallpaperScanner.running = true;
            }
        }
    }

    Process {
        id: thumbsRunner
        running: false
        command: [
            Quickshell.env("HOME") + "/.config/quickshell/scripts/wallpaper_thumbs.sh",
            wallModule.customBrowsePath || wallModule.activeScanDir || (Quickshell.env("HOME") + "/Pictures/Wallpapers")
        ]
        onExited: {
            if (wallpaperScanner.running) return;
            wallpaperScanner.refreshThumbnails = false;
            wallpaperScanner.running = true;
        }
    }

    function applyWallpaperPath(path: string): void {
        if (!path || Theme.wallpaperApplying) return;
        wallModule.lastAppliedWallpaper = path;
        if (typeof root !== "undefined") {
            root.cachedActiveWallpaper = path;
        }
        Theme.applyWallpaper(path, Theme.effectiveTransition, wallModule.customBrowsePath);
        // Collapse immediately so the full Skwd GPU transition plays unobstructed.
        if (typeof root !== "undefined" && root.activeMode === "wallpaper") {
            root.collapseToIdle();
        }
    }

    component Action: Matus.MatusButton {
        buttonHeight: 32
        size: Matus.MatusButton.Size.S
        iconSize: 17
        textAlignment: Text.AlignHCenter
        customColor: active ? wallModule.cAccent : wallModule.cCardRaised
        customTextColor: active ? wallModule.cOnAccent : wallModule.cText
        Accessible.name: text
        Accessible.role: Accessible.Button
    }

    component Tool: Matus.MatusIconButton {
        buttonSize: 32
        iconSize: 18
        engage: Matus.MatusIconButton.Engage.Leap
        iconFill: active || hovered ? 1 : 0
        clickable: enabled
        opacity: enabled ? 1 : 0.38
        bgColor: active ? wallModule.cAccent : "transparent"
        iconColor: active ? wallModule.cOnAccent : wallModule.cText
        hoverColor: wallModule.cAccent
        hoverIconColor: wallModule.cOnAccent
        rippleColor: wallModule.cOnAccent
        Accessible.role: Accessible.Button
    }

    component KeyHint: Row {
        id: hint
        required property string keys
        required property string action
        spacing: 7
        WLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: hint.keys
            color: wallModule.cAccent
            font.pixelSize: hint.keys === "← →" ? 16 : 12
            weightAxis: 560
        }
        WLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: hint.action
            color: wallModule.cSubtext
            font.pixelSize: 12
        }
    }

    // ==========================================
    // CLEAN OPEN CAROUSEL + THEME-MATCHED FOOTER
    // ==========================================
    Item {
        id: mainContainer
        anchors.fill: parent
        anchors.margins: 14

        Item {
            id: toolbar
            anchors.bottom: hints.top
            anchors.bottomMargin: 11
            anchors.left: parent.left
            anchors.right: parent.right
            height: 32

            Row {
                id: sourceTools
                spacing: 4
                Action {
                    id: folderButton
                    iconName: "folder_open"
                    text: wallModule.customBrowsePath ? "Custom" : wallModule.activeScanDir.split("/").pop()
                    active: wallModule.sourcesOpen || wallModule.customBrowsePath.length > 0
                    Accessible.name: "Wallpaper folder"
                    onClicked: {
                        wallModule.sortOpen = false;
                        wallModule.sourcesOpen = !wallModule.sourcesOpen;
                        if (wallModule.sourcesOpen && customPathInput) {
                            Qt.callLater(() => customPathInput.forceActiveFocus());
                        }
                    }
                }
                Action {
                    iconName: wallModule.currentSortOption.icon
                    text: wallModule.currentSortOption.shortLabel
                    active: wallModule.sortOpen || wallModule.sortMode !== "recent"
                    Accessible.name: "Sort wallpapers"
                    onClicked: {
                        wallModule.sourcesOpen = false;
                        wallModule.sortOpen = !wallModule.sortOpen;
                    }
                }
                Tool {
                    iconName: "donut_large"
                    bgColor: wallModule.cCardRaised
                    Accessible.name: "Switch to radial fan picker"
                    onClicked: {
                        wallModule.sortOpen = false;
                        wallModule.sourcesOpen = false;
                        Prefs.wallPickerStyle = "radial";
                        if (typeof root !== "undefined" && typeof root.openRadialWallpaper === "function") {
                            root.openRadialWallpaper();
                        }
                    }
                }

            }

            Column {
                anchors.centerIn: parent
                width: Math.max(0, toolbar.width - 2 * (Math.max(jumpTools.width, sourceTools.width) + 12))
                spacing: 1
                WLabel {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: wallStrip.activeEntry?.name ?? "No wallpapers"
                    textFormat: Text.PlainText
                    font.pixelSize: 13
                    weightAxis: 540
                    elide: Text.ElideMiddle
                }
                WLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: 11
                    tabular: true
                    color: wallModule.cSubtext
                    text: displayModel.count ? (wallStrip.displayIndex + 1) + "  /  " + displayModel.count : ""
                }
            }

            Row {
                id: jumpTools
                anchors.right: parent.right
                spacing: 4
                Rectangle {
                    height: 32
                    width: nav.width + 6
                    radius: 16
                    color: wallModule.cCardBg
                    Row {
                        id: nav
                        anchors.centerIn: parent
                        spacing: 3
                        Tool {
                            iconName: "first_page"
                            Accessible.name: "First wallpaper"
                            enabled: displayModel.count > 1 && wallStrip.currentIndex > 0
                            onClicked: {
                                wallModule.userInteracted = true;
                                wallStrip.selectIndex(0);
                            }
                        }

                        Tool {
                            iconName: "shuffle"
                            Accessible.name: "Random wallpaper"
                            enabled: displayModel.count > 1
                            onClicked: {
                                const count = displayModel.count;
                                if (count <= 1) return;
                                wallModule.userInteracted = true;
                                wallStrip.selectIndex(Math.floor(Math.random() * count));
                            }
                        }

                        Tool {
                            iconName: "last_page"
                            Accessible.name: "Last wallpaper"
                            enabled: displayModel.count > 1 && wallStrip.currentIndex < displayModel.count - 1
                            onClicked: {
                                wallModule.userInteracted = true;
                                wallStrip.selectIndex(displayModel.count - 1);
                            }
                        }
                    }
                }
                Action {
                    width: 100
                    iconName: "check"
                    text: "Apply"
                    customColor: wallModule.cAccent
                    customTextColor: wallModule.cOnAccent
                    enabled: displayModel.count > 0 && wallStrip.activeEntry !== null && !Theme.wallpaperApplying
                    onClicked: wallStrip.activateCurrent()
                }
            }
        }

        LucidWallpaperStrip {
            id: wallStrip
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: paletteRow.top
            anchors.bottomMargin: 4
            model: displayModel
            heroW: 484
            heroH: 272
            midW: 172
            midH: 214
            itemGap: 12
            live: false
            showCaption: false
            edgeFadeColor: (typeof root !== "undefined" && root.notchSurfaceColor)
                ? root.notchSurfaceColor
                : Matus.Theming.surface
            onInteracted: wallModule.userInteracted = true
            appliedPath: wallModule.lastAppliedWallpaper
            onChosen: (path) => wallModule.applyWallpaperPath(path)
        }

        Row {
            id: paletteRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: toolbar.top
            anchors.bottomMargin: 14
            height: 50
            spacing: 11

            Repeater {
                model: wallModule.tones
                Controls.AbstractButton {
                    id: tone
                    required property var modelData
                    required property int index
                    readonly property var trio: modelData.trio
                    readonly property bool chosen: modelData.label === wallModule.selectedTone
                    width: 50
                    height: 50
                    padding: 0
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus
                    Accessible.name: modelData.label + " palette"
                    Accessible.selected: chosen
                    onClicked: if (!chosen) wallModule.selectTone(modelData.label)
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: Rectangle {
                        radius: width / 2
                        color: "transparent"
                        border.width: tone.chosen ? 2 : 1
                        border.color: tone.chosen ? tone.trio[0] : tone.hovered ? wallModule.cSubtext : "transparent"
                        Behavior on border.color { ColorAnimation { duration: 120 } }
                    }
                    contentItem: Item {
                        Shape {
                            anchors.centerIn: parent
                            width: 40
                            height: 40
                            preferredRendererType: Shape.CurveRenderer
                            scale: tone.down ? 0.93 : tone.hovered ? 1.07 : 1
                            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            ShapePath {
                                strokeWidth: -1
                                fillColor: tone.trio[0]
                                PathAngleArc { centerX: 20; centerY: 20; radiusX: 20; radiusY: 20; startAngle: 180; sweepAngle: 180 }
                                PathLine { x: 0; y: 20 }
                            }
                            ShapePath {
                                strokeWidth: -1
                                fillColor: tone.trio[1]
                                PathAngleArc { centerX: 20; centerY: 20; radiusX: 20; radiusY: 20; startAngle: 90; sweepAngle: 90 }
                                PathLine { x: 20; y: 20 }
                                PathLine { x: 20; y: 40 }
                            }
                            ShapePath {
                                strokeWidth: -1
                                fillColor: tone.trio[2]
                                PathAngleArc { centerX: 20; centerY: 20; radiusX: 20; radiusY: 20; startAngle: 0; sweepAngle: 90 }
                                PathLine { x: 20; y: 20 }
                                PathLine { x: 40; y: 20 }
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: hints
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 29
            Rectangle {
                width: parent.width
                height: 1
                color: Qt.alpha(wallModule.cText, 0.10)
            }
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 18
                spacing: 22
                KeyHint { keys: "← →"; action: "Browse" }
                KeyHint { keys: "Tab"; action: "Next shade" }
                KeyHint { keys: "Shift + Tab"; action: "Previous shade" }
                Item { Layout.fillWidth: true }
                KeyHint { keys: "Enter"; action: "Apply" }
                KeyHint { keys: "Esc"; action: "Close" }
            }
        }

        // Dismiss Overlay for Popovers
        MouseArea {
            anchors.fill: parent
            z: 90
            visible: wallModule.sortOpen || wallModule.sourcesOpen
            onClicked: {
                wallModule.sortOpen = false;
                wallModule.sourcesOpen = false;
                wallModule.forceActiveFocus();
            }
        }

        // Sort Dropdown Popover
        Rectangle {
            id: sortPopover
            z: 100
            anchors.bottom: toolbar.top
            anchors.bottomMargin: 8
            anchors.left: toolbar.left
            anchors.leftMargin: folderButton.width + sourceTools.spacing
            width: 210
            height: sortCol.implicitHeight + 16
            radius: 13
            color: wallModule.cCardRaised
            border.width: 1
            border.color: Qt.alpha(wallModule.cText, 0.08)
            visible: wallModule.sortOpen

            Column {
                id: sortCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 3

                Repeater {
                    model: wallModule.sortOptions
                    delegate: Rectangle {
                        id: sortRowItem
                        required property var modelData
                        readonly property bool active: wallModule.sortMode === modelData.mode

                        width: sortCol.width
                        height: 32
                        radius: 9
                        color: sortRowItem.active ? wallModule.cSelected
                            : (sortRowMa.containsMouse ? Matus.Theming.surfaceContainerHighest : "transparent")
                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Matus.MatusIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: sortRowItem.modelData.icon
                                fill: sortRowItem.active ? 1 : 0
                                font.pixelSize: 15
                                color: sortRowItem.active ? wallModule.cOnSelected : wallModule.cSubtext
                            }

                            WLabel {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: sortRowItem.modelData.label
                                font.pixelSize: 12
                                weightAxis: sortRowItem.active ? 520 : 440
                                color: sortRowItem.active ? wallModule.cOnSelected : wallModule.cText
                            }

                            Matus.MatusIcon {
                                visible: sortRowItem.active
                                Layout.alignment: Qt.AlignVCenter
                                text: "check"
                                font.pixelSize: 15
                                color: wallModule.cOnSelected
                            }
                        }

                        MouseArea {
                            id: sortRowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                wallModule.sortMode = sortRowItem.modelData.mode;
                                wallModule.sortOpen = false;
                                wallModule.filterWallpapers();
                                wallModule.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // Folder Popover
        Rectangle {
            id: folderPopover
            z: 100
            anchors.bottom: toolbar.top
            anchors.bottomMargin: 8
            anchors.left: toolbar.left
            width: 356
            height: folderCol.implicitHeight + 20
            radius: 13
            color: wallModule.cCardRaised
            border.width: 1
            border.color: Qt.alpha(wallModule.cText, 0.08)
            visible: wallModule.sourcesOpen

            Column {
                id: folderCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                RowLayout {
                    width: parent.width
                    spacing: 8

                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        WLabel {
                            text: "Wallpaper folder"
                            font.pixelSize: 13
                            weightAxis: 520
                        }

                        WLabel {
                            width: parent.width
                            elide: Text.ElideMiddle
                            text: wallModule.activeScanDir.replace(Quickshell.env("HOME"), "~")
                            font.pixelSize: 11
                            color: wallModule.cSubtext
                        }
                    }

                    Matus.MatusIconButton {
                        buttonSize: 30
                        iconSize: 16
                        iconName: "folder_open"
                        bgColor: wallModule.cCardBg
                        hoverColor: Qt.alpha(wallModule.cAccent, 0.2)
                        iconColor: wallModule.cText
                        hoverIconColor: wallModule.cText
                        Accessible.name: "Browse wallpaper folder"
                        onClicked: folderChooser.running = true
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 10
                        color: wallModule.cCardBg
                        border.width: 1
                        border.color: customPathInput.activeFocus
                            ? Qt.alpha(wallModule.cAccent, 0.32)
                            : Qt.alpha(wallModule.cText, 0.08)

                        TextInput {
                            id: customPathInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            color: wallModule.cText
                            selectionColor: wallModule.cAccent
                            selectedTextColor: wallModule.cOnAccent
                            text: wallModule.customPathDraft
                            onTextChanged: wallModule.customPathDraft = text
                            onAccepted: wallModule.openCustomDirectory(text)
                            Keys.onEscapePressed: (event) => {
                                wallModule.dismissOrCollapse();
                                event.accepted = true;
                            }

                            WLabel {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: customPathInput.text === ""
                                text: wallModule.customBrowsePath || "Enter a folder path…"
                                font.pixelSize: 12
                                color: wallModule.cSubtext
                                elide: Text.ElideMiddle
                            }
                        }
                    }

                    Action {
                        Layout.preferredWidth: 98
                        Layout.preferredHeight: 32
                        implicitHeight: 32
                        text: "Open"
                        iconName: "arrow_forward"
                        customColor: wallModule.cCardBg
                        enabled: wallModule.customPathDraft.trim().length > 0
                        onClicked: wallModule.openCustomDirectory(wallModule.customPathDraft)
                    }
                }

                Action {
                    width: parent.width
                    implicitHeight: 32
                    iconName: "restart_alt"
                    text: "Reset to theme folder"
                    customColor: wallModule.cCardBg
                    visible: wallModule.customBrowsePath.length > 0
                    onClicked: wallModule.resetWallpaperFolder()
                }
            }
        }
    }
}
