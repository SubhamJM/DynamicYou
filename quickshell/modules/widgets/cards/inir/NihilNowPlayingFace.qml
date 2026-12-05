// Based on iNiR by snowarch (https://github.com/snowarch/inir).
// Modified for Dynamic You. See NOTICE and LICENSE in this directory.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import Quickshell.Widgets
import qs.services
import qs.modules.common
import Quickshell
import ".."

// What plays, as NiHiL's Media page shows it: the cover on a glow of its own colours, the title, a timeline the hand
// sets, the keys, and on Large shuffle, repeat and every player there is. With nothing playing it shows the song that
// played last, and a tap opens its player again.
NihilFace {
    id: root

    readonly property var player: MprisController.activePlayer
    readonly property var players: MprisController.players
    readonly property bool playing: root.player?.isPlaying ?? false
    readonly property real length: MprisController.trackLengthOf(root.player)
    property real position: 0
    readonly property real progress: root.length > 0 ? Math.min(1, root.position / root.length) : 0

    readonly property var last: PlaybackMemory.lastPlayed
    readonly property var lastApp: PlaybackMemory.lastApp

    function playerName(player: var): string {
        return player?.identity || player?.desktopEntry || Translation.tr("Player");
    }
    readonly property bool remembered: !root.player && String(root.last.title ?? "").length > 0 && root.lastApp !== null
    readonly property bool known: Boolean(root.player) || root.remembered
    readonly property string title: root.player ? (root.player.trackTitle || Translation.tr("Unknown track")) : String(root.last.title ?? "")
    readonly property string artist: root.player ? root.player.trackArtist : String(root.last.artist ?? "")
    readonly property string album: root.player ? String(root.player.trackAlbum ?? "") : ""
    readonly property string art: root.player ? MprisController.resolvedArtUrl
        : String(root.last.art ?? "").length > 0 ? String(root.last.art) : ""
    readonly property string source: {
        if (!root.player) return [String(root.last.source ?? ""), root.ago(Number(root.last.at ?? 0))].filter(part => part.length > 0).join(" · ")
        const identity = String(root.player.identity || String(root.player.desktopEntry ?? "").split(".").pop() || "")
        return identity.length > 0 ? identity.charAt(0).toUpperCase() + identity.slice(1) : ""
    }
    readonly property real keySize: root.dp(root.small ? 34 : root.large ? 40 : 32)

    function readPosition(): void { root.position = MprisController.trackPositionOf(root.player) }
    function seekTo(share: real): void {
        if (!root.player?.canSeek || root.length <= 0) return
        const at = share * root.length
        MprisController.seekFraction(root.player, share)
        root.position = at
    }
    function clock(seconds: real): string {
        const s = Math.max(0, Math.floor(seconds))
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(r).padStart(2, "0")
    }
    function ago(at: real): string {
        if (at <= 0) return ""
        const minutes = Math.round((Date.now() - at) / 60000)
        return minutes < 1 ? Translation.tr("Now") : minutes < 60 ? Translation.tr("%1 min ago").arg(minutes)
            : minutes < 1440 ? Translation.tr("%1 h ago").arg(Math.round(minutes / 60))
            : Translation.tr("%1 days ago").arg(Math.round(minutes / 1440))
    }
    function toggle(): void {
        if (root.player) root.player.togglePlaying()
        else PlaybackMemory.resume()
    }

    onPlayerChanged: root.readPosition()
    onPlayingChanged: root.readPosition()
    onTitleChanged: root.readPosition()
    Connections {
        target: root.player
        function onPositionChanged() { root.readPosition() }
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.moving && root.playing && root.length > 0
        onTriggered: root.readPosition()
    }

    // The cover's own colours, blurred far behind everything on the glass.
    ClippingRectangle {
        x: -root.padding
        y: -root.padding
        width: root.width + 2 * root.padding
        height: root.height + 2 * root.padding
        radius: root.radius
        color: "transparent"
        visible: !root.clear && haze.status === Image.Ready
        Image {
            id: haze
            anchors.centerIn: parent
            width: parent.width * 1.3
            height: parent.height * 1.3
            source: root.clear ? "" : root.art
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: haze
            source: haze
            blurEnabled: true
            blur: 1
            blurMax: 64
            saturation: 0.15
            opacity: (root.darkText ? 0.34 : 0.4) * (root.player ? 1 : 0.6)
            Behavior on opacity { NumberAnimation { duration: NihilStyle.durationMedium } }
        }
    }

    NihilFaceBlank {
        visible: !root.known
        face: root
        glyph: "music"
        title: Translation.tr("Nothing playing")
        detail: Translation.tr("Music you play shows up here")
    }

    component Cover: ClippingRectangle {
        id: cover
        radius: Math.max(root.dp(6), Math.min(root.radius - root.padding / 2, Math.round(width * 0.12)))
        color: root.fill
        NIcon {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: "music"
            size: Math.round(cover.width * 0.36)
            color: root.foregroundTertiary
        }
        Image {
            id: art
            anchors.fill: parent
            source: cover.visible ? root.art : ""
            retainWhileLoading: true
            sourceSize: Qt.size(Math.max(128, cover.width * 2), Math.max(128, cover.height * 2))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: root.player ? 1 : 0.72
        }
        Rectangle {
            anchors.fill: parent
            radius: cover.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(root.foreground, 0.12)
        }
    }

    component Times: Item {
        implicitHeight: elapsed.implicitHeight
        visible: root.player !== null && root.length > 0
        NText {
            id: elapsed
            text: root.clock(root.position)
            figures: true
            font.pixelSize: root.dp(11)
            color: root.foregroundTertiary
        }
        NText {
            anchors.right: parent.right
            text: "-" + root.clock(root.length - root.position)
            figures: true
            font.pixelSize: root.dp(11)
            color: root.foregroundTertiary
        }
    }

    component Timeline: NihilFaceBar {
        foreground: root.foreground
        tint: root.accent
        implicitHeight: root.dp(4)
        animated: root.moving
        visible: root.player !== null && root.length > 0
        level: root.progress
        seekable: root.widget.interactive && (root.player?.canSeek ?? false)
        name: Translation.tr("Position")
        onPicked: share => root.seekTo(share)
    }

    component Keys: Row {
        id: keys
        property bool full: false
        property bool playOnly: false
        spacing: root.dp(root.large ? 8 : 4)
        NihilFaceKey {
            face: root
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(root.keySize * 0.85)
            height: width
            visible: keys.full && (root.player?.shuffleSupported ?? false)
            lit: root.player?.shuffle ?? false
            glyph: "shuffle"
            glyphSize: root.dp(15)
            Accessible.name: Translation.tr("Shuffle")
            onClicked: root.player.shuffle = !root.player.shuffle
        }
        NihilFaceKey {
            face: root
            anchors.verticalCenter: parent.verticalCenter
            width: root.keySize
            height: width
            visible: !keys.playOnly && Boolean(root.player)
            enabled: root.player?.canGoPrevious ?? false
            glyph: "previous"
            Accessible.name: Translation.tr("Previous track")
            onClicked: root.player.previous()
        }
        NihilFaceKey {
            face: root
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(root.keySize * (root.large ? 1.3 : 1.15))
            height: width
            lit: true
            enabled: root.player ? (root.player.canTogglePlaying ?? false) : root.remembered
            glyph: root.playing ? "pause" : "play"
            glyphSize: root.dp(root.large ? 22 : 18)
            Accessible.name: !root.player ? Translation.tr("Resume") : root.playing ? Translation.tr("Pause") : Translation.tr("Play")
            onClicked: root.toggle()
        }
        NihilFaceKey {
            face: root
            anchors.verticalCenter: parent.verticalCenter
            width: root.keySize
            height: width
            visible: !keys.playOnly && Boolean(root.player)
            enabled: root.player?.canGoNext ?? false
            glyph: "next"
            Accessible.name: Translation.tr("Next track")
            onClicked: root.player.next()
        }
        NihilFaceKey {
            face: root
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(root.keySize * 0.85)
            height: width
            visible: keys.full && (root.player?.loopSupported ?? false)
            lit: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
            glyph: "restart"
            glyphSize: root.dp(15)
            Accessible.name: Translation.tr("Repeat")
            onClicked: root.player.loopState = root.player.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                : root.player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
        }
    }

    // Small: the cover and the play key over the title and the timeline.
    Item {
        anchors.fill: parent
        visible: root.known && root.small

        Cover {
            id: smallCover
            width: Math.min(root.dp(64), parent.height - smallWords.implicitHeight - root.dp(10))
            height: width
        }
        Keys {
            anchors.right: parent.right
            anchors.verticalCenter: smallCover.verticalCenter
            playOnly: true
        }
        Column {
            id: smallWords
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: root.dp(3)
            Row {
                width: parent.width
                spacing: root.dp(6)
                NText {
                    width: parent.width - (smallPager.shown ? smallPager.width + parent.spacing : 0)
                    text: root.title
                    font.pixelSize: root.dp(14)
                    font.weight: Font.DemiBold
                    color: root.foreground
                }
                PlayerPager {
                    interactive: root.widget.interactive
                    id: smallPager
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.foreground
                    dot: root.dp(5)
                }
            }
            NText {
                width: parent.width
                visible: text.length > 0
                text: root.player ? root.artist : root.source
                font.pixelSize: root.dp(12)
                color: root.foregroundSecondary
            }
            Item { width: 1; height: root.dp(4); visible: smallBar.visible }
            Timeline { id: smallBar; width: parent.width; implicitHeight: root.dp(3) }
        }
    }

    // Medium: the cover beside what plays, its timeline and keys.
    Item {
        anchors.fill: parent
        visible: root.known && root.medium

        Cover {
            id: mediumCover
            width: parent.height
            height: width
        }
        Column {
            anchors.left: mediumCover.right
            anchors.leftMargin: root.dp(16)
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: root.dp(2)
            Row {
                width: parent.width
                visible: mediumSource.visible || mediumPager.shown
                spacing: root.dp(6)
                NText {
                    id: mediumSource
                    width: parent.width - (mediumPager.shown ? mediumPager.width + parent.spacing : 0)
                    visible: text.length > 0
                    text: root.player ? root.source : Translation.tr("Last played")
                    font.pixelSize: root.dp(11)
                    font.weight: Font.Medium
                    color: root.foregroundTertiary
                }
                PlayerPager {
                    interactive: root.widget.interactive
                    id: mediumPager
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.foregroundSecondary
                    dot: root.dp(5)
                }
            }
            NText {
                width: parent.width
                text: root.title
                font.pixelSize: root.dp(16)
                font.weight: Font.DemiBold
                color: root.foreground
            }
            NText {
                width: parent.width
                visible: text.length > 0
                text: root.player ? root.artist : [root.artist, root.source].filter(part => part.length > 0).join(" · ")
                font.pixelSize: root.dp(13)
                color: root.foregroundSecondary
            }
        }
        Column {
            anchors.left: mediumCover.right
            anchors.leftMargin: root.dp(16)
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: root.dp(6)
            Timeline { width: parent.width }
            Times { width: parent.width }
            Keys { anchors.horizontalCenter: parent.horizontalCenter }
        }
    }

    // Large: the cover leads beside the title; under them the timeline, every key, and the players to switch between.
    Item {
        anchors.fill: parent
        visible: root.known && root.large

        Cover {
            id: largeCover
            width: Math.round(Math.min(parent.width * 0.46, parent.height - largeBottom.height - root.dp(20)))
            height: width
        }
        Column {
            anchors.left: largeCover.right
            anchors.leftMargin: root.dp(16)
            anchors.right: parent.right
            anchors.verticalCenter: largeCover.verticalCenter
            spacing: root.dp(4)
            NText {
                width: parent.width
                visible: text.length > 0
                text: root.player ? root.source : Translation.tr("Last played")
                font.pixelSize: root.dp(12)
                font.weight: Font.Medium
                color: root.foregroundTertiary
            }
            NDisplay {
                width: parent.width
                size: root.dp(22)
                text: root.title
                color: root.foreground
                wrapMode: Text.Wrap
                maximumLineCount: 3
            }
            NText {
                width: parent.width
                visible: text.length > 0
                text: root.artist
                font.pixelSize: root.dp(13)
                color: root.foregroundSecondary
            }
            NText {
                width: parent.width
                visible: text.length > 0
                text: root.player ? root.album : root.source
                font.pixelSize: root.dp(12)
                color: root.foregroundTertiary
            }
        }
        Column {
            id: largeBottom
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: root.dp(10)
            Column {
                width: parent.width
                spacing: root.dp(6)
                visible: root.player !== null && root.length > 0
                Timeline { width: parent.width; implicitHeight: root.dp(5) }
                Times { width: parent.width }
            }
            Keys { full: true; anchors.horizontalCenter: parent.horizontalCenter }
            Row {
                id: playerKeys
                readonly property var shown: root.players.slice(0, 4)
                width: parent.width
                visible: root.players.length > 1
                spacing: root.dp(6)
                Repeater {
                    model: playerKeys.shown
                    NihilFaceKey {
                        required property var modelData
                        readonly property string name: root.playerName(modelData)
                        face: root
                        width: Math.min(implicitWidth, Math.floor((playerKeys.width - playerKeys.spacing * (playerKeys.shown.length - 1)) / playerKeys.shown.length))
                        height: root.dp(28)
                        glyph: modelData?.isPlaying ? "play" : "pause"
                        glyphSize: root.dp(12)
                        label: playerKeys.shown.some(other => other !== modelData && root.playerName(other) === name)
                            ? (modelData.trackTitle || name) : name
                        lit: modelData === root.player
                        onClicked: MprisController.setActivePlayer(modelData)
                    }
                }
            }
        }
    }
}
