pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Layouts
import qs
import qs.services
import ".."
import "inir" as Inir
import "LyricsMath.js" as Timing

FamilyFace {
    id: root
    tileId: "inirLyrics"
    readonly property var player: MprisController.activePlayer
    readonly property var lines: family === "Material" ? Timing.adaptServiceLines(LyricsService.syncedLines) : []
    property real seconds: 0
    readonly property int at: lines.length ? Timing.lineIndexAt(lines, seconds) : -1
    readonly property var line: lines[at]
    readonly property string title: String(player?.trackTitle || "")
    readonly property var tokens: Timing.tokens(line?.text || "")
    readonly property var spans: Timing.spansFor(tokens, line?.t || 0,
        Math.max(0.3, (line?.end ?? lines[at + 1]?.t ?? seconds + 2) - (line?.t ?? 0)), line?.marks)
    readonly property int word: Timing.wordAt(spans, seconds)
    readonly property var tokenStarts: {
        const text = line?.text ?? "";
        let offset = 0;
        return tokens.map(token => {
            const start = text.indexOf(token.s, offset);
            if (start >= 0)
                offset = start + token.s.length;
            return start;
        });
    }
    readonly property int sungOffset: {
        if (word < 0 || tokenStarts[word] < 0)
            return 0;
        const characters = Array.from(tokens[word].s);
        const count = Math.round(characters.length * Timing.sung(spans[word], seconds));
        return tokenStarts[word] + characters.slice(0, count).join("").length;
    }

    function escapeText(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function highlightedLine(): string {
        const text = line?.text ?? "";
        return "<font color='" + ink + "'>" + escapeText(text.slice(0, sungOffset)) + "</font>"
            + "<font color='" + Qt.tint(ink, Qt.alpha(Theme.bg, 0.46)) + "'>"
            + escapeText(text.slice(sungOffset)) + "</font>";
    }

    readonly property string sourceStatus: sourceLines.length ? "ok" : LyricsService.searching ? "loading" : "none"
    readonly property var sourceLines: {
        const rows = family === "Material" ? [] : LyricsService.syncedLines ?? [];
        return rows.filter(row => Number.isFinite(Number(row.time ?? row.t))).map(row => {
            const text = String(row.text ?? "");
            let offset = 0;
            const marks = [];
            for (const word of row.words ?? []) {
                const part = String(word.text ?? "").trim();
                const start = part ? text.indexOf(part, offset) : -1;
                if (start < 0)
                    continue;
                offset = start + part.length;
                const time = Number(word.begin ?? word.startTime);
                if (Number.isFinite(time))
                    marks.push({c: start, t: time});
            }
            return {time: Number(row.time ?? row.t), text: text, marks: marks};
        }).sort((a, b) => a.time - b.time);
    }

    function update() {
        if (!active || !player) return;
        if (!LyricsService.isInitialized) LyricsService.initiliazeLyrics();
        seconds = MprisController.trackPositionOf(player);
    }
    readonly property bool smoothScroll: family === "Iris" && face === "Scroll"
        && active && !!player?.isPlaying && sourceLines.length > 0
    onPlayerChanged: update()
    Connections {
        target: root.player
        function onPositionChanged() { root.update(); }
        function onIsPlayingChanged() { root.update(); }
    }
    FrameAnimation {
        running: root.smoothScroll
        onTriggered: root.update()
    }
    Timer {
        interval: root.face === "Prism" ? 250 : 100
        repeat: true
        running: root.active && !!root.player && !root.smoothScroll
        triggeredOnStart: true
        onTriggered: root.update()
    }
    Loader {
        anchors.fill: parent
        active: root.nihil
        sourceComponent: Inir.NihilLyricsFace { widget: root }
    }
    Loader {
        anchors.fill: parent
        active: root.family === "Iris" && root.face === "Scroll"
        sourceComponent: Inir.IrisLyricsFace { widget: root }
    }
    Loader {
        anchors.fill: parent
        active: root.family === "Iris" && root.face === "Prism"
        sourceComponent: Inir.PrismLyrics { widget: root }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: root.family === "Material"
        spacing: WidgetStore.s(4)
        opacity: root.opts.idleFade !== false && root.player && !root.player.isPlaying ? 0.72 : 1
        Text {
            Layout.fillWidth: true
            text: root.title || "Lyrics"
            color: root.accent
            font.family: root.typeface
            font.pixelSize: WidgetStore.si(12)
            elide: Text.ElideRight
        }
        Item { Layout.fillHeight: true }
        Repeater {
            model: [-2,-1,0,1,2]
            delegate: Text {
                required property int modelData
                readonly property bool current: modelData === 0
                readonly property var entry: root.lines[root.at + modelData]
                visible: current || (!!entry?.text && (root.opts.lines !== "one")
                    && Math.abs(modelData) <= (root.large && root.face === "Scroll" ? 2 : 1)
                    && (root.face !== "Words" || modelData > 0))
                Layout.fillWidth: true
                horizontalAlignment: root.face === "Prism" || root.face === "Karaoke" ? Text.AlignHCenter : Text.AlignLeft
                text: {
                    if (!current) return entry?.text || "";
                    if (!root.player) return "Nothing playing";
                    if (!root.lines.length) return LyricsService.plainLyrics?.split("\n").find(t => t.trim()) || "No synced lyrics";
                    if (root.face === "Karaoke" && entry?.text) return root.highlightedLine();
                    if (root.face === "Words" && root.tokens.length) return root.tokens[Math.max(0, root.word)]?.s || "♪";
                    return entry?.text || "♪";
                }
                textFormat: current && root.face === "Karaoke" && entry?.text ? Text.StyledText : Text.PlainText
                font.family: root.typeface
                font.pixelSize: WidgetStore.si(current ? (root.small ? 18 : root.large ? 32 : 25) : 12)
                font.weight: current ? Font.DemiBold : Font.Normal
                wrapMode: Text.Wrap
                maximumLineCount: current && !root.small ? 2 : 1
                elide: Text.ElideRight
                color: current ? root.ink : Qt.alpha(root.muted, 0.78)
                style: current && root.face === "Words" && root.opts.outline !== false ? Text.Outline : Text.Normal
                styleColor: Theme.bg
            }
        }
        Item { Layout.fillHeight: true }
    }
}
