import QtQuick
import QtMultimedia
import qs.services

Item {
    id: root
    required property real volume

    readonly property bool anyPlaying: loop.playbackState === MediaPlayer.PlayingState
    readonly property MediaPlayer loopPlayer: loop
    readonly property NumberAnimation loopFadeAnim: loopFade

    function stopAll() {
        loopFade.stop();
        loop.stop();
    }

    MediaDevices {
        id: mediaDevices
    }

    MediaPlayer {
        id: loop
        property real volumeScale: 1
        onPlaybackStateChanged: {
            if (playbackState !== MediaPlayer.PlayingState)
                SoundService._schedulePlayersUnload();
        }
        audioOutput: AudioOutput {
            device: mediaDevices.defaultAudioOutput
            volume: root.volume * loop.volumeScale
        }
        loops: MediaPlayer.Infinite
    }

    NumberAnimation {
        id: loopFade
        target: loop
        property: "volumeScale"
        from: 0
        to: 1
        easing.type: Easing.InQuad
    }
}
