pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Layouts
import Quickshell.Widgets
import qs
import qs.services
import ".."
import "../.."
import "LyricsMath.js" as Timing

FamilyFace {
    id: root
    tileId: "inirPlayer"
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool vinyl: face === "Vinyl" || face === "Disc"
    readonly property bool lyricFace: ["Lyrics", "Lyrics wide", "Cover"].includes(face)
    readonly property bool showSynced: family === "Iris" && ["Classic","Prism"].includes(face) && large && opts.syncedLyrics !== false
    readonly property bool artFace: face === "Album Art" || face === "Cover"
    readonly property string artwork: player ? CoverArt.source(MprisController.artUrl) : ""
    readonly property real duration: player ? MprisController.trackLengthOf(player) : 0
    property real position: 0
    property bool expandedCover: false
    readonly property var lines: lyricFace || showSynced ? Timing.adaptServiceLines(LyricsService.syncedLines) : []
    readonly property int line: Timing.lineIndexAt(lines, position)
    readonly property bool visualize: face === "Visualizer" && active && playing
    function stamp(time) { return Math.floor(time / 60) + ":" + String(Math.floor(time % 60)).padStart(2,"0"); }
    readonly property bool nativeFace: root.family === "Iris" || root.nihil
    readonly property Item frost: wallpaper.status === Image.Ready ? wallpaper : null
    readonly property string material: String(root.opts.material || "glass")
    readonly property color plateColor: {
        const base = root.opts.tone === "Dark" ? Qt.darker(Theme.bgTile, 1.65)
            : root.opts.tone === "Light" ? Qt.tint(Theme.bgTile, Qt.alpha(Theme.text, 0.3))
            : root.material === "tinted" ? Qt.tint(Theme.bgTile, Qt.alpha(Theme.accent, 0.22)) : Theme.bgTile;
        return Qt.alpha(base, root.material === "glass" ? 0.74 : 1);
    }

    Image {
        id: wallpaper
        visible: false
        layer.enabled: true
        readonly property real blur: Number(root.opts.blurStrength ?? 80)
        source: root.family === "Iris" && root.face === "Prism" && ["glass", "blur"].includes(root.material)
            && blur > 0 && WidgetTelemetry.wallpaperPath ? "file://" + encodeURI(WidgetTelemetry.wallpaperPath) : ""
        sourceSize: Qt.size(Math.max(8, Math.round(root.width / (1 + blur / 6))),
            Math.max(8, Math.round(root.height / (1 + blur / 6))))
        asynchronous: true
    }

    Loader {
        id: nativeLoader
        readonly property real fit: Math.max(0.01, Math.min(
            parent.width / WidgetStore.s(root.small ? 176 : 368),
            parent.height / WidgetStore.s(root.large ? 368 : 176)))
        anchors.centerIn: parent
        width: parent.width / fit
        height: parent.height / fit
        scale: fit
        active: root.nativeFace
        readonly property string componentFile: root.nihil ? "NihilNowPlayingFace.qml" : "IrisNowPlayingFace.qml"
        onComponentFileChanged: loadFace()
        Component.onCompleted: loadFace()

        function loadFace(): void {
            if (!componentFile)
                return;
            const url = Qt.resolvedUrl("inir/" + componentFile);
            if (String(source) !== String(url))
                setSource(url, {widget: root});
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: root.active && !!root.player && (root.lyricFace || root.showSynced || !root.nativeFace)
        triggeredOnStart: true
        onTriggered: {
            root.position = MprisController.trackPositionOf(root.player);
            if ((root.lyricFace || root.showSynced) && !LyricsService.isInitialized) LyricsService.initiliazeLyrics();
        }
    }
    Loader {
        active: root.visualize
        anchors.fill: parent
        sourceComponent: SparklineCanvas {
            Component.onCompleted: MatusCava.retain()
            Component.onDestruction: MatusCava.release()
            values: MatusCava.cavaData
            lineColor: root.accent
            opacity: 0.55
            maximum: 1
        }
    }

    Image {
        anchors.fill: parent
        visible: nativeLoader.status !== Loader.Ready && (root.artFace || root.face === "Prism")
        source: visible ? root.artwork : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: root.artFace ? 0.45 : 0.18
    }
    ColumnLayout {
        anchors.fill: parent
        visible: nativeLoader.status !== Loader.Ready
        spacing: WidgetStore.s(4)
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: root.player?.identity || "Now Playing"
                color: root.accent
                font.family: root.typeface
                font.pixelSize: WidgetStore.si(11)
                font.capitalization: root.nihil || ["Readout","Instrument"].includes(root.face) ? Font.AllUppercase : Font.MixedCase
                elide: Text.ElideRight
            }
            Text {
                visible: MprisController.players.length > 1
                text: "swap_horiz"
                color: root.muted
                font.family: Theme.fontFamilyIcon
                font.pixelSize: WidgetStore.si(18)
                TapHandler {
                    enabled: root.interactive
                    onTapped: {
                        const players = MprisController.players;
                        MprisController.setActivePlayer(players[(players.indexOf(root.player) + 1) % players.length]);
                    }
                }
            }
        }
        RowLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            spacing: WidgetStore.s(12)
            ClippingRectangle {
                id: art
                visible: !root.small && !root.artFace && !["Minimal","Lyrics","Visualizer"].includes(root.face)
                Layout.preferredWidth: Math.max(1, Math.min(root.width * 0.36, root.height * (root.large ? 0.48 : 0.32)))
                Layout.preferredHeight: Layout.preferredWidth
                radius: root.vinyl || root.face === "Instrument" || root.face === "Readout" ? width / 2 : root.face === "Shape" ? width * 0.38 : root.nihil ? 4 : 10
                color: root.vinyl ? "#18181a" : Qt.alpha(root.accent, 0.12)
                Text { anchors.centerIn: parent; text: "album"; font.family: Theme.fontFamilyIcon; font.pixelSize: 24; color: root.accent }
                Image {
                    anchors.fill: parent
                    anchors.margins: root.vinyl ? parent.width * 0.17 : 0
                    source: root.artwork
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    RotationAnimator on rotation {
                        running: root.vinyl && root.playing && root.active
                        from: 0; to: 360; duration: 16000; loops: Animation.Infinite
                    }
                }
                Repeater {
                    model: root.vinyl ? 4 : 0
                    Rectangle {
                        required property int index
                        anchors.centerIn: parent
                        width: parent.width * (0.94 - index * 0.065)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.color: Qt.alpha(root.ink, 0.18)
                    }
                }
                Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 4; visible: root.vinyl; color: root.ink }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: root.player?.trackTitle || "Nothing playing"
                    font.family: root.typeface
                    font.weight: Font.DemiBold
                    font.pixelSize: WidgetStore.si(root.small || root.face === "Compact" ? 16 : root.large ? 28 : 21)
                    textFormat: Text.PlainText
                    color: root.ink
                    elide: Text.ElideRight
                    maximumLineCount: root.large ? 2 : 1
                    wrapMode: Text.Wrap
                }
                Text {
                    Layout.fillWidth: true
                    text: root.player?.trackArtist || ""
                    color: root.muted
                    font.family: root.typeface
                    font.pixelSize: WidgetStore.si(12)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                Text {
                    Layout.fillWidth: true
                    visible: root.lyricFace && (root.face !== "Cover" || root.expandedCover) || root.showSynced && !!root.lines[root.line]?.text
                    text: root.lines[root.line]?.text || "No synced lyrics"
                    color: root.accent
                    font.pixelSize: WidgetStore.si(14)
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                }
            }
        }
        RowLayout {
            visible: root.face !== "Minimal" && root.face !== "Compact"
            Layout.fillWidth: true
            Text { visible: !root.small; text: root.stamp(root.position); font.family: root.typeface; font.pixelSize: 10; color: root.muted }
            IrisScrubber {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                value: root.duration > 0 ? root.position / root.duration : 0
                seekable: root.interactive && !!root.player?.canSeek && root.duration > 0
                fillColor: root.accent
                onSeekRequested: fraction => MprisController.seekFraction(root.player, fraction)
            }
            Text { visible: !root.small; text: root.stamp(root.duration); font.pixelSize: 10; color: root.muted }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: WidgetStore.s(root.small ? 4 : 10)
            Repeater {
                model: ["skip_previous", root.playing ? "pause" : "play_arrow", "skip_next"]
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool available: root.interactive && Boolean(index === 0 ? root.player?.canGoPrevious : index === 2 ? root.player?.canGoNext : root.player?.canTogglePlaying)
                    implicitWidth: WidgetStore.s(index === 1 ? 44 : 30)
                    implicitHeight: WidgetStore.s(28)
                    radius: root.nihil ? 5 : height / 2
                    color: index === 1 ? root.accent : "transparent"
                    opacity: available ? 1 : 0.45
                    Text { anchors.centerIn: parent; text: parent.modelData; font.family: Theme.fontFamilyIcon; font.pixelSize: WidgetStore.si(19); color: parent.index === 1 ? root.nihil ? Theme.bg : Theme.onAccent : root.ink }
                    TapHandler {
                        enabled: parent.available
                        onTapped: {
                            if (parent.index === 0) root.player.previous();
                            else if (parent.index === 2) root.player.next();
                            else root.player.togglePlaying();
                        }
                    }
                }
            }
            Text {
                visible: root.face === "Cover"
                text: "lyrics"
                font.family: Theme.fontFamilyIcon
                color: root.accent
                TapHandler { enabled: root.interactive; onTapped: root.expandedCover = !root.expandedCover }
            }
        }
    }
}
