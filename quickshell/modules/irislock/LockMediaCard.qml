pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs
import qs.services
import ".."

Item {
    id: card

    readonly property var player: MprisController.activePlayer
    readonly property bool hasPlayer: player !== null && player !== undefined
    readonly property string trackTitle: hasPlayer ? (player.trackTitle || player.identity || "Unknown Track") : "Nothing playing"
    readonly property string trackAlbum: hasPlayer ? (player.trackAlbum || "") : ""
    readonly property string trackArtist: {
        if (!hasPlayer) return "Start media on desktop";
        const a = player.trackArtist || player.identity || "";
        return (trackAlbum && trackAlbum.toLowerCase() !== a.toLowerCase() && trackAlbum.toLowerCase() !== trackTitle.toLowerCase())
            ? (a + " · " + trackAlbum)
            : a;
    }
    readonly property string sourceLabel: hasPlayer ? (player.identity || "Media") : ""
    readonly property bool isPlaying: hasPlayer && (player.playbackState === MprisPlaybackState.Playing || player.isPlaying)
    readonly property bool hasMultiPlayer: (MprisController.players?.length ?? 0) > 1

    readonly property string rawArtUrl: {
        if (!hasPlayer) return "";
        const u = MprisController.rawArtUrlFor(player);
        if (u.length > 0) return u;
        return MprisController.artUrl ? String(MprisController.artUrl) : "";
    }
    readonly property string displayArt: CoverArt.source(rawArtUrl)

    property bool controlsOpen: false
    property real posSec: 0
    property real lenSec: 0
    readonly property bool hasTimeline: hasPlayer && lenSec > 1
    readonly property bool canShuffle: hasPlayer && (player?.shuffleSupported ?? false) && (player?.canControl ?? false)
    readonly property bool canLoop: hasPlayer && (player?.loopSupported ?? false) && (player?.canControl ?? false)
    readonly property int loopState: player?.loopState ?? MprisLoopState.None

    function fmtTime(sec: real): string {
        const s = Math.max(0, Math.floor(sec));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + String(r).padStart(2, "0");
    }

    function syncProgress(): void {
        if (!hasPlayer) {
            posSec = 0;
            lenSec = 0;
            return;
        }
        const len = MprisController.trackLengthOf(player) || player.length || 0;
        const pos = MprisController.trackPositionOf(player) || player.position || 0;
        lenSec = len > 0 ? len : 0;
        posSec = Math.max(0, Math.min(lenSec > 0 ? lenSec : pos, pos));
    }

    Timer {
        interval: 750
        repeat: true
        running: card.visible && card.hasPlayer
        triggeredOnStart: true
        onTriggered: card.syncProgress()
    }

    implicitHeight: body.implicitHeight

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        // Cover art + metadata
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ClippingRectangle {
                Layout.preferredWidth: 78
                Layout.preferredHeight: 78
                radius: 12
                color: LockPalette.lavenderBg

                Image {
                    id: coverImg
                    sourceSize: Qt.size(180, 180)
                    anchors.fill: parent
                    source: card.displayArt
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: coverImg.status !== Image.Ready
                    text: "music_note"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 26
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 24, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: LockPalette.lavender
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.controlsOpen = !card.controlsOpen
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Text {
                    Layout.fillWidth: true
                    visible: card.hasPlayer
                    text: (card.isPlaying ? "Playing · " : "Paused · ") + card.sourceLabel
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: LockPalette.lavender
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: card.trackTitle
                        font.family: "Google Sans Flex"
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                        color: LockPalette.ink
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Rectangle {
                        visible: card.controlsOpen && card.hasMultiPlayer
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: swRow.implicitWidth + 12
                        radius: 11
                        color: LockPalette.raised

                        RowLayout {
                            id: swRow
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                text: "swap_horiz"
                                font.family: Theme.fontFamilyIcon
                                font.pixelSize: 13
                                renderType: Text.CurveRendering
                                color: LockPalette.lavender
                            }
                            Text {
                                text: (card.player?.identity || "Media").slice(0, 8)
                                font.family: "Google Sans Flex"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: LockPalette.inkMuted
                                renderType: Text.NativeRendering
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const list = MprisController.players || [];
                                if (list.length > 1) {
                                    const idx = list.indexOf(card.player);
                                    MprisController.trackedPlayer = list[(idx + 1) % list.length];
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: card.trackArtist
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: LockPalette.inkMuted
                    renderType: Text.NativeRendering
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }


            }
        }

        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: card.visible && card.isPlaying && LyricsService.activePlayer === card.player
                && LyricsService.currentIndex >= 0
                ? (LyricsService.syncedLines?.[LyricsService.currentIndex]?.text ?? "").trim() : ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            color: Qt.tint(LockPalette.ink, Qt.alpha(LockPalette.sky, 0.35))
            font.family: "Google Sans Flex"
            font.pixelSize: 15
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: card.hasTimeline
            spacing: 2

            IrisScrubber {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                implicitHeight: 16
                seekable: card.player?.canSeek ?? false
                value: card.lenSec > 0 ? Math.max(0, Math.min(1, card.posSec / card.lenSec)) : 0
                fillColor: LockPalette.lavender
                trackColor: Qt.alpha(LockPalette.ink, 0.20)
                onSeekRequested: frac => {
                    MprisController.seekFraction(card.player, frac);
                    card.posSec = frac * card.lenSec;
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: card.fmtTime(card.posSec)
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.inkMuted
                    renderType: Text.NativeRendering
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "-" + card.fmtTime(Math.max(0, card.lenSec - card.posSec))
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.inkMuted
                    renderType: Text.NativeRendering
                }
            }
        }

        // Transport Buttons (crisp luminous pearl Play pill + calm dark surface controls)
        RowLayout {
            Layout.fillWidth: true
            visible: card.hasPlayer
            spacing: 8

            Rectangle {
                visible: card.controlsOpen
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, shfMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: shfMa.containsMouse
                    ? (LockPalette.hover)
                    : "transparent"
                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    anchors.centerIn: parent
                    text: card.canShuffle ? "shuffle" : "replay_10"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 17
                    renderType: Text.CurveRendering
                    color: (card.canShuffle && (card.player?.shuffle ?? false))
                        ? LockPalette.lavender
                        : LockPalette.inkMuted
                }

                MouseArea {
                    id: shfMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (card.canShuffle) card.player.shuffle = !(card.player?.shuffle ?? false);
                        else if (card.lenSec > 0) MprisController.seekFraction(card.player, Math.max(0, (card.posSec - 10) / card.lenSec));
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, prevMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                opacity: (card.player?.canGoPrevious ?? true) ? 1.0 : 0.4
                color: prevMa.containsMouse
                    ? (LockPalette.hover)
                    : "transparent"
                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    anchors.centerIn: parent
                    text: "skip_previous"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 20
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: LockPalette.ink
                }

                MouseArea {
                    id: prevMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: card.player?.canGoPrevious ?? true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.player.previous()
                }
            }

            // Soft Lavender / Pearl Play Pill (no loud green)
            Rectangle {
                Layout.preferredWidth: 56
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, playMa.containsPress, card.isPlaying)
                Behavior on radius { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                color: playMa.containsMouse ? LockPalette.ink : LockPalette.lavender
                scale: playMa.pressed ? 0.94 : 1.0
                Behavior on scale { NumberAnimation { duration: 90 } }
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: card.isPlaying ? "pause" : "play_arrow"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 22
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 24, "wght": 600 })
                    renderType: Text.CurveRendering
                    color: LockPalette.surface
                }

                MouseArea {
                    id: playMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: card.hasPlayer && (card.player?.canControl ?? false)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.player?.togglePlaying()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, nextMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                opacity: (card.player?.canGoNext ?? true) ? 1.0 : 0.4
                color: nextMa.containsMouse
                    ? (LockPalette.hover)
                    : "transparent"
                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    anchors.centerIn: parent
                    text: "skip_next"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 20
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: LockPalette.ink
                }

                MouseArea {
                    id: nextMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: card.player?.canGoNext ?? true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.player.next()
                }
            }

            Rectangle {
                visible: card.controlsOpen
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, repMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: repMa.containsMouse
                    ? (LockPalette.hover)
                    : "transparent"
                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    anchors.centerIn: parent
                    text: card.canLoop
                        ? (card.loopState === MprisLoopState.Track ? "repeat_one" : "repeat")
                        : "forward_10"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 17
                    renderType: Text.CurveRendering
                    color: (card.canLoop && card.loopState !== MprisLoopState.None)
                        ? LockPalette.lavender
                        : LockPalette.inkMuted
                }

                MouseArea {
                    id: repMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (card.canLoop) {
                            const nxt = card.loopState === MprisLoopState.None
                                ? MprisLoopState.Playlist
                                : (card.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None);
                            card.player.loopState = nxt;
                        } else if (card.lenSec > 0) {
                            MprisController.seekFraction(card.player, Math.min(1, (card.posSec + 10) / card.lenSec));
                        }
                    }
                }
            }
        }
    }
}
