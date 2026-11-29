import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: root
    property int screenWidth: 1920
    property int screenHeight: 1080
    property var panelScreen: null
    property real padding: 0

    property var inputField: tagInputField
    readonly property var responses: Wallhaven.responses
    property string previewDownloadPath: (typeof Directories !== "undefined" && Directories.booruPreviews) ? Directories.booruPreviews : ((Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/quickshell/media/boorus")
    property string downloadPath: Quickshell.env("HOME") + "/Pictures/Wallpapers/Wallhaven"
    property string nsfwPath: Quickshell.env("HOME") + "/Pictures/Wallpapers/Wallhaven"
    property string commandPrefix: "/"
    property real scrollOnNewResponse: 100
    property int tagSuggestionDelay: 210
    property var suggestionQuery: ""
    property var suggestionList: []
    property bool discoveryAutoHidden: false
    property real previousListContentY: 0
    property int selectedDiscoveryIndex: 0
    property int selectedCommonsIndex: 0
    property int selectedRankingIndex: 0
    property real lastScrollDelta: 0
    readonly property var activeSearchTags: Wallhaven.activeSearchTags
    readonly property var providerOptions: [
        { id: "wallhaven", label: "Wallhaven", url: "https://wallhaven.cc", group: "wallpapers", groupLabel: "Wallpapers", summary: "Best fit for desktop, ricing and weekly discovery", searchable: true, suggestions: true, supportsNsfw: true }
    ]
    property int selectedProviderIndex: 0
    property bool providerPickerOpen: false
    property bool filtersOpen: false
    property bool showTagsOnHover: true
    property bool matchThemeColor: false
    property bool saveToThemeFolder: true
    property bool saveThemePickerOpen: false
    property var savedInPreviewFolders: ({})
    property bool actionBusy: false
    property bool applyAfterDownload: false
    property string pendingDownloadPath: ""
    property string pendingTargetFolderLabel: ""
    property string actionStatus: ""

    property var themeDestinations: [
        { name: "Abyss", color: "#7aa2f7", isGeneral: false },
        { name: "Afterglow", color: "#a78bfa", isGeneral: false },
        { name: "Crimson", color: "#fb7185", isGeneral: false },
        { name: "Frost", color: "#f8fafc", isGeneral: false },
        { name: "Solstice", color: "#d09c60", isGeneral: false },
        { name: "Verdant", color: "#34d399", isGeneral: false },
        { name: "Wallhaven", color: "", isGeneral: true }
    ]

    Process {
        id: themeDiscoveryProc
        command: ["bash", "-c",
            "for d in \"$HOME/.config/themes\"/*; do " +
            "  [ -d \"$d\" ] || continue; " +
            "  n=$(basename \"$d\"); " +
            "  acc=$(sed -n 's/.*\"accent\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/p' \"$d/quickshell-colors.json\" 2>/dev/null | head -n1); " +
            "  printf '%s\\t%s\\n' \"$n\" \"${acc:-#7aa2f7}\"; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = (this.text || "").trim().split("\n").filter(l => l.trim().length > 0)
                if (lines.length === 0) return
                const list = []
                for (let i = 0; i < lines.length; ++i) {
                    const parts = lines[i].split("\t")
                    const name = (parts[0] || "").trim()
                    const col = (parts[1] || "#7aa2f7").trim()
                    if (name.length > 0)
                        list.push({ name: name, color: col, isGeneral: false })
                }
                list.push({ name: "Wallhaven", color: "", isGeneral: true })
                root.themeDestinations = list
            }
        }
    }

    // Unified Obsidian Matushell + Zenith Palette
    readonly property color cSurface: Theme.colors.bg
    readonly property color cCardBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.48)
    readonly property color cTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color cTileHover: Matus.Theming.surfaceContainerHighest
    readonly property color cTrackBg: Qt.alpha(Theme.text, 0.055)
    readonly property color cTrackFocus: Qt.alpha(Theme.text, 0.085)
    readonly property color cSelectedBg: Qt.alpha(Theme.accent, 0.16)

    readonly property string resolvedThemeName: {
        const raw = String(Theme.currentThemeName || "").trim();
        if (raw === "" || raw.toLowerCase() === "default") return "";
        return raw;
    }

    readonly property string themePaletteSwatch: closestWallhavenSwatch(Theme.accent)

    // Official Wallhaven 29+ palette color swatches
    readonly property var wallhavenPalette: [
        "660000", "990000", "cc0000", "cc3333", "ea4c88", "993399", "663399", "333399",
        "0066cc", "0099cc", "66cccc", "77cc33", "669900", "336600", "666600", "999900",
        "cccc33", "ffff00", "ffcc33", "ff9900", "ff6600", "cc6633", "996633", "663300",
        "330000", "000000", "424153", "666666", "999999", "cccccc", "ffffff"
    ]

    function closestWallhavenSwatch(colorVal): string {
        const c = Qt.color(colorVal || "#7aa2f7");
        const r = Math.round(c.r * 255);
        const g = Math.round(c.g * 255);
        const b = Math.round(c.b * 255);
        let best = "0066cc";
        let bestDist = 1e12;
        for (let i = 0; i < wallhavenPalette.length; ++i) {
            const hex = wallhavenPalette[i];
            const sr = parseInt(hex.slice(0, 2), 16);
            const sg = parseInt(hex.slice(2, 4), 16);
            const sb = parseInt(hex.slice(4, 6), 16);
            // Weighted perceptual RGB distance
            const dr = r - sr;
            const dg = g - sg;
            const db = b - sb;
            const dist = 2 * dr * dr + 4 * dg * dg + 3 * db * db;
            if (dist < bestDist) {
                bestDist = dist;
                best = hex;
            }
        }
        return best;
    }

    function defaultTargetFolderLabel(): string {
        if (root.saveToThemeFolder && root.resolvedThemeName !== "")
            return root.resolvedThemeName
        return "Wallhaven"
    }

    function targetSaveDirectory(explicitFolder): string {
        const base = Quickshell.env("HOME") + "/Pictures/Wallpapers"
        const folder = (explicitFolder && String(explicitFolder).trim() !== "")
            ? String(explicitFolder).trim()
            : root.defaultTargetFolderLabel()
        return base + "/" + folder
    }

    component WIcon: Text {
        property bool filled: false
        property int weightAxis: 480
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 16
        font.variableAxes: ({
            "FILL": filled ? 1 : 0,
            "GRAD": Theme.fontIconGrad,
            "opsz": 20,
            "wght": weightAxis
        })
        renderType: Text.CurveRendering
        font.hintingPreference: Font.PreferNoHinting
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: Theme.text
    }

    component WLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    component SegmentedBar: Rectangle {
        id: segBar
        property var items: []
        property int currentIndex: 0
        property real barHeight: 32
        signal selected(int idx)

        implicitWidth: Math.max(120, items.length * 64)
        implicitHeight: barHeight
        Layout.fillWidth: true
        Layout.preferredHeight: barHeight
        radius: barHeight / 2
        clip: true
        color: root.cTrackBg

        readonly property real segW: Math.max(0, width - 6) / Math.max(1, items.length)

        Rectangle {
            x: 3 + segBar.currentIndex * segBar.segW
            y: 3
            width: segBar.segW
            height: parent.height - 6
            radius: (parent.height - 6) / 2
            color: Theme.accent
            visible: segBar.currentIndex >= 0 && segBar.items.length > 0

            Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        }

        Row {
            anchors.fill: parent
            anchors.margins: 3

            Repeater {
                model: segBar.items
                delegate: Item {
                    required property var modelData
                    required property int index
                    readonly property bool act: segBar.currentIndex === index
                    width: segBar.segW
                    height: segBar.height - 6

                    WLabel {
                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - 10)
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: typeof modelData === "string" ? modelData : (modelData.label ?? "")
                        color: act ? Theme.onAccent : (segMa.containsMouse ? Theme.text : Theme.subtext)
                        font.pixelSize: 12
                        weightAxis: act ? 480 : 420
                        Behavior on color { ColorAnimation { duration: 110 } }
                    }
                    MouseArea {
                        id: segMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: segBar.selected(index)
                    }
                }
            }
        }
    }

    function startPreviewAction(applyWallpaper, explicitFolder) {
        if (root.actionBusy || !Wallhaven.activePreview)
            return
        const preview = Wallhaven.activePreview
        const url = String(preview.file_url ?? "")
        if (!url.startsWith("https://")) {
            root.actionStatus = "Original image is unavailable"
            return
        }
        const id = String(preview.id ?? "wallpaper").replace(/[^a-zA-Z0-9_-]/g, "")
        const extension = String(preview.file_ext ?? "jpg").replace(/[^a-zA-Z0-9]/g, "") || "jpg"
        const folderLabel = (explicitFolder && String(explicitFolder).trim() !== "")
            ? String(explicitFolder).trim()
            : root.defaultTargetFolderLabel()
        const directory = root.targetSaveDirectory(folderLabel)
        root.pendingDownloadPath = directory + "/wallhaven-" + id + "." + extension
        root.pendingTargetFolderLabel = folderLabel
        root.applyAfterDownload = applyWallpaper
        root.actionBusy = true
        root.actionStatus = applyWallpaper ? ("Downloading & applying (" + folderLabel + ")…") : ("Saving to " + folderLabel + "…")
        imageDownload.command = ["bash", "-c",
            "trap 'rm -f \"$2.part\"' EXIT; mkdir -p \"$1\" && curl --fail --location --silent --show-error --max-time 120 --output \"$2.part\" \"$3\" && mv -f \"$2.part\" \"$2\"",
            "wallhaven", directory, root.pendingDownloadPath, url]
        imageDownload.running = true
    }

    Process {
        id: imageDownload
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.actionStatus = "Download failed. Please try again."
                root.actionBusy = false
                return
            }
            const nextSaved = Object.assign({}, root.savedInPreviewFolders)
            nextSaved[root.pendingTargetFolderLabel || "Wallhaven"] = true
            root.savedInPreviewFolders = nextSaved
            if (root.applyAfterDownload) {
                const trans = (Theme.activeTransition && Theme.activeTransition.trim()) || "simple"
                wallpaperApply.command = ["bash", Quickshell.env("HOME") + "/.config/quickshell/scripts/apply_wallpaper.sh", root.pendingDownloadPath, trans]
                wallpaperApply.running = true
            } else {
                root.actionStatus = "Saved to " + (root.pendingTargetFolderLabel || "Wallhaven")
                root.actionBusy = false
            }
        }
    }

    Process {
        id: wallpaperApply
        onExited: (exitCode, exitStatus) => {
            root.actionStatus = exitCode === 0 ? ("Wallpaper applied (" + (root.pendingTargetFolderLabel || "Wallhaven") + ")") : "Could not apply wallpaper"
            root.actionBusy = false
        }
    }

    readonly property var fitModeIds: ["any", "auto", "native", "aspect"]
    property string fitMode: "any"
    readonly property int fitModeIndex: Math.max(0, fitModeIds.indexOf(fitMode))
    readonly property string activeProviderId: "wallhaven"
    readonly property var activeProvider: root.providerOptions[0]
    readonly property bool wallhavenControlsVisible: true
    readonly property bool providerSearchable: true
    readonly property bool providerSupportsSuggestions: true
    readonly property bool providerSupportsNsfw: Wallhaven.apiKey.length > 0
    readonly property string currentRankingLabel: (root.selectedRankingIndex >= 0 && root.selectedRankingIndex < root.rankingOptions.length) ? (root.rankingOptions[root.selectedRankingIndex]?.summary ?? root.rankingOptions[root.selectedRankingIndex]?.label ?? "Top weekly") : "Top weekly"
    readonly property string currentDiscoveryLabel: (root.selectedDiscoveryIndex >= 0 && root.selectedDiscoveryIndex < root.discoveryOptions.length) ? root.discoveryOptions[root.selectedDiscoveryIndex].label : (root.activeSearchTags.length > 0 ? root.activeSearchTags.join(" ") : "All")
    readonly property string currentFitLabel: root.fitMode === "any" ? "Any"
        : root.fitMode === "aspect" ? ("Aspect · " + root.monitorRatioLabel)
        : (root.fitMode === "native" ? "Native+ · " : "Auto · ")
            + root.monitorRatioLabel + " · " + root.screenWidth + "×" + root.screenHeight
    readonly property string statusSummaryText: currentDiscoveryLabel + " · " + currentRankingLabel + " · " + currentFitLabel
        + ((root.matchThemeColor && root.resolvedThemeName === "") ? " · Accent color" : "")
    readonly property real monitorAspect: root.screenHeight > 0 ? root.screenWidth / root.screenHeight : 16 / 9
    readonly property string monitorRatioCode: root.closestRatioCode(root.monitorAspect)
    readonly property string monitorRatioLabel: root.monitorRatioCode.replace("x", ":")
    readonly property var fitOptions: [
        { id: "any", label: "Any", summary: "All sizes & ratios" },
        { id: "auto", label: "Auto", summary: root.monitorRatioLabel + " · " + root.screenWidth + "×" + root.screenHeight },
        { id: "native", label: "Native+", summary: "At least monitor size" },
        { id: "aspect", label: "Aspect", summary: "Match screen ratio" }
    ]
    readonly property var resultCountOptions: [12, 18, 24]
    readonly property int configuredResultCount: Number(Config.options?.wallhaven?.limit ?? 24)
    property int selectedResultCount: root.resultCountOptions.includes(root.configuredResultCount)
        ? root.configuredResultCount : 24
    readonly property int resultCount: root.selectedResultCount

    readonly property var discoveryOptions: [
        { label: "All", category: "111", tags: [] },
        { label: "Ricing", category: "111", tags: ["linux"] },
        { label: "Dark", category: "111", tags: ["dark"] },
        { label: "Minimal", category: "111", tags: ["minimal"] },
        { label: "Cyberpunk", category: "111", tags: ["cyberpunk"] },
        { label: "Retro", category: "111", tags: ["retro"] },
        { label: "Pixel art", category: "111", tags: ["pixel art"] },
        { label: "Cars / JDM", category: "100", tags: ["cars"] },
        { label: "Space", category: "100", tags: ["space"] },
        { label: "Abstract", category: "111", tags: ["abstract"] },
        { label: "Anime", category: "010", tags: [] }
    ]
    readonly property var rankingOptions: [
        { label: "Week", icon: "date_range", summary: "Top weekly", sorting: "toplist", topRange: "1w" },
        { label: "Month", icon: "calendar_month", summary: "Top monthly", sorting: "toplist", topRange: "1M" },
        { label: "Latest", icon: "new_releases", sorting: "date_added" },
        { label: "Random", icon: "shuffle", sorting: "random" }
    ]

    function closestRatioCode(aspect: real): string {
        const ratios = [
            { code: "32x9", value: 32 / 9 },
            { code: "21x9", value: 21 / 9 },
            { code: "16x9", value: 16 / 9 },
            { code: "16x10", value: 16 / 10 },
            { code: "3x2", value: 3 / 2 },
            { code: "4x3", value: 4 / 3 },
            { code: "5x4", value: 5 / 4 },
            { code: "4x5", value: 4 / 5 },
            { code: "2x3", value: 2 / 3 },
            { code: "10x16", value: 10 / 16 },
            { code: "9x16", value: 9 / 16 }
        ]
        let best = ratios[0]
        let bestDistance = Math.abs(aspect - best.value)
        for (let i = 1; i < ratios.length; ++i) {
            const distance = Math.abs(aspect - ratios[i].value)
            if (distance < bestDistance) {
                best = ratios[i]
                bestDistance = distance
            }
        }
        return best.code
    }

    function currentFitProfile() {
        return {
            mode: root.fitMode,
            width: root.screenWidth,
            height: root.screenHeight,
            ratioCode: root.monitorRatioCode,
            aspect: root.monitorAspect,
            colors: root.matchThemeColor ? root.themePaletteSwatch : ""
        }
    }

    property bool pullLoading: false
    property int pullLoadingGap: 80
    property real normalizedPullDistance: Math.max(0, (1 - Math.exp(-wallhavenResponseListView.verticalOvershoot / 50)) * wallhavenResponseListView.dragging)
    property int _pendingScrollToPage: -1
    property string _pendingScrollTagsKey: ""

    function _tryScrollToPendingPage() {
        if (root._pendingScrollToPage <= 0)
            return
        for (let i = 0; i < root.responses.length; ++i) {
            const r = root.responses[i]
            if (!r || r.provider !== root.activeProviderId)
                continue
            if (parseInt(r.page) !== root._pendingScrollToPage)
                continue
            if (root._tagsKey(r.tags) !== root._pendingScrollTagsKey)
                continue

            Qt.callLater(() => {
                wallhavenResponseListView.positionViewAtIndex(i, ListView.Beginning)
            })
            root._pendingScrollToPage = -1
            root._pendingScrollTagsKey = ""
            break
        }
    }

    function _tagsKey(tags) {
        return (tags || []).join(" ")
    }

    function requestWallpapers(tags, page: int, replaceExisting: bool, category, providerId): void {
        const requestedTags = Array.isArray(tags) ? [...tags] : []
        if (replaceExisting)
            Wallhaven.beginSearch()
        Wallhaven.makeRequest(
            requestedTags,
            Persistent.states.booru.allowNsfw,
            root.resultCount,
            page || 1,
            category ?? Wallhaven.activeSearchCategory,
            undefined,
            providerId ?? root.activeProviderId,
            root.currentFitProfile()
        )
    }

    function selectProvider(index: int): void {
        if (index < 0 || index >= root.providerOptions.length)
            return
        root.selectedProviderIndex = index
        root.providerPickerOpen = false
        root.filtersOpen = false
        root.suggestionQuery = ""
        root.suggestionList = []
        Wallhaven.cancelTagSuggestions()
        const providerId = root.providerOptions[index].id
        if (providerId === "wallhaven" && root.selectedDiscoveryIndex >= 0) {
            const option = root.discoveryOptions[root.selectedDiscoveryIndex]
            root.requestWallpapers(option.tags, 1, true, option.category, providerId)
        } else {
            root.requestWallpapers([], 1, true, Wallhaven.activeSearchCategory, providerId)
        }
    }

    function selectDiscovery(index: int): void {
        if (index < 0 || index >= root.discoveryOptions.length)
            return
        const option = root.discoveryOptions[index]
        root.selectedDiscoveryIndex = index
        root.requestWallpapers(option.tags, 1, true, option.category, "wallhaven")
    }

    function selectRanking(index: int): void {
        if (index < 0 || index >= root.rankingOptions.length)
            return
        const option = root.rankingOptions[index]
        root.selectedRankingIndex = index
        Wallhaven.sortingMode = option.sorting
        if (option?.topRange !== undefined)
            Wallhaven.topRange = option.topRange
        root.requestWallpapers(root.activeSearchTags, 1, true, Wallhaven.activeSearchCategory, "wallhaven")
    }

    function toggleThemeMatch(): void {
        root.matchThemeColor = !root.matchThemeColor
        root.requestWallpapers(root.activeSearchTags, 1, true, Wallhaven.activeSearchCategory, "wallhaven")
    }

    function syncSelectionsFromService(): void {
        const providerIndex = root.providerOptions.findIndex(option =>
            option.id === Wallhaven.activeSearchProvider)
        root.selectedProviderIndex = providerIndex >= 0 ? providerIndex : 0
        root.selectedDiscoveryIndex = root.discoveryOptions.findIndex(option =>
            option.category === Wallhaven.activeSearchCategory
                && root._tagsKey(option.tags) === root._tagsKey(root.activeSearchTags))
        const rankingIndex = root.rankingOptions.findIndex(option =>
            option.sorting === Wallhaven.sortingMode
                && (option.sorting !== "toplist" || option.topRange === Wallhaven.topRange))
        root.selectedRankingIndex = rankingIndex >= 0 ? rankingIndex : 0
    }

    function selectFitMode(mode: string): void {
        if (!root.fitModeIds.includes(mode))
            return
        root.fitMode = mode
        root.requestWallpapers(root.activeSearchTags, 1, true,
            Wallhaven.activeSearchCategory, "wallhaven")
    }

    function selectResultCount(count: int): void {
        if (!root.resultCountOptions.includes(count))
            return
        root.selectedResultCount = count
        root.requestWallpapers(root.activeSearchTags, 1, true,
            Wallhaven.activeSearchCategory, "wallhaven")
    }

    Connections {
        target: Theme
        function onBaseAccentChanged() {
            if (root.matchThemeColor) {
                root.requestWallpapers(root.activeSearchTags, 1, true, Wallhaven.activeSearchCategory, "wallhaven")
            }
        }
    }

    Connections {
        target: Wallhaven
        function onActivePreviewChanged() {
            root.actionStatus = ""
            root.saveThemePickerOpen = false
            root.savedInPreviewFolders = ({})
            if (Wallhaven.activePreview?.id && !Wallhaven.activePreview?.tags) {
                Wallhaven.ensureWallpaperTags(Wallhaven.activePreview.id)
            }
        }
        function onResponseFinished() {
            pullLoading = false
            root._tryScrollToPendingPage()
        }
    }

    Connections {
        target: Wallhaven
        function onTagSuggestion(query, suggestions) {
            root.suggestionQuery = query
            root.suggestionList = suggestions
        }
    }

    Component.onCompleted: {
        root.syncSelectionsFromService()
        themeDiscoveryProc.running = true
        initialProvider.start()
    }

    Timer {
        id: initialProvider
        interval: 0
        onTriggered: root.selectProvider(root.selectedProviderIndex)
    }

    property var allCommands: [
        { name: "clear", description: "Clear the current list of images", execute: () => { Wallhaven.beginSearch(); } },
        { name: "clean", description: "Clear the current list of images", execute: () => { Wallhaven.beginSearch(); } },
        {
            name: "next",
            description: "Get the next page of results",
            execute: () => {
                const lastResponse = [...root.responses].reverse().find(response =>
                    response && response.provider === root.activeProviderId && response.page > 0)
                if (lastResponse) root.handleInput(`${lastResponse.tags.join(" ")} ${parseInt(lastResponse.page) + 1}`)
                else root.handleInput("")
            }
        },
        { name: "safe", description: "Disable NSFW content", execute: () => { Persistent.states.booru.allowNsfw = false; } },
        { name: "lewd", description: "Allow NSFW content", execute: () => { Persistent.states.booru.allowNsfw = true; } },
        {
            name: "top",
            description: "Use monthly toplist (topRange=1M)",
            execute: () => { root.selectedRankingIndex = 1; Wallhaven.sortingMode = "toplist"; Wallhaven.topRange = "1M"; }
        },
        {
            name: "topw",
            description: "Use weekly toplist (topRange=1w)",
            execute: () => { root.selectedRankingIndex = 0; Wallhaven.sortingMode = "toplist"; Wallhaven.topRange = "1w"; }
        },
        {
            name: "latest",
            description: "Sort by newest wallpapers",
            execute: () => { root.selectedRankingIndex = 2; Wallhaven.sortingMode = "date_added"; }
        },
        {
            name: "random",
            description: "Show random wallpapers",
            execute: () => { root.selectedRankingIndex = 3; Wallhaven.sortingMode = "random"; }
        }
    ]

    function parseTagsAndPage(inputText) {
        const parts = inputText.split(/\s+/).filter(p => p.length > 0)
        let pageIndex = 1
        let tags = []
        let hashParts = null

        for (let i = 0; i < parts.length; ++i) {
            const part = parts[i]
            if (part.startsWith("#")) {
                if (hashParts && hashParts.length > 0) {
                    const phrase = hashParts.join(" ").trim()
                    if (phrase.length > 0) tags.push("\"" + phrase + "\"")
                }
                hashParts = [part.substring(1)]
            } else if (hashParts) {
                hashParts.push(part)
            } else {
                if (/^\d+$/.test(part)) {
                    pageIndex = parseInt(part, 10)
                    continue
                }
                tags.push(part)
            }
        }
        if (hashParts && hashParts.length > 0) {
            const phrase = hashParts.join(" ").trim()
            if (phrase.length > 0) tags.push("\"" + phrase + "\"")
        }
        return { tags, pageIndex }
    }

    function handleInput(inputText) {
        if (inputText.startsWith(root.commandPrefix)) {
            const command = inputText.split(" ")[0].substring(1)
            const args = inputText.split(" ").slice(1)
            const commandObj = root.allCommands.find(cmd => cmd.name === `${command}`)
            if (commandObj) commandObj.execute(args)
            else Wallhaven.addSystemMessage("Unknown command: " + command)
        } else if (inputText.trim() == "+") {
            root.handleInput(`${root.commandPrefix}next`)
        } else {
            const parsed = root.parseTagsAndPage(inputText)
            if (parsed.pageIndex <= 1) root.selectedDiscoveryIndex = -1
            root.requestWallpapers(parsed.tags, parsed.pageIndex, parsed.pageIndex <= 1,
                Wallhaven.activeSearchCategory, root.activeProviderId)
        }
    }

    onFocusChanged: (focus) => {
        if (focus) tagInputField.forceActiveFocus()
    }

    property real pageKeyScrollAmount: wallhavenResponseListView.height / 2
    Keys.onPressed: (event) => {
        tagInputField.forceActiveFocus()
        if (event.modifiers === Qt.NoModifier) {
            if (event.key === Qt.Key_PageUp && !wallhavenResponseListView.atYBeginning) {
                wallhavenResponseListView.contentY = Math.max(0, wallhavenResponseListView.contentY - root.pageKeyScrollAmount)
                event.accepted = true
            } else if (event.key === Qt.Key_PageDown && !wallhavenResponseListView.atYEnd) {
                wallhavenResponseListView.contentY = Math.min(wallhavenResponseListView.contentHeight, wallhavenResponseListView.contentY + root.pageKeyScrollAmount)
                event.accepted = true
            }
        }
    }

    ColumnLayout {
        id: columnLayout
        anchors {
            fill: parent
            margins: root.padding
        }
        spacing: 10

        // ── 1. Unified Borderless Controls & Discovery Header ───────────────
        Item {
            id: discoveryPanel
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            implicitHeight: root.discoveryAutoHidden ? 0 : discoveryContent.implicitHeight
            opacity: root.discoveryAutoHidden ? 0 : 1
            visible: opacity > 0
            enabled: !root.discoveryAutoHidden
            clip: true

            Behavior on implicitHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 140 } }

            ColumnLayout {
                id: discoveryContent
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 10

                // Borderless Controls Strip (Status + Theme Match + NSFW + Filters)
                Rectangle {
                    id: contextBar
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 19
                    color: root.cCardBg

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 5
                        spacing: 8

                        // Clickable status strip -> toggles Filters drawer
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            RowLayout {
                                anchors.fill: parent
                                spacing: 8

                                WIcon {
                                    text: "filter_vintage"
                                    font.pixelSize: 17
                                    filled: true
                                    color: Theme.accent
                                }

                                WLabel {
                                    Layout.fillWidth: true
                                    text: root.statusSummaryText
                                    font.pixelSize: 12
                                    weightAxis: 440
                                    color: statusSummaryMa.containsMouse ? Theme.text : Theme.alpha(Theme.text, 0.90)
                                    elide: Text.ElideRight
                                }
                            }

                            WToolTip {
                                visible: statusSummaryMa.containsMouse
                                text: root.filtersOpen ? "Hide filters & options" : "Show filters & sort"
                            }

                            MouseArea {
                                id: statusSummaryMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.filtersOpen = !root.filtersOpen
                                    if (root.filtersOpen) root.providerPickerOpen = false
                                }
                            }
                        }

                        // Expressive Theme-Match Color Filter Toggle
                        MatusCtrl.MatusExpressiveButton {
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter
                            buttonHeight: 28
                            fixedRounding: true
                            fixedRadius: 14
                            horizontalPadding: 11
                            fontSize: 12
                            fontWeightAxis: root.matchThemeColor ? 480 : 440
                            iconSize: 14
                            iconName: "palette"
                            text: root.resolvedThemeName !== "" ? ("Match " + root.resolvedThemeName) : "Match color"
                            active: root.matchThemeColor
                            accentColor: Theme.accent
                            onAccentColor: Theme.onAccent
                            inactiveColor: root.cTileBg
                            WToolTip {
                                visible: parent.isHovered
                                text: root.matchThemeColor ? "Showing color-matched walls" : "Filter near theme accent"
                            }
                            onClicked: root.toggleThemeMatch()
                        }

                        Matus.MatusIconButton {
                            visible: root.providerSupportsNsfw
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter
                            buttonSize: 28
                            iconSize: 15
                            iconName: "18_up_rating"
                            restShape: Matus.MaterialShape.Shape.Circle
                            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                            engage: Matus.MatusIconButton.Engage.Leap
                            bgColor: Persistent.states.booru.allowNsfw ? Theme.accent : root.cTileBg
                            hoverColor: Persistent.states.booru.allowNsfw ? Qt.lighter(Theme.accent, 1.08) : Qt.alpha(Theme.accent, 0.20)
                            iconColor: Persistent.states.booru.allowNsfw ? Theme.onAccent : Theme.subtext
                            hoverIconColor: Persistent.states.booru.allowNsfw ? Theme.onAccent : Theme.text
                            rippleColor: Theme.accent
                            WToolTip {
                                visible: parent.hovered
                                text: Persistent.states.booru.allowNsfw ? "18+ NSFW enabled" : "Safe mode only"
                            }
                            onClicked: {
                                Persistent.states.booru.allowNsfw = !Persistent.states.booru.allowNsfw
                                root.requestWallpapers(root.activeSearchTags, 1, true,
                                    Wallhaven.activeSearchCategory, root.activeProviderId)
                            }
                        }

                        Matus.MatusIconButton {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter
                            buttonSize: 28
                            iconSize: 16
                            iconName: "tune"
                            restShape: Matus.MaterialShape.Shape.Circle
                            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                            engage: Matus.MatusIconButton.Engage.Leap
                            bgColor: root.filtersOpen ? Theme.accent : root.cTileBg
                            hoverColor: root.filtersOpen ? Qt.lighter(Theme.accent, 1.08) : Qt.alpha(Theme.accent, 0.20)
                            iconColor: root.filtersOpen ? Theme.onAccent : Theme.subtext
                            hoverIconColor: root.filtersOpen ? Theme.onAccent : Theme.text
                            rippleColor: Theme.accent
                            WToolTip {
                                visible: parent.hovered
                                text: root.filtersOpen ? "Hide filters" : "Filters & sort"
                            }
                            onClicked: {
                                root.filtersOpen = !root.filtersOpen
                                if (root.filtersOpen) root.providerPickerOpen = false
                            }
                        }
                    }
                }

                // Quick Discovery Pill Strip
                Flickable {
                    Layout.fillWidth: true
                    implicitHeight: 28
                    contentWidth: categoryRow.implicitWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    RowLayout {
                        id: categoryRow
                        spacing: 6

                        Repeater {
                            model: root.discoveryOptions
                            delegate: Rectangle {
                                id: catPill
                                required property var modelData
                                required property int index
                                readonly property bool selected: index === root.selectedDiscoveryIndex

                                implicitWidth: catLabel.implicitWidth + 24
                                implicitHeight: 28
                                radius: 14
                                clip: true
                                color: selected
                                    ? Theme.accent
                                    : (catMouse.containsMouse ? root.cTileHover : root.cTileBg)
                                scale: catMouse.pressed ? 0.96 : 1.0

                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                                Matus.MatusRipple {
                                    id: catRipple
                                    anchors.fill: parent
                                    cornerRadius: parent.radius
                                    rippleColor: selected ? Theme.onAccent : Theme.accent
                                }

                                WLabel {
                                    id: catLabel
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: selected ? Theme.onAccent : (catMouse.containsMouse ? Theme.text : Theme.subtext)
                                    font.pixelSize: 12
                                    weightAxis: selected ? 480 : 430
                                    z: 2
                                }

                                MouseArea {
                                    id: catMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => catRipple.triggerRipple(mouse.x, mouse.y)
                                    onClicked: root.selectDiscovery(index)
                                }
                            }
                        }
                    }
                }

                // Expandable Expressive Filters Panel
                Item {
                    id: filtersDrawer
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.filtersOpen ? filtersCard.implicitHeight : 0
                    implicitHeight: Layout.preferredHeight
                    opacity: root.filtersOpen ? 1 : 0
                    visible: Layout.preferredHeight > 0.5 || opacity > 0.01
                    enabled: root.filtersOpen
                    clip: true

                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    Rectangle {
                        id: filtersCard
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        implicitHeight: filtersCol.implicitHeight + 28
                        radius: 18
                        color: root.cCardBg

                        ColumnLayout {
                            id: filtersCol
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                            spacing: 12

                        // Display Fit Segmented Bar (Any default)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                WLabel {
                                    text: "Resolution & aspect filter"
                                    color: Theme.subtext
                                    font.pixelSize: 11
                                    weightAxis: 460
                                }
                                Item { Layout.fillWidth: true }
                                WLabel {
                                    text: root.fitMode === "any" ? "All sizes" : (root.screenWidth + "×" + root.screenHeight + " · " + root.monitorRatioLabel)
                                    color: Theme.accent
                                    font.pixelSize: 11
                                    weightAxis: 450
                                    tabular: true
                                }
                            }

                            SegmentedBar {
                                items: root.fitOptions
                                currentIndex: root.fitModeIndex
                                barHeight: 32
                                onSelected: (idx) => root.selectFitMode(root.fitModeIds[idx])
                            }
                        }

                        // Sort + Results Count Row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 320
                                Layout.preferredWidth: 500
                                spacing: 6

                                WLabel {
                                    text: "Sort"
                                    color: Theme.subtext
                                    font.pixelSize: 11
                                    weightAxis: 460
                                }

                                SegmentedBar {
                                    items: root.rankingOptions
                                    currentIndex: Math.max(0, root.selectedRankingIndex)
                                    barHeight: 32
                                    onSelected: (idx) => root.selectRanking(idx)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: false
                                Layout.minimumWidth: 186
                                Layout.preferredWidth: 192
                                Layout.maximumWidth: 196
                                spacing: 6

                                WLabel {
                                    text: "Results"
                                    color: Theme.subtext
                                    font.pixelSize: 11
                                    weightAxis: 460
                                }

                                SegmentedBar {
                                    items: root.resultCountOptions.map(n => String(n))
                                    currentIndex: Math.max(0, root.resultCountOptions.indexOf(root.resultCount))
                                    barHeight: 32
                                    onSelected: (idx) => root.selectResultCount(root.resultCountOptions[idx])
                                }
                            }
                        }

                        // Toggles Row (Tags on hover + Save to active Theme folder)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            // Tags on hover toggle
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 17
                                clip: true
                                color: tagsHoverMa.containsMouse ? root.cTileHover : root.cTileBg

                                Matus.MatusRipple {
                                    id: tagsHoverRipple
                                    anchors.fill: parent
                                    cornerRadius: 17
                                    rippleColor: Theme.accent
                                }

                                RowLayout {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
                                    spacing: 8
                                    z: 2
                                    WIcon {
                                        text: "sell"
                                        font.pixelSize: 15
                                        filled: root.showTagsOnHover
                                        color: root.showTagsOnHover ? Theme.accent : Theme.subtext
                                    }
                                    WLabel {
                                        Layout.fillWidth: true
                                        text: "Show tags on hover"
                                        font.pixelSize: 12
                                        weightAxis: 430
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 17
                                        radius: 8.5
                                        color: root.showTagsOnHover ? Theme.accent : Qt.alpha(Theme.text, 0.22)
                                        Rectangle {
                                            width: 11; height: 11; radius: 5.5
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: root.showTagsOnHover ? (parent.width - width - 3) : 3
                                            color: root.showTagsOnHover ? Theme.onAccent : Theme.text
                                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: tagsHoverMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => tagsHoverRipple.triggerRipple(mouse.x, mouse.y)
                                    onClicked: root.showTagsOnHover = !root.showTagsOnHover
                                }
                            }

                            // Save into Active Theme folder toggle
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 17
                                clip: true
                                color: saveThemeMa.containsMouse ? root.cTileHover : root.cTileBg

                                Matus.MatusRipple {
                                    id: saveThemeRipple
                                    anchors.fill: parent
                                    cornerRadius: 17
                                    rippleColor: Theme.accent
                                }

                                RowLayout {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
                                    spacing: 8
                                    z: 2
                                    WIcon {
                                        text: "folder_special"
                                        font.pixelSize: 15
                                        filled: root.saveToThemeFolder
                                        color: root.saveToThemeFolder ? Theme.accent : Theme.subtext
                                    }
                                    WLabel {
                                        Layout.fillWidth: true
                                        text: root.resolvedThemeName !== "" ? ("Save in " + root.resolvedThemeName + " folder") : "Save in Wallhaven folder"
                                        font.pixelSize: 12
                                        weightAxis: 430
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 17
                                        radius: 8.5
                                        color: root.saveToThemeFolder ? Theme.accent : Qt.alpha(Theme.text, 0.22)
                                        Rectangle {
                                            width: 11; height: 11; radius: 5.5
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: root.saveToThemeFolder ? (parent.width - width - 3) : 3
                                            color: root.saveToThemeFolder ? Theme.onAccent : Theme.text
                                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: saveThemeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => saveThemeRipple.triggerRipple(mouse.x, mouse.y)
                                    onClicked: root.saveToThemeFolder = !root.saveToThemeFolder
                                }
                            }
                        }
                        }
                    }
                }
            }
        }

        // ── 2. Results List Area ─────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: wallhavenResponseListView
                z: 0
                anchors.fill: parent
                spacing: 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    width: 4
                    policy: wallhavenResponseListView.contentHeight > wallhavenResponseListView.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                    contentItem: Rectangle {
                        radius: 2
                        color: Qt.alpha(Theme.text, 0.25)
                    }
                }

                footer: Item { implicitHeight: 8 }
                footerPositioning: ListView.InlineFooter

                onContentHeightChanged: {
                    if (root._pendingScrollToPage > 0)
                        Qt.callLater(() => root._tryScrollToPendingPage())
                }

                property int lastResponseLength: 0
                property bool userIsScrolling: false

                onContentYChanged: {
                    const delta = contentY - root.previousListContentY
                    root.lastScrollDelta = delta
                    if (atYBeginning || contentY <= 1) {
                        root.discoveryAutoHidden = false
                    } else if (delta > 1) {
                        root.providerPickerOpen = false
                        root.filtersOpen = false
                        root.discoveryAutoHidden = true
                    }
                    root.previousListContentY = contentY
                }

                onMovingChanged: {
                    if (moving) userIsScrolling = true
                    else {
                        userIsScrolling = false
                        if (root.lastScrollDelta < -4) root.discoveryAutoHidden = false
                    }
                }

                onDraggingChanged: {
                    if (dragging) userIsScrolling = true
                    else Qt.callLater(() => { userIsScrolling = false })
                }

                Connections {
                    target: root
                    function onResponsesChanged() {
                        const nextLength = root.responses.length
                        if (nextLength === 0) {
                            wallhavenResponseListView.lastResponseLength = 0
                            return
                        }
                        if (nextLength >= wallhavenResponseListView.lastResponseLength) {
                            if (!wallhavenResponseListView.userIsScrolling && wallhavenResponseListView.lastResponseLength > 0) {
                                wallhavenResponseListView.contentY += root.scrollOnNewResponse
                            }
                            root._tryScrollToPendingPage()
                        }
                        wallhavenResponseListView.lastResponseLength = nextLength
                    }
                }

                model: ScriptModel {
                    values: root.responses
                }

                delegate: BooruResponse {
                    responseData: modelData
                    tagInputField: root.inputField
                    previewDownloadPath: root.previewDownloadPath
                    downloadPath: root.downloadPath
                    nsfwPath: root.nsfwPath
                    cleanLayout: true
                    showPagingButtons: true
                    showTagsOnHover: root.showTagsOnHover
                    rowTooShortThreshold: 165
                    rowMaxHeight: 300
                    imageSpacing: 6
                    responsePadding: 0

                    onNextPageRequested: (resp) => {
                        if (!resp) return
                        root._pendingScrollToPage = parseInt(resp.page) + 1
                        root._pendingScrollTagsKey = root._tagsKey(resp.tags)
                        Qt.callLater(() => root._tryScrollToPendingPage())
                    }
                    onClearRequested: () => Wallhaven.beginSearch()
                }

                onDragEnded: {
                    const gap = wallhavenResponseListView.verticalOvershoot
                    if (gap > root.pullLoadingGap) {
                        root.pullLoading = true
                        root.handleInput(`${root.commandPrefix}next`)
                    }
                }
            }

            MaterialPlaceholderMessage {
                id: placeholderHost
                z: 2
                readonly property bool hasNetwork: !Network.ready || Network.wifi || Network.ethernet || Network.wifiConnected || Network.wiredConnected
                shown: root.responses.length === 0 && !root.pullLoading && Wallhaven.runningRequests === 0
                anchors.centerIn: parent
                maximumWidth: 420
                icon: hasNetwork ? "image_search" : "cloud_off"
                text: hasNetwork ? "No wallpapers matched" : "Offline"
                explanation: !hasNetwork
                    ? "Connect to the internet to browse Wallhaven"
                    : "Try clearing filters, turning off color match, or searching broader tags"
            }

            ScrollToBottomButton {
                z: 3
                target: wallhavenResponseListView
                compact: true
            }

            // Clean Borderless Loading Pill
            Rectangle {
                id: loadingBadge
                z: 4
                visible: root.pullLoading || Wallhaven.runningRequests > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                height: 32
                width: loadRow.implicitWidth + 22
                radius: 16
                color: Matus.Theming.surfaceContainerHigh

                Row {
                    id: loadRow
                    anchors.centerIn: parent
                    spacing: 8
                    BusyIndicator {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        running: loadingBadge.visible
                    }
                    WLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Loading wallpapers…"
                        color: Theme.text
                        font.pixelSize: 12
                        weightAxis: 440
                    }
                }
            }
        }

        DescriptionBox {
            text: root.suggestionList[commandSuggestions.selectedIndex]?.description ?? ""
            showArrows: root.suggestionList.length > 1
        }

        FlowButtonGroup {
            id: commandSuggestions
            visible: root.suggestionList.length > 0 && tagInputField.text.length > 0 && tagInputField.text.startsWith(root.commandPrefix)
            property int selectedIndex: 0
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                id: commandSuggestionRepeater
                model: {
                    commandSuggestions.selectedIndex = 0
                    return root.suggestionList.slice(0, 10)
                }
                delegate: ApiCommandButton {
                    id: cmdButton
                    buttonText: modelData.name
                    active: commandSuggestions.selectedIndex === index
                    onClicked: commandSuggestions.acceptCommand(modelData.name)
                }
            }

            function acceptCommand(cmd) {
                tagInputField.text = cmd + " "
                tagInputField.cursorPosition = tagInputField.text.length
                tagInputField.forceActiveFocus()
            }

            function acceptSelectedCommand() {
                if (commandSuggestions.selectedIndex >= 0 && commandSuggestions.selectedIndex < commandSuggestionRepeater.count) {
                    commandSuggestions.acceptCommand(root.suggestionList[commandSuggestions.selectedIndex].name)
                }
            }
        }

        FlowButtonGroup {
            id: tagSuggestions
            visible: root.suggestionList.length > 0 && tagInputField.text.length > 0 && !tagInputField.text.startsWith(root.commandPrefix)
            property int selectedIndex: 0
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                id: tagSuggestionRepeater
                model: {
                    tagSuggestions.selectedIndex = 0
                    return root.suggestionList.slice(0, 10)
                }
                delegate: ApiCommandButton {
                    buttonText: "#" + (modelData.name ?? "") + (modelData.count !== undefined ? (" · " + modelData.count) : "")
                    active: tagSuggestions.selectedIndex === index
                    onClicked: tagSuggestions.acceptSuggestion(modelData)
                }
            }

            function acceptSuggestion(suggestion) {
                const raw = tagInputField.text.trim()
                const words = raw.length > 0 ? raw.split(/\s+/) : []
                const tagName = suggestion?.name ?? ""
                const tagId = suggestion?.id ?? ""
                if (tagName.length === 0) return

                if (tagId.length > 0) {
                    tagInputField.text = "id:" + tagId + " "
                    tagInputField.cursorPosition = tagInputField.text.length
                    tagInputField.forceActiveFocus()
                    return
                }
                if (words.length > 0) {
                    const last = words[words.length - 1]
                    const needsHash = last.startsWith("#") || /\s+/.test(tagName)
                    words[words.length - 1] = (needsHash ? "#" : "") + tagName
                } else {
                    words.push("#" + tagName)
                }
                tagInputField.text = words.join(" ") + " "
                tagInputField.cursorPosition = tagInputField.text.length
                tagInputField.forceActiveFocus()
            }

            function acceptSelectedTag() {
                if (tagSuggestions.selectedIndex >= 0 && tagSuggestions.selectedIndex < tagSuggestionRepeater.count) {
                    tagSuggestions.acceptSuggestion(root.suggestionList[tagSuggestions.selectedIndex])
                }
            }
        }

        // ── 3. Bottom Borderless Pill Search Input ───────────────────────────
        Rectangle {
            id: tagInputContainer
            Layout.fillWidth: true
            implicitHeight: Math.max(44, inputRow.implicitHeight + 8)
            radius: 22
            color: tagInputField.activeFocus ? root.cTrackFocus : root.cTrackBg
            Behavior on color { ColorAnimation { duration: 120 } }

            RowLayout {
                id: inputRow
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 6
                spacing: 8

                WIcon {
                    text: "search"
                    font.pixelSize: 18
                    filled: tagInputField.activeFocus
                    color: tagInputField.activeFocus ? Theme.accent : Theme.subtext
                }

                TextArea {
                    id: tagInputField
                    Layout.fillWidth: true
                    wrapMode: TextArea.Wrap
                    padding: 6
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.onAccent
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.Normal
                    renderType: Text.QtRendering
                    font.hintingPreference: Font.PreferNoHinting
                    placeholderText: "Search Wallhaven tags, or '/' for commands…"
                    placeholderTextColor: Qt.alpha(Theme.text, 0.40)
                    background: null

                    property Timer searchTimer: Timer {
                        interval: root.tagSuggestionDelay
                        repeat: false
                        onTriggered: {
                            const trimmed = (tagInputField.text || "").trim()
                            if (trimmed.length === 0 || trimmed.startsWith("id:")) return
                            const hashIdx = trimmed.lastIndexOf("#")
                            let q = hashIdx !== -1
                                ? trimmed.substring(hashIdx + 1).trim()
                                : (trimmed.split(/\s+/).pop() || "")
                            if (q.length < 2) return
                            Wallhaven.triggerTagSearch(q, undefined, root.activeProviderId)
                        }
                    }

                    onTextChanged: {
                        if (tagInputField.text.length === 0) {
                            root.suggestionQuery = ""
                            root.suggestionList = []
                            searchTimer.stop()
                            return
                        }
                        if (tagInputField.text.startsWith(root.commandPrefix)) {
                            root.suggestionQuery = tagInputField.text
                            root.suggestionList = root.allCommands
                                .filter(cmd => cmd.name.startsWith(tagInputField.text.substring(1)))
                                .map(cmd => ({ name: `${root.commandPrefix}${cmd.name}`, description: `${cmd.description}` }))
                            searchTimer.stop()
                            return
                        }
                        searchTimer.restart()
                    }

                    function accept() {
                        root.handleInput(text)
                        text = ""
                    }

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Tab) {
                            if (!tagInputField.text.startsWith(root.commandPrefix) && root.suggestionList.length > 0)
                                tagSuggestions.acceptSelectedTag()
                            else
                                commandSuggestions.acceptSelectedCommand()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up) {
                            if (!tagInputField.text.startsWith(root.commandPrefix) && root.suggestionList.length > 0)
                                tagSuggestions.selectedIndex = Math.max(0, tagSuggestions.selectedIndex - 1)
                            else
                                commandSuggestions.selectedIndex = Math.max(0, commandSuggestions.selectedIndex - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down) {
                            if (!tagInputField.text.startsWith(root.commandPrefix) && root.suggestionList.length > 0)
                                tagSuggestions.selectedIndex = Math.min(root.suggestionList.length - 1, tagSuggestions.selectedIndex + 1)
                            else
                                commandSuggestions.selectedIndex = Math.min(root.suggestionList.length - 1, commandSuggestions.selectedIndex + 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
                            if (event.modifiers & Qt.ShiftModifier) {
                                tagInputField.insert(tagInputField.cursorPosition, "\n")
                                event.accepted = true
                            } else {
                                const inputText = tagInputField.text
                                root.handleInput(inputText)
                                tagInputField.clear()
                                event.accepted = true
                            }
                        }
                    }
                }

                Matus.MatusIconButton {
                    visible: tagInputField.text.length > 0
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    buttonSize: 28
                    iconSize: 15
                    iconName: "close"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: Qt.alpha(Theme.text, 0.08)
                    hoverColor: Qt.alpha(Theme.accent, 0.20)
                    iconColor: Theme.subtext
                    hoverIconColor: Theme.text
                    rippleColor: Theme.accent
                    WToolTip {
                        visible: parent.hovered
                        text: "Clear search"
                    }
                    onClicked: {
                        tagInputField.clear()
                        tagInputField.forceActiveFocus()
                    }
                }

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    Layout.alignment: Qt.AlignVCenter
                    buttonSize: 32
                    iconSize: 17
                    iconName: "arrow_upward"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    enabled: tagInputField.text.length > 0
                    bgColor: enabled ? Theme.accent : Qt.alpha(Theme.text, 0.06)
                    hoverColor: enabled ? Qt.lighter(Theme.accent, 1.08) : Qt.alpha(Theme.text, 0.06)
                    iconColor: enabled ? Theme.onAccent : Qt.alpha(Theme.subtext, 0.5)
                    hoverIconColor: Theme.onAccent
                    rippleColor: Theme.onAccent
                    WToolTip {
                        visible: parent.hovered && parent.enabled
                        text: "Search or run command"
                    }
                    onClicked: {
                        const inputText = tagInputField.text
                        root.handleInput(inputText)
                        tagInputField.clear()
                    }
                }
            }
        }
    }

    // ── 4. Obsidian Lightbox Preview Overlay ────────────────────────────────
    Rectangle {
        id: previewOverlay
        anchors.fill: parent
        z: 9999
        visible: Wallhaven.activePreview !== null
        color: root.cSurface
        radius: 18

        readonly property var previewTags: {
            const pid = String(Wallhaven.activePreview?.id ?? "")
            const detailed = pid !== "" ? (Wallhaven.wallpaperDetails?.[pid]?.tags ?? null) : null
            if (Array.isArray(detailed) && detailed.length > 0) {
                return detailed.map(t => String(t?.name ?? "")).filter(n => n.length > 0).slice(0, 12)
            }
            const raw = String(Wallhaven.activePreview?.tags ?? "").trim()
            if (raw.length === 0) return []
            return raw.split(/\s+/).filter(t => t.length > 0).slice(0, 12)
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: Wallhaven.activePreview = null
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                spacing: 8

                Rectangle {
                    implicitHeight: 28
                    implicitWidth: resText.implicitWidth + 16
                    radius: 14
                    color: root.cTileBg

                    WLabel {
                        id: resText
                        anchors.centerIn: parent
                        text: (Wallhaven.activePreview?.width ?? 0) + " × " + (Wallhaven.activePreview?.height ?? 0)
                        font.pixelSize: 12
                        weightAxis: 460
                        tabular: true
                        color: Theme.text
                    }
                }

                Rectangle {
                    visible: (Wallhaven.activePreview?.file_size ?? 0) > 0
                    implicitHeight: 28
                    implicitWidth: sizeText.implicitWidth + 16
                    radius: 14
                    color: root.cTileBg

                    WLabel {
                        id: sizeText
                        anchors.centerIn: parent
                        text: {
                            const w = Wallhaven.activePreview?.width ?? 0
                            const h = Wallhaven.activePreview?.height ?? 0
                            const ratio = (w > 0 && h > 0) ? (root.closestRatioCode(w / h).replace("x", ":") + " · ") : ""
                            const bytes = Wallhaven.activePreview?.file_size ?? 0
                            if (bytes >= 1048576) return ratio + (bytes / 1048576).toFixed(1) + " MB"
                            if (bytes >= 1024) return ratio + (bytes / 1024).toFixed(0) + " KB"
                            return ratio + bytes + " B"
                        }
                        font.pixelSize: 12
                        weightAxis: 440
                        tabular: true
                        color: Theme.subtext
                    }
                }

                Rectangle {
                    visible: root.actionStatus.length > 0
                    implicitHeight: 28
                    implicitWidth: statusPillRow.implicitWidth + 18
                    Layout.maximumWidth: 320
                    radius: 14
                    color: Qt.alpha(Theme.accent, 0.18)

                    RowLayout {
                        id: statusPillRow
                        anchors.centerIn: parent
                        spacing: 5
                        WIcon {
                            text: root.actionBusy ? "downloading" : "check_circle"
                            font.pixelSize: 14
                            filled: true
                            color: Theme.accent
                        }
                        WLabel {
                            text: root.actionStatus
                            color: Theme.accent
                            font.pixelSize: 12
                            weightAxis: 460
                            elide: Text.ElideRight
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 30
                    buttonHeight: 30
                    fixedRounding: true
                    fixedRadius: 15
                    horizontalPadding: 13
                    fontSize: 12
                    fontWeightAxis: 450
                    iconSize: 15
                    iconName: "arrow_back"
                    text: "Gallery"
                    accentColor: Theme.accent
                    onAccentColor: Theme.onAccent
                    inactiveColor: root.cTileBg
                    WToolTip {
                        visible: parent.isHovered
                        text: "Return to gallery (Esc)"
                    }
                    onClicked: Wallhaven.activePreview = null
                }
            }

            // Rounded Preview Viewport
            Item {
                id: previewViewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                readonly property real imgAspect: {
                    const w = Wallhaven.activePreview?.width ?? 0
                    const h = Wallhaven.activePreview?.height ?? 0
                    if (w > 0 && h > 0) return w / h
                    if (previewImg.implicitHeight > 0) return previewImg.implicitWidth / previewImg.implicitHeight
                    return 16 / 9
                }
                readonly property real fitWidth: (previewViewport.height > 0 && (previewViewport.width / previewViewport.height) > imgAspect)
                    ? (previewViewport.height * imgAspect) : previewViewport.width
                readonly property real fitHeight: (fitWidth / Math.max(0.1, imgAspect))

                Item {
                    id: previewImgBox
                    anchors.centerIn: parent
                    width: Math.max(1, previewViewport.fitWidth)
                    height: Math.max(1, previewViewport.fitHeight)

                    Image {
                        id: previewImg
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        cache: false
                        sourceSize: Qt.size(1600, 1200)
                        source: Wallhaven.activePreview ? (Wallhaven.activePreview.sample_url ?? Wallhaven.activePreview.preview_url ?? Wallhaven.activePreview.file_url ?? "") : ""
                    }

                    layer.enabled: width > 1 && height > 1
                    layer.smooth: true
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: previewImgBox.width
                            height: previewImgBox.height
                            radius: 14
                        }
                    }
                }

                BusyIndicator {
                    anchors.centerIn: parent
                    running: previewImg.status === Image.Loading
                    visible: running
                }
            }

            // Clickable Tag Chips (search related wallpapers)
            Flickable {
                visible: previewOverlay.previewTags.length > 0
                Layout.fillWidth: true
                implicitHeight: 28
                contentWidth: previewTagsRow.implicitWidth
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                RowLayout {
                    id: previewTagsRow
                    spacing: 6

                    Repeater {
                        model: previewOverlay.previewTags
                        delegate: Rectangle {
                            required property string modelData
                            implicitHeight: 26
                            implicitWidth: ptLbl.implicitWidth + 18
                            radius: 13
                            clip: true
                            color: ptMa.containsMouse ? root.cTileHover : root.cTileBg

                            Matus.MatusRipple {
                                id: ptRipple
                                anchors.fill: parent
                                cornerRadius: 13
                                rippleColor: Theme.accent
                            }

                            WLabel {
                                id: ptLbl
                                anchors.centerIn: parent
                                text: "#" + modelData.replace(/_/g, " ")
                                font.pixelSize: 11
                                weightAxis: 430
                                color: ptMa.containsMouse ? Theme.text : Theme.subtext
                                z: 2
                            }

                            MouseArea {
                                id: ptMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: (mouse) => ptRipple.triggerRipple(mouse.x, mouse.y)
                                onClicked: {
                                    Wallhaven.activePreview = null
                                    root.selectedDiscoveryIndex = -1
                                    root.requestWallpapers([modelData], 1, true,
                                        Wallhaven.activeSearchCategory, root.activeProviderId)
                                }
                            }
                        }
                    }
                }
            }

            // Expandable "Save to Any Theme" Destination Strip
            Item {
                id: themeSaveDrawer
                Layout.fillWidth: true
                Layout.preferredHeight: root.saveThemePickerOpen ? themeSaveCard.implicitHeight : 0
                implicitHeight: Layout.preferredHeight
                opacity: root.saveThemePickerOpen ? 1 : 0
                visible: Layout.preferredHeight > 0.5 || opacity > 0.01
                enabled: root.saveThemePickerOpen
                clip: true

                Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 130 } }

                Rectangle {
                    id: themeSaveCard
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    implicitHeight: themeSaveCol.implicitHeight + 28
                    radius: 18
                    color: root.cCardBg

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {}
                    }

                    ColumnLayout {
                        id: themeSaveCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            WIcon {
                                text: "folder_copy"
                                font.pixelSize: 15
                                filled: true
                                color: Theme.accent
                            }
                            WLabel {
                                text: "Save copy to any theme folder"
                                font.pixelSize: 12
                                weightAxis: 470
                                color: Theme.text
                            }
                            WLabel {
                                Layout.fillWidth: true
                                text: "~/Pictures/Wallpapers/<Theme>/"
                                font.pixelSize: 11
                                color: Theme.subtext
                                elide: Text.ElideLeft
                            }
                            Matus.MatusIconButton {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                buttonSize: 24
                                iconSize: 14
                                iconName: "close"
                                restShape: Matus.MaterialShape.Shape.Circle
                                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                                engage: Matus.MatusIconButton.Engage.Leap
                                bgColor: root.cTileBg
                                hoverColor: Qt.alpha(Theme.accent, 0.20)
                                iconColor: Theme.subtext
                                hoverIconColor: Theme.text
                                rippleColor: Theme.accent
                                onClicked: root.saveThemePickerOpen = false
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.themeDestinations
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool isSaved: !!root.savedInPreviewFolders[modelData.name]
                                    readonly property bool isActiveTheme: !modelData.isGeneral && root.resolvedThemeName.toLowerCase() === modelData.name.toLowerCase()

                                    implicitHeight: 32
                                    implicitWidth: destRow.implicitWidth + 20
                                    radius: 16
                                    clip: true
                                    color: isSaved
                                        ? Theme.accent
                                        : (destMa.containsMouse ? root.cTileHover : root.cTileBg)
                                    opacity: root.actionBusy ? 0.55 : 1.0
                                    scale: destMa.pressed ? 0.96 : 1.0

                                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                                    Matus.MatusRipple {
                                        id: destRipple
                                        anchors.fill: parent
                                        cornerRadius: 16
                                        rippleColor: isSaved ? Theme.onAccent : Theme.accent
                                    }

                                    RowLayout {
                                        id: destRow
                                        anchors.centerIn: parent
                                        spacing: 7
                                        z: 2

                                        Rectangle {
                                            visible: !modelData.isGeneral && !isSaved
                                            Layout.preferredWidth: 9
                                            Layout.preferredHeight: 9
                                            radius: 4.5
                                            color: modelData.color || Theme.accent
                                        }

                                        WIcon {
                                            visible: isSaved || modelData.isGeneral
                                            text: isSaved ? "check" : "folder"
                                            font.pixelSize: 14
                                            filled: isSaved
                                            color: isSaved ? Theme.onAccent : Theme.subtext
                                        }

                                        WLabel {
                                            text: modelData.name + (isActiveTheme ? " · active" : "")
                                            font.pixelSize: 12
                                            weightAxis: (isSaved || isActiveTheme) ? 470 : 430
                                            color: isSaved ? Theme.onAccent : Theme.text
                                        }
                                    }

                                    MouseArea {
                                        id: destMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.actionBusy
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: (mouse) => destRipple.triggerRipple(mouse.x, mouse.y)
                                        onClicked: root.startPreviewAction(false, modelData.name)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Bottom Expressive Action Buttons
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                spacing: 8

                Item { Layout.fillWidth: true }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 36
                    buttonHeight: 36
                    fixedRounding: true
                    fixedRadius: 18
                    horizontalPadding: 16
                    fontSize: 12
                    fontWeightAxis: 480
                    iconSize: 16
                    iconName: "wallpaper"
                    text: "Set as Wallpaper"
                    active: true
                    enabled: !root.actionBusy
                    accentColor: Theme.accent
                    onAccentColor: Theme.onAccent
                    onClicked: root.startPreviewAction(true)
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 36
                    buttonHeight: 36
                    fixedRounding: true
                    fixedRadius: 18
                    horizontalPadding: 15
                    fontSize: 12
                    fontWeightAxis: 450
                    iconSize: 16
                    iconName: "download"
                    text: "Save to " + root.defaultTargetFolderLabel()
                    enabled: !root.actionBusy
                    accentColor: Theme.accent
                    onAccentColor: Theme.onAccent
                    inactiveColor: root.cTileBg
                    onClicked: root.startPreviewAction(false)
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 36
                    buttonHeight: 36
                    fixedRounding: true
                    fixedRadius: 18
                    horizontalPadding: 15
                    fontSize: 12
                    fontWeightAxis: 460
                    iconSize: 16
                    iconName: "folder_copy"
                    text: "Save to theme"
                    active: root.saveThemePickerOpen
                    enabled: !root.actionBusy
                    accentColor: Theme.accent
                    onAccentColor: Theme.onAccent
                    inactiveColor: root.cTileBg
                    WToolTip {
                        visible: parent.isHovered
                        text: "Pick any theme folder to save a copy"
                    }
                    onClicked: root.saveThemePickerOpen = !root.saveThemePickerOpen
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 36
                    buttonHeight: 36
                    fixedRounding: true
                    fixedRadius: 18
                    horizontalPadding: 14
                    fontSize: 12
                    fontWeightAxis: 450
                    iconSize: 16
                    iconName: "open_in_new"
                    text: "Open Link"
                    accentColor: Theme.accent
                    onAccentColor: Theme.onAccent
                    inactiveColor: root.cTileBg
                    onClicked: {
                        if (!Wallhaven.activePreview) return
                        const url = Wallhaven.activePreview.source || Wallhaven.activePreview.file_url || ("https://wallhaven.cc/w/" + Wallhaven.activePreview.id)
                        Qt.openUrlExternally(url)
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
