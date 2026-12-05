pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    readonly property var player: MprisController.activePlayer
    readonly property var lastPlayed: history.lastPlayed
    readonly property var lastApp: lastPlayed.entry ? DesktopEntries.heuristicLookup(lastPlayed.entry) : null
    readonly property var playingTrack: [player, player?.isPlaying, player?.trackTitle, player?.trackArtist, MprisController.artUrl]
    onPlayingTrackChanged: rememberTrack()
    Component.onCompleted: rememberTrack()

    PersistentProperties {
        id: history
        reloadableId: "inir-now-playing"
        property var lastPlayed: ({})
    }

    function rememberTrack(): void {
        if (!player?.isPlaying || !player?.trackTitle)
            return;
        history.lastPlayed = {
            title: player.trackTitle, artist: player.trackArtist,
            art: MprisController.resolvedArtUrl, source: player.identity,
            entry: player.desktopEntry, at: Date.now()
        };
    }

    function resume(): void { lastApp?.execute(); }
}
