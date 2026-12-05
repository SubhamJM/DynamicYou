pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Item {
    id: root

    required property var player
    property bool interactive: true
    property bool positionUpdatesActive: false
    readonly property string displayedArtFilePath: player ? MprisController.resolvedArtUrl : ""
    readonly property string effectiveArtist: player?.trackArtist ?? ""
    readonly property string effectiveTitle: player?.trackTitle ?? ""
    readonly property bool effectiveCanGoNext: player?.canGoNext ?? false
    readonly property bool effectiveCanGoPrevious: player?.canGoPrevious ?? false
    readonly property bool effectiveIsPlaying: player?.isPlaying ?? false
    readonly property real effectiveLength: MprisController.trackLengthOf(player)
    property real effectivePosition: 0

    onPlayerChanged: refresh()
    onEffectiveTitleChanged: refresh()
    onEffectiveIsPlayingChanged: refresh()
    onEffectiveLengthChanged: refresh()

    Connections {
        target: root.player
        function onPositionChanged() { root.refresh(); }
    }

    Timer {
        interval: 250
        repeat: true
        running: root.positionUpdatesActive
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    function refresh(): void { effectivePosition = MprisController.trackPositionOf(player); }
    function togglePlaying(): void { if (interactive && player?.canTogglePlaying) player.togglePlaying(); }
    function next(): void { if (interactive && effectiveCanGoNext) player.next(); }
    function previous(): void { if (interactive && effectiveCanGoPrevious) player.previous(); }
}
