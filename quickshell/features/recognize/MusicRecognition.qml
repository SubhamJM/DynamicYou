pragma ComponentBehavior: Bound
import "../../components" as Ui
import "../music" as Music
import "../../modules" as Shared
import QtQuick
import Qt5Compat.GraphicalEffects as FX
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import "../.."
import "../../modules/matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    component Label: Text {
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    Music.MediaStore {
        id: library
        fileName: "song-history"
        validate: song => typeof song?.id === "string" && typeof song.title === "string" && typeof song.artist === "string"
            && typeof song.saved === "boolean" && Number.isFinite(song.at)
            && Array.isArray(song.covers) && song.covers.every(url => /^https:\/\//i.test(url))
            && (!song.link || /^https:\/\/(www\.)?shazam\.com\//i.test(song.link))
    }
    property bool browsing: false
    property bool fromHistory: false
    function remember(song) {
        const old = library.rows.find(s => s.id === song.id)
        if (old) {
            if (!song.covers.length) song.covers = old.covers
            for (const field of ["artist", "album", "details", "link"])
                if (!song[field] && old[field]) song[field] = old[field]
        }
        song.saved = old?.saved ?? false
        song.at = Date.now()
        library.commit([song].concat(library.rows.filter(s => s.id !== song.id)))
        return song
    }
    function bookmark(song) {
        const updated = Object.assign({}, song, {saved: !song.saved})
        if (library.commit(library.rows.map(s => s.id === song.id ? updated : s)) && match?.id === song.id)
            match = updated
    }
    function back() {
        if (pending) stop()
        else if (browsing) browsing = false
        else if (match) {
            match = null
            browsing = fromHistory
            fromHistory = false
        } else root.navigateBack()
    }
    property bool mic: false
    property bool pending: false
    property string meterSource: ""
    property bool waitingForSound: false
    onPendingChanged: {
        if (!pending) meterSource = ""
        waitingForSound = false
    }
    property string message: ""
    property var match: null
    property bool showDetails: false
    onMatchChanged: showDetails = false
    readonly property string title: match?.title ?? ""
    readonly property string artist: match?.artist ?? ""

    // SongRec places album and date in section metadata, sometimes after lyrics.
    function songInfo(track) {
        const fields = {}
        for (const section of track.sections || []) {
            for (const item of section.metadata || []) {
                if (item.title && item.text)
                    fields[item.title.trim().toLowerCase()] = String(item.text).trim()
            }
        }
        const title = track.title.trim()
        const artist = (track.subtitle || "").trim()
        const album = fields.album || track.albumName || ""
        const year = (fields.released || fields.year || "").match(/\b(?:19|20)\d{2}\b/)
        const images = track.images || {}
        const covers = [images.coverarthq, images.coverart].filter(url => /^https:\/\//i.test(url || ""))
        const link = track.url || track.share?.href || ""
        return {
            id: String(track.key || (title + "\n" + artist).toLowerCase()),
            title, artist,
            album: [title, artist].some(v => v.toLowerCase() === album.toLowerCase()) ? "" : album,
            details: [year?.[0], track.genres?.primary].filter(Boolean).join("  ·  "),
            covers: [...new Set(covers)],
            link: /^https:\/\/(www\.)?shazam\.com\//i.test(link) ? link : ""
        }
    }
    readonly property bool available: root.activeMode === "recognize" && !root.recognitionLocked
    onAvailableChanged: if (!available) stop()
    Component.onDestruction: stop()

    function stop() {
        pending = false
        deadline.stop()
        if (reader.running) reader.running = false
    }
    function start() {
        if (reader.running || pending || !available || browsing) return
        fromHistory = false
        message = ""
        match = null
        copied.stop()
        pending = true
        reader.command = ["sh", Quickshell.shellPath("scripts/identify-music.sh"), mic ? "mic" : "output"]
        reader.running = true
        deadline.start()
    }
    function finish(raw: string) {
        if (!pending) return
        pending = false
        deadline.stop()
        try {
            const track = JSON.parse(raw).track
            if (track?.title?.trim()) {
                match = remember(songInfo(track))
                return
            }
        } catch (e) {
            if (raw && !raw.startsWith("{") && raw.length < 90) {
                message = raw
                return
            }
        }
        message = "No match. Check playback and your connection."
    }
    Keys.onEscapePressed: event => {
        if (pending) stop()
        else if (showDetails) showDetails = false
        else back()
        event.accepted = true
    }
    Keys.onReturnPressed: event => {
        if (!event.isAutoRepeat) pending ? stop() : start()
    }
    Keys.onPressed: event => {
        if (page.match && event.key === Qt.Key_I && !event.isAutoRepeat) {
            page.showDetails = !page.showDetails
            event.accepted = true
        }
    }
    Process {
        id: reader
        stdout: StdioCollector { onStreamFinished: page.finish(text.trim()) }
        stderr: SplitParser {
            onRead: line => {
                const marker = "meter-source="
                if (page.pending && !page.meterSource && line.startsWith(marker))
                    page.meterSource = line.slice(marker.length).trim()
            }
        }
    }
    Loader {
        id: meterLoader
        active: page.available && page.pending && !!page.meterSource
        sourceComponent: Shared.CavaProcess {
            inputSource: page.meterSource
            bars: spectrum.bars
            active: !!inputSource
        }
    }
    Timer {
        interval: 1800
        running: page.pending && !spectrum.hasSound
        onTriggered: page.waitingForSound = true
    }
    Timer {
        id: deadline
        interval: 18000
        onTriggered: {
            page.stop()
            page.message = "No match yet. Try a clearer part of the song."
        }
    }
    Timer { id: copied; interval: 1500 }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            spacing: 10
            Music.MusicIconButton { iconName: "arrow_back"; hint: "Back"; onClicked: page.back() }
            Label {
                text: page.browsing ? "Recognition history" : page.match ? "Song identified" : "Identify music"
                font.pixelSize: 18
                Layout.fillWidth: true
                Layout.minimumWidth: 0
            }
            Ui.MusicActionButton {
                visible: !page.browsing && !page.match && !page.pending
                iconName: "history"
                text: "History"
                onClicked: page.browsing = true
            }
            Music.MusicIconButton {
                visible: !!page.match
                iconName: "bookmark"
                active: !!page.match?.saved
                iconFill: active ? 1 : 0
                hint: active ? "Remove bookmark" : "Save song"
                onClicked: page.bookmark(page.match)
            }
            Ui.MusicActionButton {
                visible: !!page.match?.link
                text: "Shazam"
                onClicked: Qt.openUrlExternally(page.match.link)
            }
            Music.MusicIconButton {
                iconName: "close"
                hint: "Close"
                onClicked: { page.stop(); root.collapseToIdle() }
            }
        }
        Label {
            Layout.fillWidth: true
            text: library.errorMessage
            visible: !!text
            color: Theme.error
            font.pixelSize: 12
        }
        RecognitionHistory {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: page.browsing
            songs: library.rows
            onSelected: song => {
                page.fromHistory = true
                page.browsing = false
                copied.stop()
                page.match = song
            }
            onBookmark: song => page.bookmark(song)
        }
        RowLayout {
            spacing: 6
            visible: !page.match && !page.browsing
            Repeater {
                model: ["System audio", "Microphone"]
                Music.MediaAction {
                    required property int index
                    required property string modelData
                    glyph: index ? "mic" : "volume_up"
                    text: modelData
                    active: page.mic === (index === 1)
                    enabled: !page.pending || active
                    onClicked: {
                        page.mic = index === 1
                        page.message = ""
                    }
                }
            }
        }
        Loader {
            id: resultLoader
            active: !!page.match
            visible: active
            Layout.fillWidth: true
            Layout.fillHeight: true
            sourceComponent: Rectangle {
                id: result
                readonly property var song: page.match
                property int coverIndex: 0
                readonly property bool needsDetails: page.showDetails || songTitle.truncated
                    || singer.truncated || album.truncated || details.truncated || metadata.interactive
                radius: 16
                color: Theme.glassLow
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: 170 } }

                // Diffuse the same cover under the type without blurring the labels.
                Rectangle {
                    id: backdropMask
                    anchors.fill: parent
                    radius: result.radius
                    visible: false
                }
                Image {
                    anchors.fill: parent
                    source: cover.status === Image.Ready ? cover.source : ""
                    sourceSize: Qt.size(8, 8)
                    fillMode: Image.Stretch
                    asynchronous: true
                    smooth: true
                    opacity: status === Image.Ready ? .16 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    layer.enabled: true
                    layer.effect: FX.OpacityMask { maskSource: backdropMask }
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 14
                    Item {
                        Layout.preferredWidth: height
                        Layout.fillHeight: true
                        Rectangle {
                            id: coverMask
                            width: parent.height
                            height: parent.height
                            radius: 12
                            color: Theme.glassHigh
                            visible: cover.status !== Image.Ready
                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                text: "music_note"
                                color: Theme.accent
                                font.pixelSize: 48
                            }
                        }
                        Rectangle {
                            id: corners
                            width: parent.height
                            height: parent.height
                            radius: coverMask.radius
                            visible: false
                        }
                        Image {
                            id: cover
                            width: parent.height
                            height: parent.height
                            source: result.song?.covers[result.coverIndex] ?? ""
                            sourceSize: Qt.size(384, 384)
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            mipmap: true
                            layer.enabled: true
                            layer.effect: FX.OpacityMask { maskSource: corners }
                            onStatusChanged: {
                                if (status === Image.Error && result.coverIndex + 1 < result.song?.covers.length)
                                    result.coverIndex++
                            }
                        }
                    }
                    Flickable {
                        id: metadata
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        clip: true
                        contentWidth: width
                        contentHeight: Math.max(height, fields.implicitHeight)
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.VerticalFlick
                        interactive: contentHeight > height
                        focus: page.showDetails
                        onFocusChanged: if (!focus) contentY = 0
                        Keys.onDownPressed: contentY = Math.min(contentHeight - height, contentY + 30)
                        Keys.onUpPressed: contentY = Math.max(0, contentY - 30)
                        Controls.ScrollBar.vertical: Controls.ScrollBar {
                            policy: metadata.interactive ? Controls.ScrollBar.AsNeeded : Controls.ScrollBar.AlwaysOff
                        }
                        Column {
                            id: fields
                            width: metadata.width - (page.showDetails ? 10 : 0)
                            y: Math.max(0, (metadata.height - implicitHeight) / 2)
                            spacing: 5
                            Label {
                                id: songTitle
                                width: parent.width
                                text: result.song?.title ?? ""
                                font.pixelSize: 20
                                maximumLineCount: page.showDetails ? undefined : 2
                                wrapMode: Text.Wrap
                            }
                            Label {
                                id: singer
                                width: parent.width
                                text: result.song?.artist ?? ""
                                visible: !!text
                                color: Theme.accent
                                font.pixelSize: 16
                                wrapMode: page.showDetails ? Text.Wrap : Text.NoWrap
                            }
                            Item { width: 1; height: 2; visible: album.visible || details.visible }
                            Label {
                                id: album
                                width: parent.width
                                text: result.song?.album ?? ""
                                visible: !!text
                                wrapMode: page.showDetails ? Text.Wrap : Text.NoWrap
                            }
                            Label {
                                id: details
                                width: parent.width
                                text: result.song?.details ?? ""
                                visible: !!text
                                color: Theme.subtext
                                font.pixelSize: 13
                                wrapMode: page.showDetails ? Text.Wrap : Text.NoWrap
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: !page.match && !page.browsing
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Theme.glassLow
            radius: 16
            Column {
                anchors.centerIn: parent
                width: parent.width - 28
                spacing: 5
                Item {
                    width: parent.width
                    height: 46
                    Matus.MatusIcon {
                        visible: !page.pending
                        anchors.centerIn: parent
                        text: page.message ? "hearing" : "music_note"
                        font.pixelSize: 34
                        color: Theme.accent
                    }
                    Music.MediaSpectrum {
                        id: spectrum
                        anchors.centerIn: parent
                        height: 44
                        visible: page.pending
                        audio: meterLoader.item
                        tint: Theme.accent
                        onHasSoundChanged: if (hasSound) page.waitingForSound = false
                    }
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 18
                    text: !page.pending ? (page.message ? "Try again" : "What’s playing?")
                        : page.waitingForSound && meterLoader.item?.running ? "No sound yet" : "Listening…"
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 13
                    color: Theme.subtext
                    text: page.message || (!page.pending ? "SongRec sends an audio fingerprint to Shazam."
                        : page.waitingForSound && meterLoader.item?.running
                            ? (page.mic ? "Move closer to the music." : "Play audio on the selected output.")
                            : page.mic ? "Identifying music through the microphone" : "Identifying music from system audio")
                }
            }
        }
        RowLayout {
            visible: !page.browsing
            spacing: 8
            Ui.IslandButton {
                visible: !!resultLoader.item?.needsDetails
                Layout.preferredWidth: 88
                text: page.showDetails ? "Compact" : "Details"
                active: page.showDetails
                onClicked: page.showDetails = !page.showDetails
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: "Toggle full song details (I)"
            }
            Ui.IslandButton {
                Layout.fillWidth: true
                visible: !!page.title
                text: copied.running ? "Copied" : "Copy song"
                onClicked: {
                    Quickshell.execDetached(["wl-copy", "--", [page.title, page.artist].filter(Boolean).join(" — ")])
                    copied.restart()
                }
            }
            Ui.IslandButton {
                Layout.fillWidth: true
                text: page.pending ? "Stop listening" : page.title ? "Listen again" : "Start listening"
                active: true
                onClicked: page.pending ? page.stop() : page.start()
            }
        }
    }
}
