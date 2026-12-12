import QtQuick
import QtQuick.Layouts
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

    // Master & Filtered Models
    ListModel { id: fullWallpaperModel }
    ListModel { id: displayModel }

    property string sortMode: "recent" // "recent" | "oldest" | "name_asc" | "name_desc" | "shuffle"
    property bool sortOpen: false
    property bool sourcesOpen: false
    property int filterGeneration: 0
    property string customPathDraft: ""
    property string activeScanDir: (Quickshell.env("HOME") || "") + "/Pictures/Wallpapers"
    property double _lastScanMs: 0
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
        wallModule.scanWallpapers(true);
        wallModule.forceActiveFocus();
    }

    function resetWallpaperFolder() {
        Config.options.wallpaperSelector.activePath = "";
        wallModule.customPathDraft = "";
        wallModule.sourcesOpen = false;
        wallModule.userInteracted = false;
        wallModule.scanWallpapers(true);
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
    Keys.onTabPressed: (event) => {
        if (typeof root !== "undefined") root.switchMode("theme", true);
        event.accepted = true;
    }

    function loadCachedWallpapers() {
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

    Connections {
        target: Theme
        function onCurrentThemeNameChanged() {
            if (typeof root !== "undefined" && (root.activeMode === "wallpaper" || wallModule.visible)) {
                wallModule.userInteracted = false;
                wallModule.scanWallpapers(true);
            }
        }
    }

    function scanWallpapers(force) {
        const now = Date.now();
        if (!force && (now - wallModule._lastScanMs) < 350 && wallpaperScanner.running)
            return;
        wallModule._lastScanMs = now;
        if (wallpaperScanner.running) wallpaperScanner.running = false;
        Qt.callLater(() => {
            wallpaperScanner.refreshThumbnails = true;
            wallpaperScanner.running = true;
        });
    }

    Process {
        id: wallpaperScanner
        property bool refreshThumbnails: true
        running: false
        command: ["python3", "-c", `
import os, subprocess, sys, urllib.parse

home = os.path.expanduser('~')
theme = (sys.argv[1] if len(sys.argv) > 1 else '').strip()
custom_path_arg = sys.argv[2] if len(sys.argv) > 2 else ''
if not theme or theme.lower() == 'default':
    name_file = os.path.join(home, '.config/active-theme/theme-name.txt')
    if os.path.exists(name_file):
        try:
            with open(name_file, 'r') as f:
                t = f.read().strip()
                if t: theme = t
        except Exception:
            pass

theme_lower = theme.lower()

def normalize_path(value):
    value = os.path.expanduser(str(value or '').strip())
    if value.startswith('file://'):
        value = urllib.parse.unquote(urllib.parse.urlparse(value).path)
    return os.path.abspath(value) if value else ''

custom_path = normalize_path(custom_path_arg)
if custom_path:
    roots = [custom_path]
else:
    theme_candidates = [
        os.path.join(home, f'Pictures/Wallpapers/{theme}'),
        os.path.join(home, f'Pictures/Wallpapers/{theme_lower}'),
    ]
    theme_dir = next((normalize_path(path) for path in theme_candidates if os.path.isdir(path)), '')
    roots = [theme_dir] if theme_dir else [os.path.join(home, 'Pictures/Wallpapers')]
wall_dirs = []
seen_dirs = set()
for candidate in roots:
    candidate = normalize_path(candidate)
    if candidate and candidate not in seen_dirs and os.path.isdir(candidate):
        seen_dirs.add(candidate)
        wall_dirs.append(candidate)

scan_root = wall_dirs[0] if wall_dirs else os.path.join(home, 'Pictures/Wallpapers')
print(f'__SCAN_ROOT__|||{scan_root}')

active_wall = ''
try:
    p = subprocess.run(['awww', 'query'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    for line in p.stdout.splitlines():
        if 'image:' in line.lower():
            active_wall = line.split('image:', 1)[1].strip()
            break
        elif line.strip():
            active_wall = line.strip().split()[-1]
            break
except Exception:
    pass

exts = ('.jpg', '.jpeg', '.png', '.webp', '.mp4', '.webm', '.mkv', '.mov', '.m4v')
files = []
for base in wall_dirs:
    for root_dir, dirs, fnames in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith('.')]
        for fn in fnames:
            if fn.lower().endswith(exts) and not fn.startswith('.'):
                files.append(os.path.join(root_dir, fn))

files_with_mtime = []
saved = os.path.join(home, '.config/active-theme/current-wallpaper.txt')
try:
    with open(saved, encoding='utf-8') as state:
        selected = state.readline().strip()
    if selected and os.path.isfile(selected):
        active_wall = selected
except OSError:
    pass
if not custom_path and active_wall and os.path.isfile(active_wall) and active_wall not in files:
    files.append(active_wall)
for f in set(files):
    if os.path.isfile(f):
        try:
            files_with_mtime.append((f, os.path.getmtime(f)))
        except Exception:
            files_with_mtime.append((f, 0.0))

files_with_mtime.sort(key=lambda entry: (-entry[1], entry[0]))

thumbs_dir = os.path.join(home, '.cache/lucid/wallpaper-thumbs/680x422')
thumbs_map = {}
if os.path.isdir(thumbs_dir):
    try:
        for t in os.listdir(thumbs_dir):
            if t.endswith('.jpg'):
                parts = t.rsplit('-', 1)
                if len(parts) == 2:
                    thumbs_map[parts[0]] = os.path.join(thumbs_dir, t)
    except Exception:
        pass

for f, mtime in files_with_mtime:
    name = os.path.splitext(os.path.basename(f))[0]
    thumb_path = ''
    try:
        st = os.stat(f)
        thumb_path = thumbs_map.get(f'{st.st_ino}-{st.st_size}', '')
    except Exception:
        pass
    print(f'{name}|||{f}|||{thumb_path}|||{active_wall}|||{int(mtime)}')
`, Theme.currentThemeName, wallModule.customBrowsePath]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = this.text.trim();
                var lines = raw === "" ? [] : raw.split("\n");
                var scanned = [];
                var activeFromQuery = "";

                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].split("|||");
                    if (parts.length >= 2 && parts[0] === "__SCAN_ROOT__") {
                        wallModule.activeScanDir = parts[1];
                        continue;
                    }
                    if (parts.length >= 2) {
                        var name = parts[0];
                        var fPath = parts[1];
                        var thumb = parts.length >= 3 ? parts[2] : "";
                        var act = parts.length >= 4 ? parts[3].trim() : "";
                        var mtime = parts.length >= 5 ? parseInt(parts[4]) : 0;
                        if (act !== "") activeFromQuery = act;
                        scanned.push({
                            "name": name,
                            "path": fPath,
                            "thumb": thumb,
                            "mtime": mtime,
                            "temp": false
                        });
                    }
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
                    if (typeof root !== "undefined") {
                        root.cachedWallpapers = scanned;
                        if (activeFromQuery !== "") root.cachedActiveWallpaper = activeFromQuery;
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
                    if (typeof root !== "undefined") {
                        root.cachedWallpapers = scanned;
                        if (activeFromQuery !== "") root.cachedActiveWallpaper = activeFromQuery;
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

    Process {
        id: thumbsRunner
        running: false
        command: [
            Quickshell.env("HOME") + "/.config/quickshell/scripts/wallpaper_thumbs.sh",
            wallModule.customBrowsePath || wallModule.activeScanDir || (Quickshell.env("HOME") + "/Pictures/Wallpapers")
        ]
        onExited: {
            if (wallpaperScanner.running) return;
            for (let i = 0; i < fullWallpaperModel.count; i++) {
                if (!fullWallpaperModel.get(i).thumb) {
                    wallpaperScanner.refreshThumbnails = false;
                    wallpaperScanner.running = true;
                    break;
                }
            }
        }
    }

    Process {
        id: wallpaperApply
        property string selectedPath: ""
        stderr: StdioCollector { id: applyErrors }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                const detail = applyErrors.text.trim().split("\n").pop();
                Quickshell.execDetached(["notify-send", "Could not apply wallpaper",
                    detail || "Check that the selected file is readable."]);
                return;
            }
            wallModule.lastAppliedWallpaper = wallpaperApply.selectedPath;
            if (typeof root !== "undefined") {
                root.cachedActiveWallpaper = wallpaperApply.selectedPath;
                if (root.activeMode === "wallpaper") root.collapseToIdle();
            }
        }
    }

    function applyWallpaperPath(path: string): void {
        if (!path || wallpaperApply.running) return;
        wallpaperApply.selectedPath = path;
        const trans = (Theme.activeTransition && Theme.activeTransition.trim()) || "simple";
        wallpaperApply.command = [
            Quickshell.shellPath("scripts/apply_wallpaper.sh"),
            path,
            trans,
            wallModule.customBrowsePath
        ];
        wallpaperApply.running = true;
    }

    component FooterButton: Controls.Button {
        id: btn
        property bool primary: false
        property bool toggled: false
        property string glyph: ""
        property string trailingGlyph: ""
        property color restBg: Matus.Theming.surfaceContainerHigh
        implicitHeight: 32
        implicitWidth: glyph && !text ? 32 : Math.max(32, btnRow.implicitWidth + 22)
        padding: 0
        topPadding: 0
        bottomPadding: 0
        leftPadding: 0
        rightPadding: 0
        focusPolicy: Qt.NoFocus
        hoverEnabled: true

        contentItem: Item {
            Row {
                id: btnRow
                anchors.centerIn: parent
                spacing: 5

                Matus.MatusIcon {
                    visible: btn.glyph !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: btn.glyph
                    fill: btn.toggled ? 1 : 0
                    font.pixelSize: btn.text === "" ? 17 : 15
                    color: btn.primary && btn.enabled ? wallModule.cOnAccent
                        : btn.toggled ? wallModule.cOnSelected
                        : wallModule.cText
                    opacity: btn.enabled ? 1.0 : 0.42
                }

                WLabel {
                    visible: btn.text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: btn.text
                    font.pixelSize: 12
                    weightAxis: (btn.primary || btn.toggled) ? 520 : 460
                    color: btn.primary && btn.enabled ? wallModule.cOnAccent
                        : btn.toggled ? wallModule.cOnSelected
                        : wallModule.cText
                    opacity: btn.enabled ? 1.0 : 0.42
                }

                Matus.MatusIcon {
                    visible: btn.trailingGlyph !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: btn.trailingGlyph
                    font.pixelSize: 15
                    color: btn.toggled ? wallModule.cOnSelected : wallModule.cSubtext
                    opacity: btn.enabled ? 1.0 : 0.42
                }
            }
        }

        background: Rectangle {
            radius: 10
            color: btn.primary && btn.enabled
                ? (btn.hovered ? Qt.tint(wallModule.cAccent, Qt.alpha(wallModule.cOnAccent, 0.08)) : wallModule.cAccent)
                : btn.toggled
                    ? wallModule.cSelected
                    : (btn.hovered && btn.enabled ? Matus.Theming.surfaceContainerHighest : btn.restBg)
            Behavior on color { ColorAnimation { duration: 130 } }
        }
    }

    // ==========================================
    // CLEAN OPEN CAROUSEL + THEME-MATCHED FOOTER
    // ==========================================
    Item {
        id: mainContainer
        anchors.fill: parent
        anchors.margins: 14

        LucidWallpaperStrip {
            id: wallStrip
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 8
            model: displayModel
            heroW: 412
            heroH: 248
            midW: 204
            midH: 168
            itemGap: 14
            live: false
            showCaption: false
            edgeFadeColor: (typeof root !== "undefined" && root.notchSurfaceColor)
                ? root.notchSurfaceColor
                : Matus.Theming.surface
            onInteracted: wallModule.userInteracted = true
            appliedPath: wallModule.lastAppliedWallpaper
            onChosen: (path) => wallModule.applyWallpaperPath(path)
        }

        Item {
            id: footerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 36

            Row {
                id: jumpTools
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                FooterButton {
                    glyph: "first_page"
                    Accessible.name: "First wallpaper"
                    enabled: displayModel.count > 1 && wallStrip.currentIndex > 0
                    onClicked: {
                        wallModule.userInteracted = true;
                        wallStrip.selectIndex(0);
                    }
                }

                FooterButton {
                    glyph: "shuffle"
                    Accessible.name: "Random wallpaper"
                    enabled: displayModel.count > 1
                    onClicked: {
                        const count = displayModel.count;
                        if (count <= 1) return;
                        wallModule.userInteracted = true;
                        wallStrip.selectIndex(Math.floor(Math.random() * count));
                    }
                }

                FooterButton {
                    glyph: "last_page"
                    Accessible.name: "Last wallpaper"
                    enabled: displayModel.count > 1 && wallStrip.currentIndex < displayModel.count - 1
                    onClicked: {
                        wallModule.userInteracted = true;
                        wallStrip.selectIndex(displayModel.count - 1);
                    }
                }

                Item {
                    width: 12
                    height: 32
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 16
                        color: Qt.alpha(wallModule.cText, 0.16)
                    }
                }
                FooterButton {
                    glyph: "palette"
                    text: "Themes"
                    Accessible.name: "Switch to themes"
                    onClicked: if (typeof root !== "undefined") root.switchMode("theme", true)
                }
            }

            Column {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - 2 * (Math.max(jumpTools.width, sourceTools.width) + 12))
                spacing: 2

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
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: displayModel.count > 0 ? (wallStrip.displayIndex + 1) + "  /  " + displayModel.count : "Choose another folder"
                    font.pixelSize: 11
                    tabular: true
                    color: wallModule.cSubtext
                }
            }

            Row {
                id: sourceTools
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                FooterButton {
                    glyph: wallModule.currentSortOption.icon
                    text: wallModule.currentSortOption.shortLabel
                    trailingGlyph: wallModule.sortOpen ? "expand_more" : "expand_less"
                    toggled: wallModule.sortOpen || wallModule.sortMode !== "recent"
                    Accessible.name: "Sort wallpapers"
                    onClicked: {
                        wallModule.sourcesOpen = false;
                        wallModule.sortOpen = !wallModule.sortOpen;
                    }
                }

                FooterButton {
                    glyph: "folder_open"
                    text: wallModule.customBrowsePath ? "Custom" : "Folder"
                    toggled: wallModule.sourcesOpen || wallModule.customBrowsePath.length > 0
                    Accessible.name: "Wallpaper folder"
                    onClicked: {
                        wallModule.sortOpen = false;
                        wallModule.sourcesOpen = !wallModule.sourcesOpen;
                        if (wallModule.sourcesOpen && customPathInput) {
                            Qt.callLater(() => customPathInput.forceActiveFocus());
                        }
                    }
                }
                FooterButton {
                    glyph: "check"
                    text: "Apply"
                    primary: true
                    enabled: displayModel.count > 0 && wallStrip.activeEntry !== null && !wallpaperApply.running
                    onClicked: wallStrip.activateCurrent()
                }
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

        // Upward Sort Dropdown Popover
        Rectangle {
            id: sortPopover
            z: 100
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 8
            anchors.right: footerBar.right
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

        // Upward Folder Popover
        Rectangle {
            id: folderPopover
            z: 100
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 8
            anchors.right: footerBar.right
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
                            text: wallModule.customBrowsePath || "Using active theme library"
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
                        Layout.preferredHeight: 34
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

                    FooterButton {
                        Layout.preferredWidth: 82
                        Layout.preferredHeight: 34
                        implicitHeight: 34
                        text: "Open"
                        glyph: "arrow_forward"
                        restBg: wallModule.cCardBg
                        enabled: wallModule.customPathDraft.trim().length > 0
                        onClicked: wallModule.openCustomDirectory(wallModule.customPathDraft)
                    }
                }

                FooterButton {
                    width: parent.width
                    implicitHeight: 32
                    glyph: "restart_alt"
                    text: "Reset to theme folder"
                    restBg: wallModule.cCardBg
                    visible: wallModule.customBrowsePath.length > 0
                    onClicked: wallModule.resetWallpaperFolder()
                }
            }
        }
    }
}
