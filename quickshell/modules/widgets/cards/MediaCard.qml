pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.modules.common.widgets as CommonWidgets
import Quickshell.Services.Mpris
import "../../../"
import "../../../services"
import "../../"
import "../"

Item {
    id: root
    property bool nativeBackground: true

    property bool active: true
    property bool interactive: true
    readonly property var opts: WidgetStore.cardOptions("media")
    readonly property bool showDuration: opts.showDuration !== false
    readonly property bool showArt: opts.showArt !== false
    readonly property bool showBadge: opts.showBadge !== false

    readonly property var player: MprisController.activePlayer
    readonly property bool hasPlayer: root.player !== null && root.player !== undefined
    readonly property bool playing: root.hasPlayer && root.player.playbackState === MprisPlaybackState.Playing
    readonly property string trackTitle: root.hasPlayer ? String(root.player.trackTitle || "") : ""
    readonly property string trackArtist: root.hasPlayer ? String(root.player.trackArtist || "") : ""
    // MprisController.artUrl already resolves the active player's live and cached
    // artwork. Calling rawArtUrlFor() here repeats its cache update side effect
    // while evaluating artUrl, creating a QML binding loop.
    readonly property string rawArtUrl: root.hasPlayer ? String(MprisController.artUrl || "") : ""
    readonly property string artUrl: CoverArt.source(root.rawArtUrl)
    readonly property real trackLength: {
        if (!root.hasPlayer) return 0;
        if (root.player.lengthSupported && Number(root.player.length) > 0)
            return Number(root.player.length);
        if (root.player.metadata && root.player.metadata["mpris:length"])
            return Number(root.player.metadata["mpris:length"]) / 1000000;
        return 0;
    }

    property real positionSec: 0

    readonly property var tone: Theme.toneFor("media")
    readonly property color accent: tone.accent
    readonly property color onAccent: tone.onAccent
    readonly property color secondary: Theme.m3.secondary ?? "#67e8f9"
    readonly property color fg: root.tone.onContainer
    readonly property color muted: Qt.alpha(root.fg, 0.72)

    function formatTime(seconds) {
        const total = Math.max(0, Math.round(Number(seconds) || 0));
        const minutes = Math.floor(total / 60);
        const rest = total % 60;
        return minutes + ":" + (rest < 10 ? "0" : "") + rest;
    }

    function refreshPosition() {
        const p = root.player;
        if (!p) {
            root.positionSec = 0;
            return;
        }
        if (typeof p.positionChanged === "function") p.positionChanged();
        root.positionSec = Math.max(0, Number(p.position) || 0);
    }

    function cyclePlayer() {
        if (MprisController.players && MprisController.players.length > 1) {
            const list = MprisController.players;
            let idx = -1;
            for (let i = 0; i < list.length; i++) {
                if (list[i] === root.player) { idx = i; break; }
            }
            MprisController.setActivePlayer(list[(idx + 1) % list.length]);
        }
    }

    Timer {
        interval: 500
        repeat: true
        running: root.active && root.hasPlayer
        onTriggered: root.refreshPosition()
    }

    Connections {
        target: root.player
        function onTrackTitleChanged() { root.refreshPosition(); }
        function onPlaybackStateChanged() { root.refreshPosition(); }
    }

    Component.onCompleted: root.refreshPosition()

    Rectangle {
        anchors.fill: parent
        radius: WidgetStore.s(28)

        color: root.nativeBackground ? (root.tone.container) : "transparent"

        // Rounded artwork; click to cycle available players.
        ClippingRectangle {
            id: artFrame
            visible: root.hasPlayer && root.showArt
            width: visible ? Math.max(0, Math.min(root.width * 0.43, root.height - WidgetStore.s(28))) : 0
            height: width
            anchors {
                left: parent.left
                leftMargin: WidgetStore.s(14)
                verticalCenter: parent.verticalCenter
            }
            radius: WidgetStore.s(36)

            color: Theme.m3.surface_container_lowest ?? "#0b0b12"

            Image {
                id: artImage
                anchors.fill: parent
                source: root.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                sourceSize: Qt.size(
                    Math.min(512, Math.max(96, Math.round(width * 2 * WidgetStore.qtScale))),
                    Math.min(512, Math.max(96, Math.round(height * 2 * WidgetStore.qtScale)))
                )
                visible: status === Image.Ready
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: !artImage.visible
                text: "album"
                iconSize: WidgetStore.si(64)
                color: root.muted
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.interactive && MprisController.players && MprisController.players.length > 1
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.cyclePlayer()
            }
        }

        // Metadata and transport use the same Material palette as the user card.
        Item {
            id: infoColumn
            anchors {
                left: artFrame.visible ? artFrame.right : parent.left
                leftMargin: WidgetStore.s(14)
                right: parent.right
                rightMargin: WidgetStore.s(14)
                top: parent.top
                topMargin: artFrame.visible ? (root.height - artFrame.height) / 2 : WidgetStore.s(24)
                bottom: parent.bottom
                bottomMargin: artFrame.visible ? (root.height - artFrame.height) / 2 : WidgetStore.s(24)
            }
            visible: root.hasPlayer

            Rectangle {
                id: nowPlayingTag
                width: tagLabel.implicitWidth + WidgetStore.s(18)
                height: root.showBadge ? WidgetStore.s(24) : 0
                visible: root.showBadge
                radius: height / 2

                color: Qt.alpha(root.fg, 0.08)

                Text {
                    id: tagLabel
                    anchors.centerIn: parent
                    text: root.playing ? "Now playing" : "Paused"
                    color: root.muted
                    font.family: "Google Sans Flex"
                    font.pixelSize: WidgetStore.si(11)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0
                    renderType: Text.NativeRendering
                }
            }

            Text {
                id: titleText
                anchors {
                    top: nowPlayingTag.bottom
                    topMargin: root.showBadge ? WidgetStore.s(10) : 0
                    left: parent.left
                    right: parent.right
                }
                text: root.trackTitle || "Unknown track"
                color: root.fg
                font.family: "Google Sans Flex"
                font.pixelSize: WidgetStore.si(20)
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                lineHeight: 1.08
                font.hintingPreference: Font.PreferVerticalHinting
                renderType: Text.NativeRendering
            }

            Text {
                id: artistText
                anchors {
                    top: titleText.bottom
                    topMargin: WidgetStore.s(4)
                    left: parent.left
                    right: parent.right
                }
                text: root.trackArtist || "Unknown artist"
                color: root.muted
                font.family: "Google Sans Flex"
                font.pixelSize: WidgetStore.si(12)
                font.weight: Font.Medium
                elide: Text.ElideRight
                font.hintingPreference: Font.PreferVerticalHinting
                renderType: Text.NativeRendering
            }

            RowLayout {
                id: timeRow
                visible: root.showDuration
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: progressTrack.top
                    bottomMargin: WidgetStore.s(4)
                }

                Text {
                    text: root.formatTime(root.positionSec)
                    color: root.muted
                    font.family: "Google Sans Flex"
                    font.pixelSize: WidgetStore.si(10)
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }

                Item { Layout.fillWidth: true }

                Text {
                    id: timeEnd
                    text: root.trackLength > 0 ? root.formatTime(root.trackLength) : "--:--"
                    color: root.muted
                    font.family: "Google Sans Flex"
                    font.pixelSize: WidgetStore.si(10)
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }
            }

            Item {
                id: progressTrack
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: controlsRow.top
                    bottomMargin: WidgetStore.s(12)
                }
                height: WidgetStore.s(16)

                CommonWidgets.StyledProgressBar {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: WidgetStore.s(4)
                    valueBarHeight: height
                    valueBarGap: WidgetStore.s(6)
                    highlightColor: root.accent
                    trackColor: Qt.alpha(root.fg, 0.16)
                    value: root.trackLength > 0
                        ? Math.max(0, Math.min(1, root.positionSec / root.trackLength)) : 0
                    wavy: root.playing
                    animateWave: root.active && root.visible && root.playing
                    waveAmplitudeMultiplier: root.playing ? 0.8 : 0
                    waveFrequency: 7
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.interactive && root.hasPlayer && root.player.canSeek && root.trackLength > 0
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    function seekAt(px) {
                        const f = Math.max(0, Math.min(1, px / Math.max(1, width)));
                        const sec = f * root.trackLength;
                        root.player.position = sec;
                        root.positionSec = sec;
                    }
                    onClicked: (e) => seekAt(e.x)
                    onPositionChanged: (e) => { if (pressed) seekAt(e.x); }
                }
            }

            Row {
                id: controlsRow
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                spacing: WidgetStore.s(10)

                TransportKey {
                    iconName: "skip_previous"
                    keySize: WidgetStore.s(36)
                    keyEnabled: root.hasPlayer && root.player.canGoPrevious
                    onTriggered: if (root.player) root.player.previous()
                }

                TransportKey {
                    iconName: root.playing ? "pause" : "play_arrow"
                    keySize: WidgetStore.s(56)
                    primary: true
                    keyEnabled: root.hasPlayer
                    onTriggered: if (root.player) root.player.togglePlaying()
                }

                TransportKey {
                    iconName: "skip_next"
                    keySize: WidgetStore.s(36)
                    keyEnabled: root.hasPlayer && root.player.canGoNext
                    onTriggered: if (root.player) root.player.next()
                }
            }
        }

        // Empty state
        Item {
            anchors.fill: parent
            visible: !root.hasPlayer

            Column {
                anchors.centerIn: parent
                spacing: WidgetStore.s(10)

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: WidgetStore.s(56)
                    height: WidgetStore.s(56)
                    radius: WidgetStore.s(28)

                    color: root.accent

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "music_note"
                        iconSize: WidgetStore.si(28)
                        fill: 1
                        color: root.onAccent
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Nothing playing"
                    color: root.fg
                    font.family: "Google Sans Flex"
                    font.pixelSize: WidgetStore.si(16)
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Play media in any app"
                    color: root.muted
                    font.family: "Google Sans Flex"
                    font.pixelSize: WidgetStore.si(11)
                    renderType: Text.NativeRendering
                }
            }
        }
    }

    component TransportKey: Item {
        property string iconName: ""
        property real keySize: WidgetStore.s(36)
        id: key
        property bool primary: false
        property bool keyEnabled: true
        signal triggered()

        width: keySize
        height: keySize
        anchors.verticalCenter: parent.verticalCenter
        opacity: keyEnabled ? 1.0 : 0.42
        Accessible.role: Accessible.Button
        Accessible.name: iconName === "skip_previous" ? "Previous track"
            : iconName === "skip_next" ? "Next track"
            : root.playing ? "Pause" : "Play"

        Item {
            anchors.fill: parent
            scale: tMouse.pressed ? 0.92 : (tMouse.containsMouse ? 1.04 : 1)
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            ExpressiveShape {
                anchors.fill: parent
                visible: key.primary
                shape: "cookie12"
                color: root.accent
                rotation: root.playing ? 15 : 0
                Behavior on rotation { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            }
            Rectangle {
                anchors.fill: parent
                visible: !key.primary
                radius: height / 2
                color: tMouse.containsMouse ? Qt.alpha(root.fg, 0.18) : Qt.alpha(root.fg, 0.08)
                Behavior on color { ColorAnimation { duration: 140 } }
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: key.iconName
                iconSize: WidgetStore.si(key.primary ? 27 : 19)
                fill: 1
                color: key.primary ? root.onAccent : root.fg
            }
        }

        MouseArea {
            id: tMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.interactive && keyEnabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: triggered()
        }
    }
}
