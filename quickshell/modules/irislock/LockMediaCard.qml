pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs
import qs.services
import ".."

LockCardFrame {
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
        interval: 250
        repeat: true
        running: card.visible && card.hasPlayer
        triggeredOnStart: true
        onTriggered: card.syncProgress()
    }

    implicitHeight: body.implicitHeight + 34

    // Subtle soft mauve-rose editorial wash behind album card
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: card.hasPlayer
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(LockPalette.lavender, card.isPlaying ? 0.14 : 0.07) }
            GradientStop { position: 0.7; color: "transparent" }
        }
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 17
        spacing: 12

        // Cover art + metadata + live eq
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ClippingRectangle {
                Layout.preferredWidth: 62
                Layout.preferredHeight: 62
                radius: 16
                color: LockPalette.lavenderBg

                Image {
                    id: coverImg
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
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: card.trackTitle
                        font.family: "Google Sans Flex"
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: LockPalette.ink
                        renderType: Text.QtRendering
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Rectangle {
                        visible: card.hasMultiPlayer
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: swRow.implicitWidth + 12
                        radius: 11
                        color: Theme.m3.surface_container_high ?? "#232630"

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
                                renderType: Text.QtRendering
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
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: LockPalette.inkMuted
                    renderType: Text.QtRendering
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: card.hasPlayer
                    spacing: 6

                    Row {
                        spacing: 3
                        Layout.alignment: Qt.AlignVCenter

                        Repeater {
                            model: 4
                            delegate: Rectangle {
                                required property int index
                                width: 3
                                radius: 1.5
                                anchors.bottom: parent.bottom
                                height: card.isPlaying ? (5 + ((barTick.phase + index * 2) % 4) * 3) : 4
                                color: card.isPlaying ? LockPalette.coral : Qt.alpha(LockPalette.inkMuted, 0.35)
                                Behavior on height { NumberAnimation { duration: 150 } }
                            }
                        }

                        Timer {
                            id: barTick
                            property int phase: 0
                            interval: 180
                            repeat: true
                            running: card.visible && card.isPlaying
                            onTriggered: phase = (phase + 1) % 8
                        }
                    }

                    Text {
                        text: card.isPlaying ? ("Playing · " + card.sourceLabel) : ("Paused · " + card.sourceLabel)
                        font.family: "Google Sans Flex"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: card.isPlaying ? LockPalette.lavender : LockPalette.inkSubtle
                        renderType: Text.QtRendering
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // Material 3 Expressive Wavy Timeline in Soft Lavender/Rose
        ColumnLayout {
            Layout.fillWidth: true
            visible: card.hasTimeline
            spacing: 2

            IrisScrubber {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                implicitHeight: 22
                wavy: true
                isPlaying: card.isPlaying
                wavelength: 22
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
                    renderType: Text.QtRendering
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "-" + card.fmtTime(Math.max(0, card.lenSec - card.posSec))
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.inkMuted
                    renderType: Text.QtRendering
                }
            }
        }

        // Transport Buttons (crisp luminous pearl Play pill + calm dark surface controls)
        RowLayout {
            Layout.fillWidth: true
            visible: card.hasPlayer
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 18
                color: shfMa.containsMouse
                    ? (Theme.m3.surface_container_highest ?? "#2d303c")
                    : (Theme.m3.surface_container_high ?? "#21242d")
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
                Layout.preferredHeight: 36
                radius: 18
                opacity: (card.player?.canGoPrevious ?? true) ? 1.0 : 0.4
                color: prevMa.containsMouse
                    ? (Theme.m3.surface_container_highest ?? "#2d303c")
                    : (Theme.m3.surface_container_high ?? "#21242d")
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
                Layout.preferredHeight: 38
                radius: card.isPlaying ? 13 : 19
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
                    color: Theme.m3.surface_container_lowest ?? "#0c0d11"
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
                Layout.preferredHeight: 36
                radius: 18
                opacity: (card.player?.canGoNext ?? true) ? 1.0 : 0.4
                color: nextMa.containsMouse
                    ? (Theme.m3.surface_container_highest ?? "#2d303c")
                    : (Theme.m3.surface_container_high ?? "#21242d")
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
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 18
                color: repMa.containsMouse
                    ? (Theme.m3.surface_container_highest ?? "#2d303c")
                    : (Theme.m3.surface_container_high ?? "#21242d")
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
