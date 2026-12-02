import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.lucidui
import qs.luciddocks
import qs.lucidprefs as LP
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

FocusScope {
    id: wallModule
    anchors.fill: parent
    focus: true
    Keys.forwardTo: (searchInput) ? [searchInput] : []

    property alias searchInput: searchInput
    property string lastAppliedWallpaper: ""
    property string searchText: ""
    property bool userInteracted: false
    property alias wallpaperGrid: wallStrip

    // Master Wallpaper Model (all discovered wallpapers)
    ListModel { id: fullWallpaperModel }

    // Display Model (filtered by search input)
    ListModel { id: displayModel }

    property string sortMode: "recent" // "recent" (default) | "oldest" | "name_asc" | "name_desc" | "shuffle"
    property bool liveOnly: false
    property bool optionsOpen: false
    property bool sourcesOpen: false
    property int filterGeneration: 0
    property string customPathDraft: ""
    readonly property string customBrowsePath: String(Config.options.wallpaperSelector.activePath ?? "")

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
        wallModule.userInteracted = false;
        wallModule.scanWallpapers();
    }

    function resetWallpaperFolder() {
        Config.options.wallpaperSelector.activePath = "";
        wallModule.customPathDraft = "";
        wallModule.userInteracted = false;
        wallModule.scanWallpapers();
    }

    function filterWallpapers() {
        const generation = ++wallModule.filterGeneration;
        const selectedPath = wallModule.userInteracted && wallStrip.currentIndex >= 0 && wallStrip.currentIndex < displayModel.count
            ? displayModel.get(wallStrip.currentIndex).path : "";
        displayModel.clear();
        var q = wallModule.searchText.trim().toLowerCase();
        if (q.startsWith(">wallpaper")) {
            q = q.substring(10).trim();
        } else if (q.startsWith(">")) {
            q = q.substring(1).trim();
        }

        var matched = [];
        var actWall = selectedPath || wallModule.lastAppliedWallpaper;

        for (var i = 0; i < fullWallpaperModel.count; i++) {
            var item = fullWallpaperModel.get(i);
            if (wallModule.liveOnly && !/\.(mp4|webm|mkv|mov|m4v)$/i.test(item.path)) continue;
            if (q === "" || item.name.toLowerCase().indexOf(q) !== -1 || item.path.toLowerCase().indexOf(q) !== -1) {
                matched.push({
                    "path": item.path,
                    "name": item.name,
                    "thumb": item.thumb,
                    "mtime": item.mtime || 0,
                    "temp": item.temp
                });
            }
        }

        // Apply selected sort mode (Recent by default)
        if (wallModule.sortMode === "name_asc") {
            matched.sort(function(a, b) {
                return a.name.localeCompare(b.name);
            });
        } else if (wallModule.sortMode === "name_desc") {
            matched.sort(function(a, b) {
                return b.name.localeCompare(a.name);
            });
        } else if (wallModule.sortMode === "oldest") {
            matched.sort(function(a, b) {
                return (a.mtime || 0) - (b.mtime || 0);
            });
        } else if (wallModule.sortMode === "shuffle") {
            for (var s = matched.length - 1; s > 0; s--) {
                var r = Math.floor(Math.random() * (s + 1));
                var tmp = matched[s];
                matched[s] = matched[r];
                matched[r] = tmp;
            }
        } else {
            // "recent" (default): most recent file modification time descending
            matched.sort(function(a, b) {
                return (b.mtime || 0) - (a.mtime || 0);
            });
        }

        var targetIdx = 0;
        for (var m = 0; m < matched.length; m++) {
            displayModel.append(matched[m]);
            if (actWall !== "" && matched[m].path === actWall) {
                targetIdx = m;
            }
        }

        if (displayModel.count > 0 && wallStrip) {
            wallStrip.setIndexImmediate(targetIdx);
        }
    }

    onSearchTextChanged: filterWallpapers()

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
        if (wallStrip) wallStrip.activateCurrent();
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
        if (typeof root !== "undefined") root.collapseToIdle();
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
        wallModule.optionsOpen = false;
        wallModule.sourcesOpen = false;
        if (wallModule.searchText !== "") wallModule.searchText = "";
        if (searchInput && searchInput.text !== "") searchInput.text = "";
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
        wallModule.scanWallpapers();
        Qt.callLater(() => {
            if (searchInput) searchInput.forceActiveFocus();
        });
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
                wallModule.optionsOpen = false;
            }
        }
    }

    Connections {
        target: Theme
        function onCurrentThemeNameChanged() {
            if (typeof root !== "undefined" && (root.activeMode === "wallpaper" || wallModule.visible)) {
                wallModule.userInteracted = false;
                wallModule.scanWallpapers();
            }
        }
    }

    function scanWallpapers() {
        if (wallpaperScanner.running) wallpaperScanner.running = false;
        Qt.callLater(() => {
            wallpaperScanner.refreshThumbnails = true;
            wallpaperScanner.running = true;
        });
    }

    // Background Wallpaper Scanner Process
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

