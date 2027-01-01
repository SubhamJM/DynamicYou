import QtQuick
import QtQuick.Layouts
import qs
import qs.services

// Resting media island: Matushell-style timed lyric sweep without extra controls.
// The existing LyricsService owns fetching and line timing; this view only paints it.
RowLayout {
    id: root

    property bool active: false
    property bool playing: false
    property bool lyricsEnabled: true
    property string title: ""

    readonly property real maxLyricWidth: 540
    readonly property color accent: Theme.m3.primary ?? Theme.accent
    readonly property color foreground: Theme.colors.text_primary ?? "#f5f5f7"
    readonly property color lyricHighlight: Qt.tint(root.accent, Qt.alpha("#f7f9ff", 0.80))
    readonly property color lyricWaiting: Qt.tint(Theme.bg, Qt.alpha(root.foreground, 0.56))
    readonly property bool lyricReady: active && lyricsEnabled
        && LyricsService.hasSyncedLines && LyricsService.currentIndex >= 0
    property string displayText: ""
    property string displayKey: ""
    property real displayWidth: 160
    property real fillWidth: 0
    property real shift: 0
    property bool showingLyric: false
    property real clockAnchor: 0
    property double clockStamp: 0

    spacing: 8

    function syncClock() {
        clockAnchor = LyricsService.syncPosition;
        clockStamp = Date.now();
    }

    function lyricTime() {
        const rate = Math.max(0.1, LyricsService.activePlayer?.rate ?? 1);
        return clockAnchor + (playing ? Math.max(0, Date.now() - clockStamp) * rate / 1000 : 0);
    }

    function measureWidth(value) {
        metrics.text = value;
        return Math.ceil(metrics.width) + 2;
    }

    function joined(words) {
        return words.map((word, i) => String(word.text ?? "")
            + (i < words.length - 1 ? String(word.trailingSpace ?? " ") : ""))
            .join("").replace(/\s+/g, " ").trim();
    }

    function timedWords(line, lines, index) {
        if (line.words && line.words.length > 0) {
            return line.words.map(word => ({
                text: String(word.text ?? ""),
                trailingSpace: word.trailingSpace ?? " ",
                begin: Number(word.begin ?? word.startTime ?? line.time),
                end: Number(word.end ?? word.endTime ?? line.endTime ?? line.time + 0.4)
            }));
        }
        const chunks = String(line.text ?? "").match(/\S+\s*/g) ?? [];
        const start = Number(line.time ?? 0);
        const nextStart = index + 1 < lines.length ? Number(lines[index + 1].time) : start + 3;
        const end = Math.max(start + 0.5, Number(line.endTime ?? nextStart));
        const duration = (end - start) / Math.max(1, chunks.length);
        return chunks.map((chunk, i) => ({
            text: chunk.trim(), trailingSpace: " ",
            begin: start + i * duration, end: start + (i + 1) * duration
        }));
    }

    function pagesFor(words) {
        const pages = [];
        let page = [];
        let first = 0;
        for (let i = 0; i < words.length; i++) {
            if (page.length > 0 && measureWidth(joined(page.concat([words[i]]))) > maxLyricWidth) {
                pages.push({ first: first, last: i - 1, words: page, text: joined(page) });
                page = [];
                first = i;
            }
            page.push(words[i]);
        }
        if (page.length > 0)
            pages.push({ first: first, last: words.length - 1, words: page, text: joined(page) });
        return pages;
    }

    function clearLine() {
        slide.stop();
        outgoing.text = "";
        displayKey = "";
        displayText = "";
        showingLyric = false;
        shift = 0;
        fillWidth = 0;
    }

    function turnTo(key, value) {
        const nextWidth = Math.min(maxLyricWidth, Math.max(80, measureWidth(value)));
        displayWidth = nextWidth;
        if (key === displayKey) return;
        displayKey = key;
        slide.stop();
        sweep.stop();
        outgoing.text = active && displayText !== "" ? displayText : "";
        outgoing.color = showingLyric ? lyricHighlight : foreground;
        displayText = value;
        showingLyric = true;
        shift = outgoing.text !== "" ? 1 : 0;
        if (shift > 0) slide.start();
    }

    function place() {
        nextCue.stop();
        sweep.stop();
        if (!lyricReady) {
            clearLine();
            return;
        }
        const lines = LyricsService.syncedLines;
        const lineIndex = LyricsService.currentIndex;
        const line = lines[lineIndex];
        if (!line || !String(line.text ?? "").trim()) {
            clearLine();
            return;
        }
        const words = timedWords(line, lines, lineIndex);
        const pages = pagesFor(words);
        if (pages.length === 0) {
            clearLine();
            return;
        }
        const at = lyricTime();
        let wordIndex = -1;
        for (let i = 0; i < words.length; i++) {
            if (words[i].begin <= at) wordIndex = i;
        }
        const page = pages.find(candidate => wordIndex <= candidate.last) ?? pages[pages.length - 1];
        turnTo("lyric/" + LyricsService.currentTrackId + "/" + lineIndex + "/" + page.first,
            page.text);
        if (wordIndex < page.first) {
            fillWidth = 0;
            armNext(words[page.first].begin, at);
            return;
        }
        const localIndex = wordIndex - page.first;
        const before = localIndex > 0 ? measureWidth(joined(page.words.slice(0, localIndex))) : 0;
        const after = measureWidth(joined(page.words.slice(0, localIndex + 1)));
        const word = words[wordIndex];
        const duration = Math.max(0.05, word.end - word.begin);
        const progress = Math.max(0, Math.min(1, (at - word.begin) / duration));
        fillWidth = before + (after - before) * progress;
        if (playing && progress < 1) {
            sweep.to = after;
            sweep.duration = Math.max(1, Math.round((word.end - at) * 1000
                / Math.max(0.1, LyricsService.activePlayer?.rate ?? 1)));
            sweep.start();
        } else if (wordIndex + 1 < words.length) {
            armNext(words[wordIndex + 1].begin, at);
        }
    }

    function armNext(when, now) {
        if (!playing) return;
        nextCue.interval = Math.max(20, Math.round((when - now) * 1000
            / Math.max(0.1, LyricsService.activePlayer?.rate ?? 1)));
        nextCue.start();
    }

    function refresh() {
        if (active && lyricsEnabled && !LyricsService.isInitialized)
            LyricsService.initiliazeLyrics();
        syncClock();
        place();
    }

    onActiveChanged: refresh()
    onPlayingChanged: refresh()
    onLyricsEnabledChanged: refresh()
    onTitleChanged: refresh()
    Component.onCompleted: refresh()

    Timer { id: nextCue; onTriggered: root.place() }
    NumberAnimation {
        id: sweep
        target: root
        property: "fillWidth"
        onFinished: root.place()
    }
    NumberAnimation {
        id: slide
        target: root
        property: "shift"
        to: 0
        duration: 260
        easing.type: Easing.OutCubic
        onFinished: outgoing.text = ""
    }

    TextMetrics {
        id: metrics
        font.family: Theme.face(Prefs.lyricFamily)
        font.pixelSize: Prefs.lyricSize
        font.weight: Font.Medium
    }

    Connections {
        target: LyricsService
        function onCurrentIndexChanged() { root.syncClock(); root.place(); }
        function onSyncedLinesChanged() { root.syncClock(); root.place(); }
    }
    Connections {
        target: LyricsService.activePlayer
        ignoreUnknownSignals: true
        function onPositionChanged() { root.syncClock(); root.place(); }
        function onRateChanged() { root.syncClock(); root.place(); }
    }

    Item {
        id: viewport
        Layout.preferredWidth: root.displayWidth
        Layout.preferredHeight: 24
        Layout.alignment: Qt.AlignVCenter
        clip: true

        Text {
            id: outgoing
            y: (root.shift - 1) * 24
            opacity: root.shift
            visible: text !== ""
            font: baseText.font
            renderType: Text.NativeRendering
            width: viewport.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            height: 24
        }

        Item {
            y: root.shift * 24
            opacity: 1 - root.shift
            width: parent.width
            height: 24

            Text {
                id: baseText
                text: root.displayText
                color: root.showingLyric ? root.lyricWaiting : root.foreground
                font.family: Theme.face(Prefs.lyricFamily)
                font.pixelSize: Prefs.lyricSize
                font.weight: Font.Medium
                font.variableAxes: Theme.styledAxes(({ "wght": 500, "wdth": 100 }))
                renderType: Text.NativeRendering
                width: Math.min(implicitWidth, viewport.width)
                x: (parent.width - width) / 2
                elide: Text.ElideRight
                height: 24
                verticalAlignment: Text.AlignVCenter
                Accessible.name: text
            }

            Item {
                x: baseText.x
                width: Math.max(0, Math.min(root.fillWidth, baseText.width))
                height: 24
                clip: true
                visible: root.showingLyric
                Text {
                    text: baseText.text
                    font: baseText.font
                    width: baseText.width
                    elide: baseText.elide
                    color: root.lyricHighlight
                    renderType: Text.NativeRendering
                    height: 24
                    verticalAlignment: Text.AlignVCenter
                    Accessible.ignored: true
                }
            }
        }
    }

}
