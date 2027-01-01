pragma ComponentBehavior: Bound
import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import "../../modules/wallhaven"
import "../../modules/matusnip" as Matus

FocusScope {
    id: tracker
    focus: true

    property var saved: []
    property var results: []
    property bool library: false
    property bool ready: false
    property string storageError: ""
    property string networkError: ""
    property var request: null
    property double now: Date.now() / 1000

    readonly property string query: search.text.trim()
    readonly property bool browsing: !library || query.length > 0
    readonly property var entries: browsing ? results : saved.slice().sort((a, b) => when(a) - when(b))
    readonly property var next: !query && entries.length && when(entries[0]) < Infinity ? entries[0] : null
    readonly property var listEntries: tracker.next ? entries.slice(1) : entries

    readonly property bool glassOn: typeof Prefs !== "undefined" && Boolean(Prefs.modulesGlassEnabled)
    readonly property color rowSurface: Matus.Theming.surfaceContainerLow
    readonly property color rowHover: Matus.Theming.surfaceContainerHigh
    readonly property color controlSurface: Matus.Theming.surfaceContainerHigh
    readonly property color heroSurface: Qt.alpha(Theme.m3.surface_container ?? Theme.surfaceHigh, glassOn ? 0.72 : 1.0)
    readonly property color hairline: Qt.alpha(Theme.m3.outline_variant ?? Theme.outline, glassOn ? 0.34 : 0.45)

    readonly property int trackedCount: saved.length
    readonly property int totalKnownEpisodes: saved.reduce((sum, s) => sum + (s?.episodes > 0 ? s.episodes : 0), 0)
    readonly property int totalWatchedKnown: saved.reduce((sum, s) => sum + (s?.episodes > 0 ? Math.min(s.watched || 0, s.episodes) : 0), 0)
    readonly property int completedCount: saved.filter(s => s?.episodes > 0 && (s.watched || 0) >= s.episodes).length

    function when(show): real {
        const time = show?.nextAiringEpisode?.airingAt
        return time > now ? time : Infinity
    }
    function nameOf(show): string { return show?.title?.english || show?.title?.romaji || "" }
    function dateOf(show): string {
        if (!show) return ""
        if (when(show) === Infinity) {
            if (show.nextAiringEpisode) return "Checking next air date"
            return ({
                FINISHED: "Finished",
                CANCELLED: "Cancelled",
                HIATUS: "On hiatus",
                NOT_YET_RELEASED: "Premiere date pending"
            })[show.status] || "Air date pending"
        }
        const d = new Date(when(show) * 1000)
        return "Ep " + show.nextAiringEpisode.episode + "  ·  " + Qt.formatDateTime(d, "ddd, d MMM  ·  h:mm AP")
    }
    function countdown(show): string {
        const mins = Math.ceil((when(show) - now) / 60)
        if (mins >= 1440) return Math.floor(mins / 1440) + "d " + Math.floor(mins / 60) % 24 + "h"
        return (mins >= 60 ? Math.floor(mins / 60) + "h " : "") + mins % 60 + "m"
    }
    function progressOf(show): real {
        if (!show || !show.episodes || show.episodes <= 0) return 0
        return Math.max(0, Math.min(1, (show.watched || 0) / show.episodes))
    }
    function isComplete(show): bool {
        return !!show && show.episodes > 0 && (show.watched || 0) >= show.episodes
    }
    function isSaved(show): bool {
        return !!show && saved.some(s => s.id === show.id)
    }
    function store(rows: var): void {
        if (!ready) return
        saved = rows
        storageError = ""
        stateFile.setText(JSON.stringify(rows))
    }
    function bookmark(show: var): void {
        if (!show) return
        const found = saved.some(s => s.id === show.id)
        store(found ? saved.filter(s => s.id !== show.id) : saved.concat([Object.assign({}, show, { watched: 0 })]))
    }
    function step(id: int, delta: int): void {
        store(saved.map(s => s.id !== id ? s : Object.assign({}, s, {
            watched: Math.max(0, Math.min(s.episodes || Infinity, (s.watched || 0) + delta))
        })))
    }
    function start(rows: var): void {
        saved = rows
        ready = true
        library = rows.length > 0
        refresh()
    }

    FileView {
        id: stateFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/dynamic-you-anime.json"
        printErrors: false
        blockWrites: true
        onLoaded: {
            if (tracker.ready) return
            try {
                const rows = JSON.parse(text())
                if (!Array.isArray(rows) || !rows.every(s => s?.id && s.title && Number.isInteger(s.watched))) throw Error()
                tracker.start(rows)
            } catch (_) {
                tracker.storageError = "Could not read watchlist. Saved data left untouched."
            }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) tracker.start([])
            else tracker.storageError = "Could not open watchlist"
        }
        onSaveFailed: tracker.storageError = "Watchlist changes could not be saved"
    }

    function cancel(): void {
        timeout.stop()
        const old = request
        request = null
        if (old) old.abort()
    }
    function refresh(): void {
        debounce.stop()
        cancel()
        networkError = ""
        if (!ready || (!browsing && !saved.length)) return
        const ids = browsing ? [] : saved.map(s => s.id)
        fetchPage(ids, [])
    }
    function fetchPage(ids: var, collected: var): void {
        const chunk = ids.slice(0, 40)
        const args = chunk.length ? "id_in:[" + chunk.join(",") + "]"
            : query ? "search:$term,sort:SEARCH_MATCH" : "status:RELEASING,format:TV,sort:TRENDING_DESC"
        const doc = "query" + (query ? "($term:String)" : "") + "{Page(perPage:" + (chunk.length || 20)
            + "){media(type:ANIME,isAdult:false," + args + "){id title{english romaji} coverImage{large} bannerImage status episodes seasonYear nextAiringEpisode{episode airingAt}}}}"
        const xhr = new XMLHttpRequest()
        request = xhr
        xhr.onreadystatechange = function() {
            if (tracker.request !== xhr || xhr.readyState !== XMLHttpRequest.DONE) return
            timeout.stop()
            tracker.request = null
            try {
                if (xhr.status !== 200) throw Error()
                const shows = collected.concat(JSON.parse(xhr.responseText).data.Page.media)
                if (ids.length > 40) {
                    tracker.fetchPage(ids.slice(40), shows)
                } else if (ids.length) {
                    const updated = tracker.saved.map(s => {
                        const fresh = shows.find(r => r.id === s.id)
                        return fresh ? Object.assign({}, fresh, { watched: s.watched }) : s
                    })
                    if (JSON.stringify(updated) !== JSON.stringify(tracker.saved)) tracker.store(updated)
                } else {
                    tracker.results = tracker.query ? shows : shows.sort((a, b) => tracker.when(a) - tracker.when(b))
                    list.positionViewAtBeginning()
                }
            } catch (_) {
                tracker.networkError = xhr.status === 429 ? "AniList is busy. Retry in a minute." : "Schedule unavailable. Try refreshing."
            }
        }
        xhr.open("POST", "https://graphql.anilist.co")
        xhr.setRequestHeader("Content-Type", "application/json")
        timeout.restart()
        xhr.send(JSON.stringify({ query: doc, variables: query ? { term: query } : {} }))
    }

    Component.onDestruction: cancel()
    Timer {
        id: timeout
        interval: 12000
        onTriggered: {
            tracker.cancel()
            tracker.networkError = "AniList timed out. Try refreshing."
        }
    }
    Timer { id: debounce; interval: 450; onTriggered: tracker.refresh() }
    Timer {
        interval: 30000
        running: tracker.visible
        repeat: true
        onTriggered: {
            const before = tracker.now
            tracker.now = Date.now() / 1000
            if (!tracker.request && !tracker.query && (Math.floor(before / 600) !== Math.floor(tracker.now / 600)
                || tracker.entries.some(s => s.nextAiringEpisode?.airingAt > before && s.nextAiringEpisode.airingAt <= tracker.now)))
                tracker.refresh()
        }
    }
    onQueryChanged: {
        cancel()
        results = []
        networkError = ""
        debounce.restart()
    }
    function selectTab(mine: bool): void {
        library = mine
        search.clear()
        list.positionViewAtBeginning()
        refresh()
    }

    component Caption: Text {
        renderType: font.family === Theme.fontFamilyIcon ? Text.CurveRendering : Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        font.family: Matus.Theming.fontFamily
        font.pixelSize: 13
        color: Theme.text
        elide: Text.ElideRight
        textFormat: Text.PlainText
        maximumLineCount: 1
    }

    // M3 Expressive connected episode stepper (-  24/26  +)
    component EpisodeStepper: Item {
        id: group
        required property var show
        property bool compact: false
        readonly property bool canDec: !!show && (show.watched || 0) > 0
        readonly property bool canInc: !!show && (!show.episodes || (show.watched || 0) < show.episodes)
        readonly property bool complete: tracker.isComplete(show)
        readonly property int h: 32

        implicitHeight: h
        implicitWidth: row.implicitWidth

        Row {
            id: row
            height: group.h
            spacing: 2

            AbstractButton {
                id: decBtn
                width: group.h
                height: group.h
                enabled: group.canDec
                hoverEnabled: true
                padding: 0
                Accessible.name: "One fewer watched"
                onClicked: if (group.show) tracker.step(group.show.id, -1)
                HoverHandler { cursorShape: decBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                background: Rectangle {
                    topLeftRadius: group.h / 2
                    bottomLeftRadius: group.h / 2
                    topRightRadius: decBtn.down ? 9 : 4
                    bottomRightRadius: topRightRadius
                    color: decBtn.down || decBtn.hovered
                        ? Qt.alpha(Theme.text, 0.14)
                        : Qt.alpha(Theme.text, 0.07)
                    opacity: decBtn.enabled ? 1 : 0.35
                    border.width: decBtn.visualFocus ? 1 : 0
                    border.color: Theme.accent
                    Behavior on color { Matus.MatusColorAnim { duration: 120 } }
                }
                contentItem: Item {
                    Caption {
                        anchors.centerIn: parent
                        text: "remove"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        color: Theme.text
                        opacity: decBtn.enabled ? 0.9 : 0.45
                    }
                }
                WToolTip { visible: decBtn.hovered && decBtn.enabled; text: "One fewer watched" }
            }

            Rectangle {
                height: group.h
                width: Math.max(group.compact ? 44 : 48, countText.implicitWidth + 14)
                radius: 4
                color: group.complete
                    ? Qt.alpha(Theme.m3.tertiary ?? Theme.accent, 0.18)
                    : (group.show?.watched || 0) > 0
                        ? Qt.alpha(Theme.accent, 0.13)
                        : Qt.alpha(Theme.text, 0.06)
                Behavior on color { Matus.MatusColorAnim { duration: 160 } }
                Caption {
                    id: countText
                    anchors.centerIn: parent
                    text: (group.show?.watched ?? 0) + (group.show?.episodes ? "/" + group.show.episodes : "")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    color: group.complete
                        ? (Theme.m3.tertiary ?? Theme.accent)
                        : (group.show?.watched || 0) > 0
                            ? Theme.accent
                            : Theme.subtext
                }
            }

            AbstractButton {
                id: incBtn
                width: group.h
                height: group.h
                enabled: group.canInc
                hoverEnabled: true
                padding: 0
                Accessible.name: "Mark next episode watched"
                onClicked: if (group.show) tracker.step(group.show.id, 1)
                HoverHandler { cursorShape: incBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                background: Rectangle {
                    topLeftRadius: incBtn.down ? 9 : 4
                    bottomLeftRadius: topLeftRadius
                    topRightRadius: group.h / 2
                    bottomRightRadius: group.h / 2
                    color: incBtn.down
                        ? Qt.alpha(Theme.accent, 0.34)
                        : incBtn.hovered
                            ? Qt.alpha(Theme.accent, 0.24)
                            : Qt.alpha(Theme.text, 0.07)
                    opacity: incBtn.enabled ? 1 : 0.35
                    border.width: incBtn.visualFocus ? 1 : 0
                    border.color: Theme.accent
                    Behavior on color { Matus.MatusColorAnim { duration: 120 } }
                }
                contentItem: Item {
                    Caption {
                        anchors.centerIn: parent
                        text: "add"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        color: incBtn.hovered && incBtn.enabled ? Theme.accent : Theme.text
                        opacity: incBtn.enabled ? 0.95 : 0.45
                    }
                }
                WToolTip { visible: incBtn.hovered && incBtn.enabled; text: "Mark next episode watched" }
            }
        }
    }

    // Quiet bookmark toggle in Watchlist; crisp accent save action in Airing/Search
    component MarkButton: AbstractButton {
        id: markBtn
        required property var show
        property bool quietWhenSaved: false
        readonly property bool marked: tracker.isSaved(show)
        readonly property bool calmSaved: marked && quietWhenSaved

        implicitWidth: 32
        implicitHeight: 32
        padding: 0
        hoverEnabled: true
        Accessible.name: marked ? "Remove from watchlist" : "Save to watchlist"
        onClicked: tracker.bookmark(show)
        HoverHandler { cursorShape: Qt.PointingHandCursor }

        background: Rectangle {
            radius: ButtonShape.radius(height, markBtn.down, markBtn.marked)
            color: markBtn.calmSaved
                ? (markBtn.hovered || markBtn.down ? Qt.alpha(Theme.error, 0.16) : "transparent")
                : markBtn.marked
                    ? Theme.accent
                    : (markBtn.down ? Qt.alpha(Theme.text, 0.16) : markBtn.hovered ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.text, 0.07))
            border.width: markBtn.visualFocus ? 1 : 0
            border.color: Theme.accent
            Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on color { Matus.MatusColorAnim { duration: 130 } }
        }
        contentItem: Item {
            Caption {
                anchors.centerIn: parent
                text: markBtn.calmSaved && markBtn.hovered ? "bookmark_remove"
                    : markBtn.marked ? "bookmark" : "bookmark_add"
                font.family: Theme.fontFamilyIcon
                font.pixelSize: 17
                font.variableAxes: ({ "FILL": markBtn.marked ? 1 : 0, "wght": 500 })
                opacity: markBtn.calmSaved && !markBtn.hovered ? 0.48 : 1.0
                color: markBtn.calmSaved
                    ? (markBtn.hovered ? Theme.error : Theme.subtext)
                    : markBtn.marked
                        ? Theme.onAccent
                        : Theme.text
            }
        }
        WToolTip {
            visible: markBtn.hovered
            text: markBtn.marked ? "Remove from watchlist" : "Save to watchlist"
        }
    }

    component WatchBar: Rectangle {
        id: bar
        required property real value
        required property bool complete
        implicitHeight: 4
        radius: 2
        color: Qt.alpha(Theme.text, 0.10)
        Rectangle {
            height: parent.height
            width: Math.max(bar.value > 0 ? parent.height : 0, parent.width * bar.value)
            radius: parent.radius
            color: bar.complete ? (Theme.m3.tertiary ?? Theme.accent) : Theme.accent
            Behavior on width { Matus.MatusAnim { type: Matus.MatusAnim.DefaultEffects } }
            Behavior on color { Matus.MatusColorAnim { duration: 160 } }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // ── Header ──────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Matus.MaterialShape {
                implicitSize: 36
                shape: tracker.library ? Matus.MaterialShape.Shape.Cookie9Sided : Matus.MaterialShape.Shape.Sunny
                color: Matus.Theming.secondaryContainer
                Caption {
                    anchors.centerIn: parent
                    text: "live_tv"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 18
                    color: Matus.Theming.secondaryContainerOn
                }
            }

            Caption {
                text: "Anime"
                font.pixelSize: 21
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            // Segmented M3 pill switcher
            Rectangle {
                id: tabs
                implicitWidth: 224
                implicitHeight: 38
                radius: 19
                color: Matus.Theming.surfaceContainerLow
                border.width: 1
                border.color: tracker.hairline
                readonly property real slotWidth: (width - 6) / 2

                Rectangle {
                    x: tracker.library ? 3 : 3 + tabs.slotWidth
                    y: 3
                    width: tabs.slotWidth
                    height: 32
                    radius: 16
                    color: Theme.accent
                    visible: !tracker.query
                    Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                }

                Repeater {
                    model: 2
                    AbstractButton {
                        id: tab
                        required property int index
                        readonly property bool mine: index === 0
                        readonly property bool selected: !tracker.query && tracker.library === mine
                        readonly property color ink: selected ? Theme.onAccent : Theme.subtext
                        x: 3 + index * tabs.slotWidth
                        y: 3
                        width: tabs.slotWidth
                        height: 32
                        padding: 0
                        hoverEnabled: true
                        text: mine ? "Watchlist" : "Airing"
                        Accessible.role: Accessible.PageTab
                        Accessible.selected: selected
                        onClicked: tracker.selectTab(mine)
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        background: Rectangle {
                            radius: 15
                            color: Qt.alpha(tab.selected ? Theme.onAccent : Theme.text, tab.down ? 0.14 : tab.hovered ? 0.08 : 0)
                            border.width: tab.visualFocus ? 1 : 0
                            border.color: tab.ink
                        }
                        contentItem: Item {
                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                Caption {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tab.mine ? "bookmarks" : "sensors"
                                    font.family: Theme.fontFamilyIcon
                                    font.pixelSize: 15
                                    color: tab.ink
                                }
                                Caption {
                                    text: tab.text
                                    font.pixelSize: 13
                                    font.weight: tab.selected ? Font.DemiBold : Font.Medium
                                    color: tab.ink
                                }
                                Caption {
                                    visible: tab.mine && tracker.trackedCount > 0
                                    text: String(tracker.trackedCount)
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    color: tab.ink
                                    opacity: tab.selected ? 0.85 : 0.72
                                }
                            }
                        }
                    }
                }
            }

            AbstractButton {
                id: closeBtn
                implicitWidth: 32
                implicitHeight: 32
                padding: 0
                hoverEnabled: true
                Accessible.name: "Close"
                onClicked: root.collapseToIdle()
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    radius: ButtonShape.radius(height, closeBtn.down, false)
                    color: closeBtn.down ? Qt.alpha(Theme.text, 0.18)
                        : closeBtn.hovered ? Qt.alpha(Theme.text, 0.12)
                        : Matus.Theming.surfaceContainerLow
                    border.width: 1
                    border.color: tracker.hairline
                    Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                }
                contentItem: Item {
                    Caption {
                        anchors.centerIn: parent
                        text: "close"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 17
                        color: closeBtn.hovered ? Theme.text : Theme.subtext
                    }
                }
                WToolTip { visible: closeBtn.hovered; text: "Close" }
            }
        }

        // ── Search Bar ──────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 20
            color: Matus.Theming.surfaceContainerLow
            border.width: 1
            border.color: search.activeFocus ? Theme.accent : tracker.hairline
            Behavior on border.color { Matus.MatusColorAnim { duration: 140 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 8
                spacing: 8
                Caption {
                    text: "search"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 18
                    color: search.activeFocus ? Theme.accent : Theme.subtext
                }
                TextField {
                    id: search
                    Layout.fillWidth: true
                    placeholderText: "Search anime by title"
                    color: Theme.text
                    placeholderTextColor: Qt.alpha(Theme.subtext, 0.78)
                    selectionColor: Theme.primaryContainer
                    selectedTextColor: Theme.fgPrimaryContainer
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 14
                    background: null
                    leftPadding: 0
                    rightPadding: 0
                    onAccepted: tracker.refresh()
                    Keys.onEscapePressed: { if (text) clear(); else root.collapseToIdle() }
                }
                GalleryButton {
                    visible: !!search.text
                    implicitWidth: 26
                    implicitHeight: 26
                    iconName: "close"
                    quiet: true
                    tooltip: "Clear search"
                    onClicked: search.clear()
                }
            }
        }

        Caption {
            Layout.fillWidth: true
            visible: !!text
            text: tracker.storageError || tracker.networkError
            font.pixelSize: 12
            color: Theme.error
        }

        // ── Featured "Up Next" Hero (deduplicated from list below) ──────────
        Loader {
            Layout.fillWidth: true
            Layout.preferredHeight: 142
            active: !!tracker.next
            visible: active
            sourceComponent: Rectangle {
                id: feature
                readonly property var show: tracker.next
                readonly property bool hasBanner: !!(show?.bannerImage)
                readonly property bool savedHere: tracker.isSaved(show)
                radius: 20
                color: tracker.heroSurface
                border.width: 1
                border.color: tracker.hairline

                // Only the backdrop needs a rounded texture. Paint text and controls
                // directly into the window at the screen's native resolution.
                ClippingRectangle {
                    anchors.fill: parent
                    radius: feature.radius
                    color: "transparent"
                    Image {
                        anchors.fill: parent
                        source: feature.show?.bannerImage || feature.show?.coverImage?.large || ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: feature.hasBanner ? 820 : 220
                        asynchronous: true
                        opacity: feature.hasBanner ? 0.78 : 0.22
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.alpha(Theme.m3.surface_container_low ?? Theme.bg, 0.96) }
                            GradientStop { position: 0.56; color: Qt.alpha(Theme.m3.surface_container ?? Theme.bg, 0.88) }
                            GradientStop { position: 1; color: Qt.alpha(Theme.m3.surface_container ?? Theme.bg, feature.hasBanner ? 0.14 : 0.70) }
                        }
                    }
                }

                // Crisp portrait cover poster when no landscape banner is available
                ClippingRectangle {
                    visible: !feature.hasBanner
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 74
                    height: 106
                    radius: 12
                    color: Matus.Theming.secondaryContainer
                    border.width: 1
                    border.color: Qt.alpha(Theme.text, 0.14)
                    Caption {
                        anchors.centerIn: parent
                        font.family: Theme.fontFamilyIcon
                        text: "movie"
                        color: Matus.Theming.secondaryContainerOn
                        font.pixelSize: 22
                    }
                    Image {
                        anchors.fill: parent
                        source: feature.show?.coverImage?.large || ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 180
                        asynchronous: true
                    }
                }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14
                    anchors.rightMargin: feature.hasBanner ? 14 : 102
                    anchors.topMargin: 12
                    anchors.bottomMargin: 12
                    spacing: 3

                    // Status row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle {
                            implicitWidth: releaseRow.implicitWidth + 16
                            implicitHeight: 22
                            radius: 11
                            color: Theme.accent
                            Row {
                                id: releaseRow
                                anchors.centerIn: parent
                                spacing: 4
                                Caption {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "schedule"
                                    font.family: Theme.fontFamilyIcon
                                    font.pixelSize: 14
                                    color: Theme.onAccent
                                }
                                Caption {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: feature.show ? "Next in " + tracker.countdown(feature.show) : ""
                                    color: Theme.onAccent
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    // Show title
                    Caption {
                        Layout.fillWidth: true
                        Layout.maximumWidth: feature.hasBanner ? feature.width * 0.68 : feature.width
                        text: feature.show ? tracker.nameOf(feature.show) : ""
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Theme.text
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        lineHeight: 1.08
                    }

                    Caption {
                        Layout.fillWidth: true
                        text: feature.show ? tracker.dateOf(feature.show) : ""
                        font.pixelSize: 12
                        color: Theme.subtext
                    }

                    Item { Layout.fillHeight: true }

                    // Actionable progress bar + controls directly inside hero
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        WatchBar {
                            visible: !tracker.browsing && feature.show?.episodes > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            Layout.maximumWidth: feature.hasBanner ? 180 : Infinity
                            value: tracker.progressOf(feature.show)
                            complete: tracker.isComplete(feature.show)
                        }
                        Item { Layout.fillWidth: true; visible: tracker.browsing || !(feature.show?.episodes > 0) }
                        EpisodeStepper {
                            visible: !tracker.browsing && !!feature.show
                            show: feature.show
                            compact: true
                        }
                        MarkButton {
                            visible: tracker.browsing && !!feature.show
                            show: feature.show
                        }
                    }
                }
            }
        }

        // Subtle section caption when hero deduplicates row #1
        RowLayout {
            Layout.fillWidth: true
            visible: !!tracker.next && tracker.listEntries.length > 0
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            Layout.topMargin: 2
            Layout.bottomMargin: -2
            Caption {
                text: tracker.browsing ? "More airing soon" : "Later on your watchlist"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.subtext
                opacity: 0.86
            }
            Item { Layout.fillWidth: true }
            Caption {
                text: tracker.listEntries.length + (tracker.listEntries.length === 1 ? " show" : " shows")
                font.pixelSize: 11
                font.features: ({ "tnum": 1 })
                color: Theme.subtext
                opacity: 0.72
            }
        }

        // ── Grouped M3 Expressive List ──────────────────────────────────────
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            boundsBehavior: Flickable.StopAtBounds
            model: tracker.listEntries.length
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }

            Column {
                anchors.centerIn: parent
                visible: !tracker.entries.length && !tracker.networkError && !tracker.storageError
                spacing: 12
                Loader {
                    anchors.horizontalCenter: parent.horizontalCenter
                    active: parent.visible && !tracker.request && !debounce.running
                    sourceComponent: Item {
                        implicitWidth: 84
                        implicitHeight: 74
                        Matus.MaterialShape { x: 22; implicitSize: 38; shape: Matus.MaterialShape.Shape.Arrow; color: Matus.Theming.secondaryContainer }
                        Matus.MaterialShape { y: 36; implicitSize: 38; shape: Matus.MaterialShape.Shape.SoftBurst; color: Matus.Theming.primaryContainer }
                        Matus.MaterialShape { x: 46; y: 36; implicitSize: 36; rotation: -5; shape: Matus.MaterialShape.Shape.Slanted; color: Theme.m3.tertiary ?? Theme.accent }
                    }
                }
                Caption {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tracker.request || debounce.running ? "Checking AniList…"
                        : tracker.query ? "No matching anime"
                        : tracker.library ? "Bookmark a show from Airing or search to start."
                        : "No airing shows found"
                    color: Theme.subtext
                }
                GalleryButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !tracker.request && !debounce.running && !tracker.query && tracker.library
                    text: "Browse Airing"
                    iconName: "sensors"
                    primary: true
                    onClicked: tracker.selectTab(false)
                }
            }

            delegate: Rectangle {
                id: row
                required property int index
                readonly property var show: tracker.listEntries[index] ?? null
                readonly property bool isFirst: index === 0
                readonly property bool isLast: index === list.count - 1
                readonly property real progress: tracker.progressOf(show)
                readonly property bool complete: tracker.isComplete(show)

                width: list.width
                height: Math.min(70, Math.max(64, Math.floor((list.height - 3 * list.spacing) / 4)))
                radius: 6
                topLeftRadius: isFirst ? 18 : radius
                topRightRadius: topLeftRadius
                bottomLeftRadius: isLast ? 18 : radius
                bottomRightRadius: bottomLeftRadius
                color: rowHoverArea.containsMouse ? tracker.rowHover : tracker.rowSurface
                Behavior on color { Matus.MatusColorAnim { duration: 130 } }

                MouseArea {
                    id: rowHoverArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 11

                    ClippingRectangle {
                        implicitWidth: 38
                        implicitHeight: 50
                        radius: 10
                        color: Matus.Theming.secondaryContainer
                        Caption {
                            anchors.centerIn: parent
                            font.family: Theme.fontFamilyIcon
                            text: "movie"
                            color: Matus.Theming.secondaryContainerOn
                            font.pixelSize: 18
                        }
                        Image {
                            anchors.fill: parent
                            source: row.show?.coverImage?.large ?? ""
                            sourceSize.width: 100
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Caption {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: row.show ? tracker.nameOf(row.show) : ""
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                            lineHeight: 1.08
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            color: Theme.text
                        }
                        Caption {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            color: Theme.subtext
                            font.pixelSize: 12
                            text: row.show
                                ? (tracker.when(row.show) === Infinity && row.show.seasonYear ? row.show.seasonYear + "  ·  " : "") + tracker.dateOf(row.show)
                                : ""
                        }
                        WatchBar {
                            visible: !tracker.browsing && row.show?.episodes > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            Layout.topMargin: 2
                            value: row.progress
                            complete: row.complete
                        }
                    }

                    RowLayout {
                        visible: !tracker.browsing
                        spacing: 4
                        EpisodeStepper { show: row.show }
                        MarkButton { show: row.show; quietWhenSaved: true; visible: !!row.show }
                    }

                    MarkButton {
                        visible: tracker.browsing && !!row.show
                        show: row.show
                    }
                }
            }
        }

        // ── Footer ──────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            spacing: 8

            Caption {
                text: "AniList  ·  Local time"
                color: Theme.subtext
                font.pixelSize: 12
                opacity: 0.78
            }

            Caption {
                visible: !tracker.browsing && tracker.totalKnownEpisodes > 0
                text: "·  " + tracker.totalWatchedKnown + "/" + tracker.totalKnownEpisodes + " eps"
                    + (tracker.completedCount > 0 ? "  ·  " + tracker.completedCount + " done" : "")
                color: Theme.subtext
                font.pixelSize: 12
                font.features: ({ "tnum": 1 })
                opacity: 0.78
            }

            Item { Layout.fillWidth: true }

            AbstractButton {
                id: refreshBtn
                implicitHeight: 28
                implicitWidth: refreshRow.implicitWidth + 16
                padding: 0
                enabled: !tracker.request
                hoverEnabled: true
                Accessible.name: "Refresh"
                onClicked: tracker.refresh()
                HoverHandler { cursorShape: refreshBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                background: Rectangle {
                    radius: 14
                    color: refreshBtn.down ? Qt.alpha(Theme.text, 0.14)
                        : refreshBtn.hovered ? Qt.alpha(Theme.text, 0.09)
                        : "transparent"
                    Behavior on color { Matus.MatusColorAnim { duration: 120 } }
                }
                contentItem: Item {
                    Row {
                        id: refreshRow
                        anchors.centerIn: parent
                        spacing: 5
                        Caption {
                            id: refreshIcon
                            anchors.verticalCenter: parent.verticalCenter
                            text: "refresh"
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 15
                            color: refreshBtn.hovered ? Theme.text : Theme.subtext
                            RotationAnimator on rotation {
                                id: refreshSpin
                                from: 0
                                to: 360
                                duration: 850
                                loops: Animation.Infinite
                                running: !!tracker.request
                                onRunningChanged: if (!running) refreshIcon.rotation = 0
                            }
                        }
                        Caption {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tracker.request ? "Updating…" : "Refresh"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: refreshBtn.hovered ? Theme.text : Theme.subtext
                        }
                    }
                }
            }
        }
    }
}