# Browse the selected folder until Reset returns to the active theme source.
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

# Get current active wallpaper path from awww query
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

# Default sort: most recent first (mtime descending)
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

                // Compare paths in-order so opening scans do not wipe & rebuild identical models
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

    // Use the asynchronous desktop folder chooser instead of QtQuick.Dialogs,
    // which can block layer-shell popups on some Wayland setups.
    Process {
        id: folderChooser
        running: false
        command: [
            "bash", "-c",
            "start_dir=\"$1\"; [ -d \"$start_dir\" ] || start_dir=\"$HOME/Pictures\"; " +
            "if command -v zenity >/dev/null 2>&1; then " +
            "zenity --file-selection --directory --filename=\"$start_dir/\" --title='Add Wallpaper Folder' 2>/dev/null; " +
            "elif command -v kdialog >/dev/null 2>&1; then " +
            "kdialog --title 'Add Wallpaper Folder' --getexistingdirectory \"$start_dir\" 2>/dev/null; fi",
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

    // Background process to generate missing recursive thumbnails (including live videos)
    Process {
        id: thumbsRunner
        running: false
        command: [
            Quickshell.env("HOME") + "/.config/quickshell/scripts/wallpaper_thumbs.sh",
            wallModule.customBrowsePath || Quickshell.env("HOME") + "/Pictures/Wallpapers"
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

    // ==========================================
    // UI LAYOUT (Authentic Shell Layout with Top Controls)
    // ==========================================
    Item {
        anchors.fill: parent

        // ------------------------------------------
        // Wallpaper toolbar
        // ------------------------------------------
        RowLayout {
            id: topHeaderBar
            anchors.top: parent.top
            anchors.topMargin: 14
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            height: 32
            spacing: 8
            z: 20

            readonly property color ctrlSurface: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 17
                    iconName: "arrow_back"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: topHeaderBar.ctrlSurface
                    hoverColor: Qt.alpha(Theme.accent, 0.22)
                    iconColor: Theme.alpha(Theme.text, 0.85)
                    hoverIconColor: Theme.text
                    rippleColor: Theme.accent
                    onClicked: {
                        if (typeof root !== "undefined") root.collapseToIdle();
                    }
                }

                Text {
                    text: "Wallpapers"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    font.variableAxes: ({ "wght": 480 })
                    renderType: Text.QtRendering
                    font.hintingPreference: Font.PreferNoHinting
                    color: Theme.text
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                id: searchBar
                Layout.fillWidth: true
                Layout.minimumWidth: 108
                Layout.preferredWidth: 380
                Layout.maximumWidth: 400
                Layout.preferredHeight: 32
                radius: 9
                color: searchInput.activeFocus ? Theme.surfaceHighest : Theme.surfaceHigh

                Behavior on color { ColorAnimation { duration: 140 } }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    cursorShape: Qt.IBeamCursor
                    onClicked: {
                        if (searchInput) searchInput.forceActiveFocus();
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 4
                    spacing: 6

                    Text {
                        text: "search"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 16
                        font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        font.hintingPreference: Font.PreferNoHinting
                        color: searchInput.activeFocus ? Theme.accent : Qt.alpha(Theme.text, 0.48)
                    }

                    // Input + Ghost Placeholder Container
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            elide: Text.ElideRight
                            visible: searchInput.text === ""
                            text: "Search wallpapers…"
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.Normal
                            font.variableAxes: ({ "wght": 430 })
                            renderType: Text.QtRendering
                            font.hintingPreference: Font.PreferNoHinting
                            color: Qt.alpha(Theme.text, 0.42)
                        }

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.Normal
                            renderType: Text.QtRendering
                            font.hintingPreference: Font.PreferNoHinting
                            color: Theme.text
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.onAccent
                            clip: true
                            text: wallModule.searchText
                            onTextChanged: {
                                var t = text.trim().toLowerCase();
                                if (t === ">theme" || t === ">themes") {
                                    if (typeof root !== "undefined") root.switchMode("theme", true);
                                    return;
                                }
                                if (wallModule.searchText !== text) {
                                    wallModule.searchText = text;
                                }
                            }

                            Keys.onTabPressed: (event) => {
                                if (typeof root !== "undefined") root.switchMode("theme", true);
                                event.accepted = true;
                            }

                            Keys.onLeftPressed: (event) => {
                                if (cursorPosition === 0) {
                                    if (wallStrip) wallStrip.step(-1);
                                    event.accepted = true;
                                }
                            }
                            Keys.onRightPressed: (event) => {
                                if (cursorPosition === text.length) {
                                    if (wallStrip) wallStrip.step(1);
                                    event.accepted = true;
                                }
                            }
                            Keys.onUpPressed: (event) => {
                                if (wallStrip) wallStrip.step(-1);
                                event.accepted = true;
                            }
                            Keys.onDownPressed: (event) => {
                                if (wallStrip) wallStrip.step(1);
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
                                if (searchInput.text !== "") {
                                    searchInput.text = "";
                                } else if (typeof root !== "undefined") {
                                    root.collapseToIdle();
                                }
                                event.accepted = true;
                            }
                        }
                    }

                    // Clear button when text present
                    Matus.MatusIconButton {
                        visible: searchInput.text !== ""
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        buttonSize: 26
                        iconSize: 14
                        iconName: "close"
                        flat: true
                        iconColor: Theme.subtext
                        hoverIconColor: Theme.text
                        onClicked: {
                            searchInput.text = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            MatusCtrl.MatusExpressiveButton {
                Layout.preferredHeight: 32
                buttonHeight: 32
                fixedRounding: true
                fixedRadius: 9
                horizontalPadding: 10
                fontSize: 12
                iconSize: 16
                iconName: wallModule.liveOnly ? "play_circle" : "tune"
                text: "Options"
                active: wallModule.optionsOpen || wallModule.liveOnly || wallModule.customBrowsePath.length > 0
                accentColor: Theme.accent
                onAccentColor: Theme.onAccent
                inactiveColor: topHeaderBar.ctrlSurface
                Accessible.name: "Wallpaper options"
                onClicked: wallModule.optionsOpen = !wallModule.optionsOpen
            }
        }

        // ------------------------------------------
        // Transparent Dismiss Overlay
        // ------------------------------------------
        MouseArea {
            anchors.fill: parent
            z: 90
            visible: wallModule.optionsOpen
            onClicked: wallModule.optionsOpen = false
        }

        // ------------------------------------------
        // Wallpaper options
        // ------------------------------------------
        Rectangle {
            id: optionsCard
            z: 100
            anchors.top: topHeaderBar.bottom
            anchors.topMargin: 8
            anchors.right: topHeaderBar.right
            width: 320
            height: optionsCol.implicitHeight + 20
            radius: 11
            color: Theme.surfaceHigh
            border.width: 0
            visible: wallModule.optionsOpen
            clip: true

            Column {
                id: optionsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 4

                RowLayout {
                    width: parent.width
                    spacing: 4

                    MatusCtrl.MatusExpressiveButton {
                        Layout.fillWidth: true
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 8
                        horizontalPadding: 5
                        fontSize: 10
                        iconSize: 14
                        iconName: "palette"
                        text: "Themes"
                        onClicked: {
                            wallModule.optionsOpen = false;
                            if (typeof root !== "undefined") root.switchMode("theme", true);
                        }
                    }

                    MatusCtrl.MatusExpressiveButton {
                        Layout.fillWidth: true
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 8
                        horizontalPadding: 5
                        fontSize: 10
                        iconSize: 14
                        iconName: "folder_open"
                        text: wallModule.customBrowsePath ? "Custom" : "Folders"
                        active: wallModule.sourcesOpen || wallModule.customBrowsePath.length > 0
                        accentColor: Theme.accent
                        onAccentColor: Theme.onAccent
                        onClicked: wallModule.sourcesOpen = !wallModule.sourcesOpen
                    }

                    MatusCtrl.MatusExpressiveButton {
                        Layout.fillWidth: true
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 8
                        horizontalPadding: 5
                        fontSize: 10
                        iconSize: 14
                        iconName: "play_circle"
                        text: "Live only"
                        active: wallModule.liveOnly
                        accentColor: Theme.accent
                        onAccentColor: Theme.onAccent
                        onClicked: {
                            wallModule.liveOnly = !wallModule.liveOnly;
                            wallModule.userInteracted = false;
                            wallModule.filterWallpapers();
                            wallModule.optionsOpen = false;
                        }
                    }
                }

                Rectangle {
                    visible: wallModule.sourcesOpen
                    width: optionsCol.width
                    height: sourcesColumn.implicitHeight + 16
                    radius: 9
                    color: Qt.alpha(Theme.text, 0.035)

                    Column {
                        id: sourcesColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        spacing: 6

                        RowLayout {
                            width: parent.width
                            spacing: 6

                            Column {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: "Wallpaper folder"
                                    font.family: Theme.fontFamilyBody
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.text
                                }

                                Text {
                                    text: wallModule.customBrowsePath
                                        ? "Using this folder until you reset"
                                        : "Using the current theme folder"
                                    font.family: Theme.fontFamilyBody
                                    font.pixelSize: 10
                                    color: Theme.subtext
                                }
                            }

                            Matus.MatusIconButton {
                                buttonSize: 28
                                iconSize: 16
                                iconName: "folder_open"
                                bgColor: topHeaderBar.ctrlSurface
                                hoverColor: Qt.alpha(Theme.accent, 0.2)
                                iconColor: Theme.text
                                hoverIconColor: Theme.text
                                Accessible.name: "Choose a wallpaper folder"
                                onClicked: folderChooser.running = true
                            }
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 5

                            Controls.TextField {
                                id: customPathInput
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                placeholderText: wallModule.customBrowsePath || "Enter a folder path"
                                text: wallModule.customPathDraft
                                onTextChanged: wallModule.customPathDraft = text
                                selectByMouse: true
                                color: Theme.text
                                placeholderTextColor: Theme.subtext
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.onAccent
                                font.family: Theme.fontFamilyBody
                                font.pixelSize: 11
                                background: Rectangle {
                                    radius: 8
                                    color: customPathInput.activeFocus ? Theme.surfaceHighest : Theme.surfaceHigh
                                }
                                onAccepted: wallModule.openCustomDirectory(text)
                            }

                            MatusCtrl.MatusExpressiveButton {
                                Layout.preferredWidth: 80
                                buttonHeight: 32
                                fixedRounding: true
                                fixedRadius: 8
                                text: "Open"
                                iconName: "arrow_forward"
                                iconSize: 14
                                fontSize: 10
                                Accessible.name: "Open this wallpaper folder"
                                enabled: wallModule.customPathDraft.trim().length > 0
                                onClicked: wallModule.openCustomDirectory(wallModule.customPathDraft)
                            }
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                visible: wallModule.customBrowsePath.length > 0
                                text: wallModule.customBrowsePath
                                elide: Text.ElideMiddle
                                font.family: Theme.fontFamilyBody
                                font.pixelSize: 10
                                color: Theme.subtext
                            }

                            MatusCtrl.MatusExpressiveButton {
                                Layout.fillWidth: true
                                buttonHeight: 32
                                fixedRounding: true
                                fixedRadius: 8
                                horizontalPadding: 8
                                fontSize: 10
                                iconSize: 14
                                iconName: "restart_alt"
                                text: "Reset to theme"
                                enabled: wallModule.customBrowsePath.length > 0
                                onClicked: wallModule.resetWallpaperFolder()
                            }
                        }
                    }
                }

                Text {
                    topPadding: 5
                    text: "Sort by"
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 11
                    color: Theme.subtext
                }

                Repeater {
                    model: [
                        { mode: "recent", label: "Most Recent", icon: "schedule" },
                        { mode: "oldest", label: "Oldest First", icon: "history" },
                        { mode: "name_asc", label: "Name (A to Z)", icon: "sort_by_alpha" },
                        { mode: "name_desc", label: "Name (Z to A)", icon: "sort_by_alpha" },
                        { mode: "shuffle", label: "Random / Shuffle", icon: "shuffle" }
                    ]

                    delegate: Rectangle {
                        id: sortItemRect
                        required property var modelData
                        readonly property bool active: wallModule.sortMode === modelData.mode

                        width: optionsCol.width
                        height: 32
                        radius: 8
                        color: sortItemRect.active
                            ? Theme.accent
                            : (itemMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : Qt.alpha(Theme.text, 0.03))

                        Behavior on color { ColorAnimation { duration: 100 } }

                        Matus.MatusRipple {
                            id: dropItemRipple
                            anchors.fill: parent
                            cornerRadius: sortItemRect.radius
                            rippleColor: sortItemRect.active ? Theme.onAccent : Theme.accent
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            z: 2

                            Text {
                                text: sortItemRect.modelData.icon
                                font.family: Theme.fontFamilyIcon
                                font.pixelSize: 16
                                font.variableAxes: ({ "FILL": sortItemRect.active ? 1 : 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                                renderType: Text.CurveRendering
                                font.hintingPreference: Font.PreferNoHinting
                                color: sortItemRect.active ? Theme.onAccent : Theme.subtext
                            }

                            Text {
                                Layout.fillWidth: true
                                text: sortItemRect.modelData.label
                                font.family: "Google Sans Flex"
                                font.pixelSize: 12
                                font.weight: Font.Normal
                                font.variableAxes: ({ "wght": sortItemRect.active ? 470 : 430 })
                                renderType: Text.QtRendering
                                font.hintingPreference: Font.PreferNoHinting
                                color: sortItemRect.active ? Theme.onAccent : Theme.text
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: sortItemRect.active
                                text: "check"
                                font.family: Theme.fontFamilyIcon
                                font.pixelSize: 16
                                font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                                renderType: Text.CurveRendering
                                font.hintingPreference: Font.PreferNoHinting
                                color: Theme.onAccent
                            }
                        }

                        MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: (mouse) => dropItemRipple.triggerRipple(mouse.x, mouse.y)
                            onClicked: {
                                wallModule.sortMode = sortItemRect.modelData.mode;
                                wallModule.optionsOpen = false;
                                wallModule.filterWallpapers();
                            }
                        }
                    }
                }
            }
        }

        // ------------------------------------------
        // Center: Wallpaper Carousel Strip
        // ------------------------------------------
        Item {
            id: stripContainer
            anchors.top: topHeaderBar.bottom
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            clip: true

            LucidWallpaperStrip {
                id: wallStrip
                anchors.fill: parent
                model: displayModel
                heroW: Theme.dp(390)
                heroH: Theme.dp(242)
                midW: Theme.dp(215)
                midH: Theme.dp(133)
                onInteracted: wallModule.userInteracted = true
                appliedPath: wallModule.lastAppliedWallpaper

                onChosen: (path) => wallModule.applyWallpaperPath(path)
            }
        }

        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 14
            anchors.bottomMargin: 24
            spacing: 4
            z: 21

            Repeater {
                model: [
                    { label: "First wallpaper", icon: "first_page" },
                    { label: "Random wallpaper", icon: "shuffle" },
                    { label: "Last wallpaper", icon: "last_page" }
                ]

                Matus.MatusIconButton {
                    required property var modelData
                    required property int index

                    buttonSize: 32
                    iconSize: 17
                    iconName: modelData.icon
                    enabled: displayModel.count > 0
                    bgColor: topHeaderBar.ctrlSurface
                    hoverColor: Qt.alpha(Theme.accent, 0.22)
                    iconColor: Theme.text
                    hoverIconColor: Theme.text
                    rippleColor: Theme.accent
                    Accessible.name: modelData.label
                    Controls.ToolTip.text: modelData.label
                    Controls.ToolTip.visible: hovered
                    Controls.ToolTip.delay: 400

                    onClicked: {
                        const count = displayModel.count;
                        if (count <= 0) return;
                        wallModule.userInteracted = true;
                        wallStrip.setIndexImmediate(index === 0 ? 0
                            : index === 1 ? Math.floor(Math.random() * count) : count - 1);
                    }
                }
            }
        }
    }
}
