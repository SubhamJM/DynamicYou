pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import "./wallhaven"
import "./matusnip" as Matus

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
    readonly property var entries: browsing ? results : saved.slice().sort((a,b) => when(a) - when(b))
    readonly property var next: !query && entries.length && when(entries[0]) < Infinity ? entries[0] : null
    readonly property color plate: Theme.m3.surface_container ?? Theme.colors.card_bg

    function when(show) {
        const time = show.nextAiringEpisode?.airingAt
        return time > now ? time : Infinity
    }
    function nameOf(show) { return show.title.english || show.title.romaji }
    function dateOf(show) {
        if (when(show) === Infinity) {
            if (show.nextAiringEpisode) return "Checking next air date"
            return ({FINISHED:"Finished", CANCELLED:"Cancelled", HIATUS:"On hiatus",
                NOT_YET_RELEASED:"Premiere date pending"})[show.status] || "Air date pending"
        }
        const d = new Date(when(show) * 1000)
        return "Ep " + show.nextAiringEpisode.episode + "  ·  " + Qt.formatDateTime(d, "ddd, d MMM  ·  h:mm AP")
    }
    function countdown(show) {
        const mins = Math.ceil((when(show) - now) / 60)
        if (mins >= 1440) return Math.floor(mins / 1440) + "d " + Math.floor(mins / 60) % 24 + "h"
        return (mins >= 60 ? Math.floor(mins / 60) + "h " : "") + mins % 60 + "m"
    }
    function store(rows) {
        if (!ready) return
        saved = rows
        storageError = ""
        stateFile.setText(JSON.stringify(rows))
    }
    function bookmark(show) {
        const found = saved.some(s => s.id === show?.id)
        store(found ? saved.filter(s => s.id !== show.id) : saved.concat([Object.assign({}, show, {watched:0})]))
    }
    function step(id, delta) {
        store(saved.map(s => s.id !== id ? s : Object.assign({}, s, {
            watched: Math.max(0, Math.min(s.episodes || Infinity, s.watched + delta))
        })))
    }
    function start(rows) {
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
            } catch (_) { tracker.storageError = "Could not read watchlist. Saved data left untouched." }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) tracker.start([])
            else tracker.storageError = "Could not open watchlist"
        }
        onSaveFailed: tracker.storageError = "Watchlist changes could not be saved"
    }

    function cancel() {
        timeout.stop()
        const old = request
        request = null
        if (old) old.abort()
    }
    function refresh() {
        debounce.stop()
        cancel()
        networkError = ""
        if (!ready || (!browsing && !saved.length)) return
        const ids = browsing ? [] : saved.map(s => s.id)
        fetchPage(ids, [])
    }
    function fetchPage(ids, collected) {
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
                        return fresh ? Object.assign({}, fresh, {watched:s.watched}) : s
                    })
                    if (JSON.stringify(updated) !== JSON.stringify(tracker.saved)) tracker.store(updated)
                } else {
                    tracker.results = tracker.query ? shows : shows.sort((a,b) => tracker.when(a) - tracker.when(b))
                    list.positionViewAtBeginning()
                }
            } catch (_) {
                tracker.networkError = xhr.status === 429 ? "AniList is busy. Retry in a minute." : "Schedule unavailable. Try refreshing."
            }
        }
        xhr.open("POST", "https://graphql.anilist.co")
        xhr.setRequestHeader("Content-Type", "application/json")
        timeout.restart()
        xhr.send(JSON.stringify({query:doc, variables:query ? {term:query} : {}}))
    }
    Component.onDestruction: cancel()
    Timer { id: timeout; interval: 12000; onTriggered: { tracker.cancel(); tracker.networkError = "AniList timed out. Try refreshing." } }
    Timer { id: debounce; interval: 450; onTriggered: tracker.refresh() }
    Timer {
        interval: 30000; running: tracker.visible; repeat: true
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
    function selectTab(mine) {
        library = mine
        search.clear()
        list.positionViewAtBeginning()
        refresh()
    }

    component Caption: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        color: Theme.text
        elide: Text.ElideRight
        textFormat: Text.PlainText
        maximumLineCount: 1
    }
    component EpisodeButton: GalleryButton {
        id: stepper
        required property bool plus
        iconName: plus ? "add" : "remove"
        tooltip: plus ? "Mark next episode watched" : "One fewer watched"
        active: plus
        background: Rectangle {
            color: stepper.down || stepper.hovered ? Theme.primaryContainer : Qt.alpha(Theme.text, 0.085)
            radius: stepper.down ? 9 : 16
            topLeftRadius: stepper.plus ? 4 : radius
            bottomLeftRadius: topLeftRadius
            topRightRadius: stepper.plus ? radius : 4
            bottomRightRadius: topRightRadius
            Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
        }
    }

    component Mark: GalleryButton {
        required property var show
        readonly property bool marked: tracker.saved.some(s => s.id === show?.id)
        iconName: "bookmark"
        active: marked
        primary: marked
        tooltip: marked ? "Remove from watchlist" : "Save to watchlist"
        onClicked: tracker.bookmark(show)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 9
        RowLayout {
            spacing: 8
            Matus.MaterialShape {
                implicitSize: 36
                shape: tracker.library ? Matus.MaterialShape.Shape.Cookie9Sided : Matus.MaterialShape.Shape.Sunny
                color: Theme.accent
                Caption {
                    anchors.centerIn: parent
                    text: "live_tv"
                    font.family: Theme.fontFamilyIcon
                    color: Theme.onAccent
                    font.pixelSize: 19
                }
            }
            Caption { text: "Anime"; font.pixelSize: 23; font.weight: Font.DemiBold; Layout.fillWidth: true }
            Rectangle {
                id: tabs
                implicitWidth: 242
                implicitHeight: 40
                radius: 20
                color: tracker.plate
                readonly property real slotWidth: (width - 8) / 2
                Rectangle {
                    x: tracker.library ? 4 : 4 + tabs.slotWidth
                    y: 4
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
                        readonly property color ink: selected ? Theme.onAccent : Theme.text
                        x: 4 + index * tabs.slotWidth
                        y: 4
                        width: tabs.slotWidth
                        height: 32
                        padding: 0
                        hoverEnabled: true
                        text: mine ? "Watchlist  " + tracker.saved.length : "Airing"
                        Accessible.role: Accessible.PageTab
                        Accessible.selected: selected
                        onClicked: tracker.selectTab(mine)
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        background: Rectangle {
                            radius: 16
                            color: Qt.alpha(tab.ink, tab.down ? 0.15 : tab.hovered ? 0.08 : 0)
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
                                    font.pixelSize: 16
                                    color: tab.ink
                                }
                                Caption { text: tab.text; font.weight: Font.Medium; color: tab.ink }
                            }
                        }
                    }
                }
            }
            GalleryButton { iconName: "close"; tooltip: "Close"; onClicked: root.collapseToIdle() }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 42
            radius: 18
            color: tracker.plate
            border.width: search.activeFocus ? 1 : 0
            border.color: Theme.accent
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 6
                Caption { text: "search"; font.family: Theme.fontFamilyIcon; font.pixelSize: 20; color: Theme.subtext }
                TextField {
                    id: search
                    Layout.fillWidth: true
                    placeholderText: "Search anime by title"
                    color: Theme.text
                    placeholderTextColor: Theme.subtext
                    selectionColor: Theme.primaryContainer
                    selectedTextColor: Theme.fgPrimaryContainer
                    font.family: "Google Sans Flex"
                    font.pixelSize: 15
                    background: null
                    onAccepted: tracker.refresh()
                    Keys.onEscapePressed: { if (text) clear(); else root.collapseToIdle() }
                }
                GalleryButton { visible: !!search.text; iconName: "close"; quiet: true; tooltip: "Clear search"; onClicked: search.clear() }
            }
        }
        Caption {
            Layout.fillWidth: true
            visible: !!text
            text: tracker.storageError || tracker.networkError
            color: Theme.error
        }
        Loader {
            Layout.fillWidth: true
            Layout.preferredHeight: 110
            active: !!tracker.next
            visible: active
            sourceComponent: ClippingRectangle {
                id: feature
                readonly property var show: tracker.next
                radius: 22
                color: Theme.primaryContainer
                Image {
                    anchors.fill: parent
                    source: feature.show?.bannerImage || feature.show?.coverImage.large || ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 820
                    asynchronous: true
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.primaryContainer }
                        GradientStop { position: 0.50; color: Qt.alpha(Theme.primaryContainer, 0.98) }
                        GradientStop { position: 0.84; color: "transparent" }
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 16
                    width: parent.width * 0.56
                    spacing: 4
                    Rectangle {
                        width: release.implicitWidth + 18
                        height: 23
                        radius: 12
                        color: Theme.accent
                        Row {
                            id: release
                            anchors.centerIn: parent
                            spacing: 4
                            Caption { text: "schedule"; font.family: Theme.fontFamilyIcon; font.pixelSize: 15; color: Theme.onAccent }
                            Caption {
                                text: feature.show ? "Next in " + tracker.countdown(feature.show) : ""
                                color: Theme.onAccent
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                    Caption {
                        width: parent.width
                        text: feature.show ? tracker.nameOf(feature.show) : ""
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        color: Theme.fgPrimaryContainer
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }
                    Caption { text: feature.show ? tracker.dateOf(feature.show) : ""; color: Theme.fgPrimaryContainer }
                }
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: tracker.entries.length
            ScrollBar.vertical: ScrollBar {}
            Column {
                anchors.centerIn: parent
                visible: !list.count && !tracker.networkError && !tracker.storageError
                spacing: 14
                Loader {
                    anchors.horizontalCenter: parent.horizontalCenter
                    active: parent.visible && !tracker.request && !debounce.running
                    sourceComponent: Item {
                        implicitWidth: 88
                        implicitHeight: 80
                        Matus.MaterialShape { x: 24; implicitSize: 40; shape: Matus.MaterialShape.Shape.Arrow; color: Theme.secondaryContainer }
                        Matus.MaterialShape { y: 40; implicitSize: 40; shape: Matus.MaterialShape.Shape.SoftBurst; color: Theme.primaryContainer }
                        Matus.MaterialShape { x: 48; y: 40; implicitSize: 38; rotation: -5; shape: Matus.MaterialShape.Shape.Slanted; color: Theme.tertiary }
                    }
                }
                Caption {
                    text: tracker.request || debounce.running ? "Checking AniList…" : tracker.query ? "No matching anime" :
                        tracker.library ? "Bookmark a show from Airing or search to start." : "No airing shows found"
                    color: Theme.subtext
                }
            }
            delegate: Rectangle {
                id: row
                required property int index
                readonly property var show: tracker.entries[index] ?? null
                width: list.width
                height: 76
                radius: 7
                topLeftRadius: index === 0 ? 18 : radius
                topRightRadius: topLeftRadius
                bottomLeftRadius: index === list.count - 1 ? 18 : radius
                bottomRightRadius: bottomLeftRadius
                color: tracker.plate
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10
                    ClippingRectangle {
                        implicitWidth: 39
                        implicitHeight: 52
                        radius: 9
                        color: Theme.secondaryContainer
                        Caption { anchors.centerIn: parent; font.family: Theme.fontFamilyIcon; text: "movie"; color: Theme.fgSecondaryContainer; font.pixelSize: 20 }
                        Image {
                            anchors.fill: parent
                            source: row.show?.coverImage.large ?? ""
                            sourceSize.width: 100
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 4
                        Caption {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: row.show ? tracker.nameOf(row.show) : ""
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                            font.pixelSize: 15
                            font.weight: Font.Medium
                        }
                        Caption {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            color: Theme.subtext
                            text: row.show ? (tracker.when(row.show) === Infinity && row.show.seasonYear ? row.show.seasonYear + "  ·  " : "") + tracker.dateOf(row.show) : ""
                        }
                    }
                    RowLayout {
                        visible: !tracker.browsing
                        spacing: 2
                        EpisodeButton {
                            plus: false
                            enabled: row.show?.watched > 0
                            onClicked: tracker.step(row.show.id, -1)
                        }
                        Rectangle {
                            implicitWidth: Math.max(52, watched.implicitWidth + 12)
                            implicitHeight: 32
                            radius: 4
                            color: Theme.primaryContainer
                            Column {
                                anchors.centerIn: parent
                                Caption {
                                    id: watched
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: (row.show?.watched ?? 0) + (row.show?.episodes ? "/" + row.show.episodes : "")
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    color: Theme.fgPrimaryContainer
                                }
                                Caption { anchors.horizontalCenter: parent.horizontalCenter; text: "watched"; font.pixelSize: 10; color: Theme.fgPrimaryContainer }
                            }
                        }
                        EpisodeButton {
                            plus: true
                            enabled: !!row.show && (!row.show.episodes || row.show.watched < row.show.episodes)
                            onClicked: tracker.step(row.show.id, 1)
                        }
                    }
                    Mark { show: row.show; visible: !!row.show }
                }
            }
        }
        RowLayout {
            Caption { Layout.fillWidth: true; text: "AniList  ·  Broadcast times in your time zone"; color: Theme.subtext; font.pixelSize: 12 }
            GalleryButton { iconName: "refresh"; text: tracker.request ? "Updating…" : "Refresh"; enabled: !tracker.request; quiet: true; onClicked: tracker.refresh() }
        }
    }
}
