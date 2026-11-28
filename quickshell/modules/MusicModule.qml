pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl
import qs.services

Item {
    id: musicModule
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    property bool playerDropdownOpen: false

    component MediaLabel: Text {
        property int weightAxis: 440
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode !== "music") musicModule.playerDropdownOpen = false;
        }
    }

    Keys.onEscapePressed: (event) => {
        if (musicModule.playerDropdownOpen) {
            musicModule.playerDropdownOpen = false;
        } else {
            root.collapseToIdle();
        }
        event.accepted = true;
    }

    Keys.onSpacePressed: (event) => {
        musicModule.togglePlaying();
        event.accepted = true;
    }

    Keys.onLeftPressed: (event) => {
        musicModule.seek(musicModule.effectivePosition - 5);
        event.accepted = true;
    }

    Keys.onRightPressed: (event) => {
        musicModule.seek(musicModule.effectivePosition + 5);
        event.accepted = true;
    }

    Keys.onUpPressed: (event) => {
        musicModule.nudgeVolume(0.05);
        event.accepted = true;
    }

    Keys.onDownPressed: (event) => {
        musicModule.nudgeVolume(-0.05);
        event.accepted = true;
    }

    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_N) {
            musicModule.next();
            event.accepted = true;
        } else if (event.key === Qt.Key_P) {
            musicModule.previous();
            event.accepted = true;
        }
    }

    // ========================================================
    // 1. MPRIS PLAYER DISCOVERY & CYCLING ENGINE
    // ========================================================
    property string pinnedName: ""
    property var manualPlayer: null
    property bool isDraggingAnyStream: false
    CavaProcess {
        id: musicSpectrum
        active: root.activeMode === "music" && musicModule.hasPlayer && musicModule.effectiveIsPlaying
        bars: 40
    }
    readonly property bool isDraggingSeek: (typeof timelineScrubber !== "undefined" && timelineScrubber.isDragging) || isDraggingAnyStream

    function togglePanel(panelName) {
        if (panelName === "players" && realPlayers.length > 0) {
            playerDropdownOpen = !playerDropdownOpen;
        }
    }

    function isRealPlayer(p) {
        if (!p) return false;
        const name = (p.dbusName ?? "").toLowerCase();
        if (!name) return false;

        // 1. Drop playerctld proxy
        if (name.indexOf("playerctld") !== -1) return false;

        // 2. Drop Twitter / X noise
        const rawUrl = (p.metadata?.["xesam:url"] ?? "").toLowerCase();
        const lowerTitle = (p.trackTitle ?? "").toLowerCase();
        if (rawUrl.includes("x.com") || rawUrl.includes("twitter.com") ||
            lowerTitle.includes(" on x:") || lowerTitle.includes(" / x")) {
            return false;
        }

        // 3. Browser players (Brave, Chrome, Firefox, Chromium, Zen, Opera, etc.)
        const isBrowser = name.includes("brave") || name.includes("chrome") ||
                          name.includes("chromium") || name.includes("firefox") ||
                          name.includes("zen") || name.includes("vivaldi") ||
                          name.includes("opera") || name.includes("plasma-browser-integration");

        if (isBrowser) {
            if (p.playbackState === MprisPlaybackState.Playing || p.isPlaying) return true;
            const hasTitle = (p.trackTitle ?? "").trim().length > 0;
            const hasProgress = (p.position ?? 0) > 0 || (p.length ?? 0) > 0;
            if (hasTitle && (hasProgress || (p.length ?? 0) >= 15)) return true;
            if (hasTitle && (rawUrl.includes("youtube.com") || rawUrl.includes("youtu.be") ||
                             rawUrl.includes("spotify.com") || rawUrl.includes("soundcloud.com") ||
                             rawUrl.includes("twitch.tv") || rawUrl.includes("bandcamp.com"))) {
                return true;
            }
            return false;
        }

        // 4. Non-browser players (Spotify, VLC, MPV, Amberol, etc.)
        const hasTitle = (p.trackTitle ?? "").trim().length > 0;
        if (hasTitle || p.playbackState === MprisPlaybackState.Playing || p.isPlaying) return true;
        return false;
    }

    readonly property var allPlayers: {
        if (typeof Mpris === "undefined" || !Mpris.players) return [];
        return Mpris.players.values || [];
    }

    readonly property var realPlayers: {
        const list = [];
        for (let i = 0; i < allPlayers.length; i++) {
            if (isRealPlayer(allPlayers[i])) {
                list.push(allPlayers[i]);
            }
        }
        return list;
    }

    readonly property var activePlayer: {
        const list = realPlayers;
        if (pinnedName !== "") {
            for (let i = 0; i < list.length; i++) {
                if (list[i].dbusName === pinnedName) return list[i];
            }
        }

        const ctrl = (typeof MprisController !== "undefined") ? MprisController.activePlayer : null;
        const playingList = list.filter(p => p.playbackState === MprisPlaybackState.Playing || p.isPlaying);
        if (playingList.length > 0) {
            if (ctrl && playingList.indexOf(ctrl) !== -1) return ctrl;
            const withArt = playingList.find(p => MprisController.rawArtUrlFor(p) !== "");
            return withArt ?? playingList[0];
        }

        if (ctrl && list.indexOf(ctrl) !== -1) return ctrl;
        const pausedWithArt = list.find(p => MprisController.rawArtUrlFor(p) !== "");
        if (pausedWithArt) return pausedWithArt;
        if (list.length > 0) return list[0];
        return null;
    }

    readonly property var otherPlayers: realPlayers.filter(p => p.dbusName !== activePlayer?.dbusName)

    function cyclePlayer() {
        const list = realPlayers;
        if (list.length < 2) return;
        let index = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].dbusName === activePlayer?.dbusName) {
                index = i;
                break;
            }
        }
        musicModule.pinnedName = list[(index + 1) % list.length].dbusName;
    }

    function cycleLoop() {
        if (!activePlayer || !activePlayer.loopSupported) return;
        const state = activePlayer.loopState;
        if (state === MprisLoopState.None) activePlayer.loopState = MprisLoopState.Playlist;
        else if (state === MprisLoopState.Playlist) activePlayer.loopState = MprisLoopState.Track;
        else activePlayer.loopState = MprisLoopState.None;
    }

    function raisePlayer() {
        if (activePlayer && activePlayer.canRaise) {
            activePlayer.raise();
        } else {
            togglePlaying();
        }
    }

    // ========================================================
    // 2. REMOTE COVER CACHING VIA COVERART SERVICE
    // ========================================================
    readonly property string rawArtUrl: {
        if (activePlayer) {
            const u = MprisController.rawArtUrlFor(activePlayer);
            if (u !== "") return u;
            if (activePlayer === MprisController.activePlayer && MprisController.artUrl) {
                return String(MprisController.artUrl).trim();
            }
        }
        return "";
    }
    readonly property string effectiveArtUrl: CoverArt.source(rawArtUrl)

    // Broadcast current album art to whole shell Theme
    onEffectiveArtUrlChanged: {
        if (effectiveIsPlaying && effectiveArtUrl !== "") {
            Theme.currentArtSource = effectiveArtUrl;
        }
    }
    onEffectiveIsPlayingChanged: {
        if (effectiveIsPlaying && effectiveArtUrl !== "") {
            Theme.currentArtSource = effectiveArtUrl;
        } else if (!effectiveIsPlaying) {
            Theme.currentArtSource = "";
        }
    }

    // Dynamic Artwork Tinting
    ColorQuantizer {
        id: tintQuantizer
        source: (musicModule.effectiveArtUrl && !musicModule.effectiveArtUrl.startsWith("http")) ? musicModule.effectiveArtUrl : ""
        depth: 3
        rescaleSize: 48
        onColorsChanged: {
            if (colors && colors.length > 0) {
                let best = null;
                let bestScore = -1;
                for (let i = 0; i < colors.length; i++) {
                    const c = colors[i];
                    const score = Math.max(0, c.hslSaturation) * (1 - Math.abs(c.hslLightness - 0.5));
                    if (score > bestScore) { bestScore = score; best = c; }
                }
                if (best && best.hslSaturation >= 0.14 && best.hslHue >= 0) {
                    const extracted = Qt.hsla(best.hslHue, Math.max(0.5, best.hslSaturation),
                        Math.max(0.64, Math.min(0.76, best.hslLightness + 0.22)), 1);
                    Theme.setMediaAccent(extracted.toString());
                }
            }
        }
    }

    readonly property color artTint: (typeof Theme !== "undefined" && Theme.accent) ? Theme.accent : "#a8c7fa"
    readonly property color onArtTint: (artTint.r * 0.2126 + artTint.g * 0.7152 + artTint.b * 0.0722) > 0.52 ? "#101014" : "#ffffff"
    readonly property color tileSurface: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color dropdownSurface: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surface, 0.25)

    // ========================================================
    // 3. TRACK METADATA & SMOOTH POSITION INTERPOLATION
    // ========================================================
    readonly property bool hasPlayer: activePlayer !== null
    readonly property bool effectiveIsPlaying: activePlayer ? (activePlayer.playbackState === MprisPlaybackState.Playing || activePlayer.isPlaying) : false
    readonly property string effectiveTitle: activePlayer?.trackTitle ? activePlayer.trackTitle.trim() : (hasPlayer ? (activePlayer.identity || "Media Player") : "No Media Playing")
    readonly property string effectiveArtist: {
        if (!activePlayer) return "Start playback in Spotify, Zen or media player";
        if (Array.isArray(activePlayer.trackArtists) && activePlayer.trackArtists.length > 0) return activePlayer.trackArtists.join(", ").trim();
        if (typeof activePlayer.trackArtists === "string" && activePlayer.trackArtists.trim() !== "") return activePlayer.trackArtists.trim();
        if (typeof activePlayer.trackArtist === "string" && activePlayer.trackArtist.trim() !== "") return activePlayer.trackArtist.trim();
        return activePlayer.identity || "Unknown Artist";
    }
    readonly property string effectiveSource: activePlayer ? (activePlayer.identity || activePlayer.desktopEntry || "Media Player") : ""
    property var knownLengths: ({})
    readonly property string trackKey: activePlayer ? (String(activePlayer.metadata?.["mpris:trackid"] ?? "") + "|" + String(activePlayer.trackTitle ?? "")) : ""
    function rememberLength() {
        if (!activePlayer || !activePlayer.lengthSupported || Number(activePlayer.length) <= 0) return;
        const next = Object.assign({}, knownLengths);
        next[activePlayer.dbusName] = { key: trackKey, length: Number(activePlayer.length) };
        knownLengths = next;
    }
    readonly property real effectiveLength: {
        if (!activePlayer) return 0;
        if (activePlayer.lengthSupported && Number(activePlayer.length) > 0) return Number(activePlayer.length);
        const known = knownLengths[activePlayer.dbusName];
        return known && known.key === trackKey ? known.length : 0;
    }
    onTrackKeyChanged: rememberLength()
    Connections {
        target: musicModule.activePlayer
        function onLengthChanged() { musicModule.rememberLength(); }
        function onLengthSupportedChanged() { musicModule.rememberLength(); }
    }

    readonly property real posSec: activePlayer ? (activePlayer.position ?? 0) : 0
    property real livePosSec: posSec
    property real posBase: posSec
    property double posTimestamp: Date.now()
    property bool showRemaining: false

    onPosSecChanged: {
        if (!timelineScrubber.isDragging) {
            posBase = posSec;
            posTimestamp = Date.now();
            livePosSec = posSec;
        }
    }

    onActivePlayerChanged: {
        rememberLength();
        posBase = posSec;
        posTimestamp = Date.now();
        livePosSec = posSec;
    }

    Timer {
        interval: 1000
        running: musicModule.visible && musicModule.effectiveIsPlaying
        repeat: true
        onTriggered: {
            if (activePlayer && typeof activePlayer.positionChanged === "function") {
                activePlayer.positionChanged();
            }
        }
    }

    Timer {
        interval: 3000
        running: root.activeMode === "music" && musicModule.effectiveIsPlaying && !!musicModule.activePlayer
        repeat: true
        onTriggered: {
            if (!positionProbe.running && musicModule.activePlayer) {
                positionProbe.player = musicModule.activePlayer;
                positionProbe.running = true;
            }
        }
    }
    Process {
        id: positionProbe
        property var player: null
        command: ["busctl", "--user", "get-property", player?.dbusName ?? "", "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", "Position"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = /^x\s+(-?\d+)/.exec(text.trim());
                if (!match || positionProbe.player !== musicModule.activePlayer || timelineScrubber.isDragging) return;
                const actual = Number(match[1]) / 1000000;
                if (actual === 0 && musicModule.effectivePosition > 2) return;
                if (Math.abs(actual - musicModule.effectivePosition) > 1.5) {
                    musicModule.posBase = actual;
                    musicModule.posTimestamp = Date.now();
                    musicModule.livePosSec = actual;
                }
            }
        }
    }

    FrameAnimation {
        running: musicModule.visible && musicModule.effectiveIsPlaying && !timelineScrubber.isDragging
        onTriggered: {
            if (effectiveLength > 0) {
                musicModule.livePosSec = Math.min(effectiveLength, posBase + (Date.now() - posTimestamp) / 1000);
            } else {
                musicModule.livePosSec = posBase + (Date.now() - posTimestamp) / 1000;
            }
        }
    }

    readonly property real effectivePosition: Math.max(0, Math.min(effectiveLength > 0 ? effectiveLength : 86400, livePosSec))

    function fmt(sec) {
        const s = Math.max(0, Math.floor(sec || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + (r < 10 ? "0" : "") + r;
    }

    function togglePlaying() {
        if (activePlayer && activePlayer.canTogglePlaying) {
            activePlayer.togglePlaying();
            return;
        }
        const pName = (activePlayer?.identity || activePlayer?.desktopEntry || "").toLowerCase();
        if (pName && !pName.includes("player")) {
            Quickshell.execDetached(["playerctl", "-p", pName, "play-pause"]);
        } else {
            Quickshell.execDetached(["playerctl", "play-pause"]);
        }
    }

    function previous() {
        if (activePlayer && activePlayer.canGoPrevious) {
            activePlayer.previous();
            return;
        }
        const pName = (activePlayer?.identity || activePlayer?.desktopEntry || "").toLowerCase();
        if (pName && !pName.includes("player")) {
            Quickshell.execDetached(["playerctl", "-p", pName, "previous"]);
        } else {
            Quickshell.execDetached(["playerctl", "previous"]);
        }
    }

    function next() {
        if (activePlayer && activePlayer.canGoNext) {
            activePlayer.next();
            return;
        }
        const pName = (activePlayer?.identity || activePlayer?.desktopEntry || "").toLowerCase();
        if (pName && !pName.includes("player")) {
            Quickshell.execDetached(["playerctl", "-p", pName, "next"]);
        } else {
            Quickshell.execDetached(["playerctl", "next"]);
        }
    }

    function seek(seconds) {
        const s = Math.max(0, Math.min(effectiveLength > 0 ? effectiveLength : 86400, seconds));
        posBase = s;
        posTimestamp = Date.now();
        livePosSec = s;
        if (activePlayer && activePlayer.canSeek) {
            try { activePlayer.position = s; return; } catch(e) {}
        }
    }

    // ========================================================
    // 4. VOLUME & OUTPUT SINK MANAGEMENT
    // ========================================================
    readonly property real playerVolume: (activePlayer && activePlayer.volumeSupported) ? (activePlayer.volume ?? 1.0) : 1.0
    property real unmuteVolume: 0.5

    function nudgeVolume(delta) {
        if (activePlayer && activePlayer.volumeSupported) {
            activePlayer.volume = Math.max(0, Math.min(1.0, playerVolume + delta));
        } else {
            Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (delta > 0 ? "5%+" : "5%-")]);
        }
    }

    function toggleMute() {
        if (activePlayer && activePlayer.volumeSupported) {
            if (playerVolume > 0.01) {
                unmuteVolume = playerVolume;
                activePlayer.volume = 0;
            } else {
                activePlayer.volume = unmuteVolume > 0.05 ? unmuteVolume : 0.5;
            }
        } else {
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
        }
    }

    function getVolumeGlyph(vol) {
        if (vol <= 0.01) return "volume_off";
        if (vol < 0.5) return "volume_down";
        return "volume_up";
    }

    property var audioSinks: []
    property string currentSinkName: ""

    readonly property var cleanAudioSinks: {
        return (musicModule.audioSinks || []).filter(function(s) {
            var text = ((s.desc || "") + " " + (s.name || "")).toLowerCase();
            return !text.includes("hdmi") && !text.includes("displayport");
        });
    }

    Process {
        id: fetchSinksProcess
        running: false
        command: ["python3", Qt.resolvedUrl("../scripts/audio_devices.py").toString().replace("file://", "")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(this.text.trim());
                    musicModule.audioSinks = data.sinks || [];
                    for (var i = 0; i < musicModule.audioSinks.length; i++) {
                        if (musicModule.audioSinks[i].isDefault) {
                            musicModule.currentSinkName = musicModule.audioSinks[i].name;
                            break;
                        }
                    }
                } catch(e) {}
            }
        }
    }

    Timer {
        id: fetchSinksTimer
        interval: 1200
        repeat: true
        running: musicModule.visible
        triggeredOnStart: true
        onTriggered: {
            if (!fetchSinksProcess.running) fetchSinksProcess.running = true;
        }
    }

    function switchSink(sinkId) {
        musicModule.currentSinkName = String(sinkId);
        Quickshell.execDetached(["wpctl", "set-default", String(sinkId)]);
        if (!fetchSinksProcess.running) fetchSinksProcess.running = true;
    }

    function cleanDeviceName(name, desc) {
        var d = (desc && desc.length > 0) ? desc : (name || "Device");
        d = d.replace(/^Raptor Lake-P\/U\/H cAVS\s*/i, "");
        d = d.replace(/^Alder Lake PCH-P High Definition Audio Controller\s*/i, "");
        d = d.replace(/\s*Output\s*\(Stereo\)/i, "");
        return d.trim() || desc || name;
    }

    function getSinkIcon(name, desc) {
        var n = ((name || "") + " " + (desc || "")).toLowerCase();
        if (n.includes("bluez") || n.includes("buds") || n.includes("headset") || n.includes("headphone") || n.includes("ear") || n.includes("wh-") || n.includes("airpod")) return "headphones";
        return "speaker";
    }

    // PIPEWIRE APP AUDIO STREAMS
    readonly property var streams: {
        if (typeof Pipewire === "undefined" || !Pipewire.nodes) return [];
        const groups = [];
        const nodes = Pipewire.nodes.values.filter(n => n && n.isSink && n.audio && n.isStream);
        for (let i = 0; i < nodes.length; i++) {
            const node = nodes[i];
            const name = (node.properties?.["application.name"] || node.description || node.name || "App");
            const group = groups.find(g => g.name === name);
            if (group) {
                group.nodes.push(node);
            } else {
                groups.push({ name: name, nodes: [node] });
            }
        }
        return groups;
    }

    readonly property var displayStreams: streams.slice(0, 2)

    function streamIconName(node) {
        if (!node) return "audio-x-generic";
        const props = node.properties ?? {};
        const appName = String(props["application.name"] || node.description || node.name || "").toLowerCase();
        const binary = String(props["application.process.binary"] || "").toLowerCase();
        const iconHint = String(props["application.icon-name"] || props["application.id"] || "").toLowerCase();
        const combined = `${appName} ${binary} ${iconHint}`;

        if (combined.includes("brave")) return "brave-desktop";
        if (combined.includes("spotify")) return "spotify";
        if (combined.includes("zen")) return "zen-browser";
        if (combined.includes("firefox")) return "firefox";
        if (combined.includes("chrome")) return "google-chrome";
        if (combined.includes("chromium")) return "chromium";
        if (combined.includes("mpv")) return "mpv";
        if (combined.includes("vlc")) return "vlc";
        if (combined.includes("discord") || combined.includes("vesktop")) return "discord";

        for (const hint of [props["application.icon-name"], props["application.id"], appName]) {
            if (!hint) continue;
            const p = Quickshell.iconPath(hint, "");
            if (p && p.length > 0) return hint;
        }
        return "audio-x-generic";
    }

    function setAppVolume(appLevel, vol) {
        var clamped = Math.max(0, Math.min(1.0, vol));
        var nodes = appLevel?.nodes || [];
        for (var i = 0; i < nodes.length; i++) {
            var node = nodes[i];
            if (node?.audio) {
                node.audio.volume = clamped;
                if (clamped > 0.01 && node.audio.muted) node.audio.muted = false;
            }
            var nId = Number(node?.id ?? 0);
            if (nId > 0) {
                Quickshell.execDetached(["wpctl", "set-volume", String(nId), clamped.toFixed(2)]);
                if (clamped > 0.01) Quickshell.execDetached(["wpctl", "set-mute", String(nId), "0"]);
            }
        }
    }

    function toggleAppMute(appLevel) {
        var willMute = !appLevel.isMuted;
        var nodes = appLevel?.nodes || [];
        for (var i = 0; i < nodes.length; i++) {
            var node = nodes[i];
            if (node?.audio) node.audio.muted = willMute;
            var nId = Number(node?.id ?? 0);
            if (nId > 0) Quickshell.execDetached(["wpctl", "set-mute", String(nId), willMute ? "1" : "0"]);
        }
    }

    // ========================================================
    // 5. DYNAMIC SNUG HEIGHT CALCULATION
    // ========================================================
    readonly property real calculatedHeight: {
        let h = 14 + 82 + 12; // top pad (14) + header art/info (82) + spacing (12)
        if (effectiveLength > 0 || hasPlayer) {
            h += 24 + 4 + 16 + 12; // wavy scrubber (24) + spacing (4) + time row (16) + spacing (12)
        }
        if (hasPlayer) h += 24 + 12;
        h += 44; // transport controls row (44)
        if (cleanAudioSinks.length > 0) {
            h += 12 + 1 + 8 + 30; // spacing + divider + spacing + output chips row
        }
        if (displayStreams.length > 0) {
            h += 12 + 1 + 8 + 14 + 6 + (displayStreams.length * 36); // spacing + divider + spacing + label + spacing + streams
        }
        h += 14; // bottom padding (14)
        if (musicModule.playerDropdownOpen && musicModule.realPlayers.length > 0) {
            const minDropdownH = 54 + Math.min(4, musicModule.realPlayers.length) * 52 + 14;
            h = Math.max(h, minDropdownH);
        }
        return Math.round(h);
    }

    // ========================================================
    // 6. VISUAL CARD STRUCTURE & MATUSHELL ZENITH STYLING
    // ========================================================

    // Subtle blurred artwork backdrop
    IrisMediaBackdrop {
        anchors.fill: parent
        source: musicModule.effectiveArtUrl
        radius: 22
        strength: 0.42
        visible: musicModule.effectiveArtUrl !== ""
    }

    // Obsidian tonal container plate
    Rectangle {
        anchors.fill: parent
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: 22
        bottomRightRadius: 22
        color: musicModule.effectiveArtUrl !== ""
            ? Matus.Theming.withAlpha(Matus.Theming.surface, 0.88)
            : Matus.Theming.surface
        border.width: 0
        border.color: "transparent"
    }

    // Mouse area over container to allow volume adjustment via wheel
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => {
            musicModule.nudgeVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
        }
    }

    // Main Content Column
    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 14
        spacing: 12

        // ----------------------------------------------------
        // ROW 1: ALBUM ART & TRACK HEADER
        // ----------------------------------------------------
        Row {
            width: parent.width
            spacing: 14

            // Rounded Album Art with hover actions
            Rectangle {
                id: artBox
                width: 82
                height: 82
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.06)
                clip: true

                Image {
                    id: coverImage
                    anchors.fill: parent
                    source: musicModule.effectiveArtUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                    smooth: true
                    cache: false
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: coverImage.status !== Image.Ready
                    text: "music_note"
                    iconSize: 36
                    fill: 1
                    color: musicModule.artTint
                }

                // Dark tactile hover overlay
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "black"
                    opacity: artMouse.containsMouse ? 0.42 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: (activePlayer && activePlayer.canRaise) ? "open_in_new" : (musicModule.effectiveIsPlaying ? "pause" : "play_arrow")
                    iconSize: 26
                    fill: 1
                    color: "#ffffff"
                    opacity: artMouse.containsMouse ? 1.0 : 0.0
                    scale: artMouse.containsMouse ? 1.0 : 0.7
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
                }

                MouseArea {
                    id: artMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: musicModule.raisePlayer()
                    onWheel: (wheel) => {
                        musicModule.nudgeVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                    }
                }
            }

            // Track Information + Top-Right Focused App Dropdown Switcher
            Column {
                width: parent.width - 82 - 14
                spacing: 4

                // Top Row: Track Title on left + Player Switch Dropdown on TOP-RIGHT
                RowLayout {
                    width: parent.width
                    spacing: 10

                    MediaLabel {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: musicModule.effectiveTitle
                        color: Theme.text
                        font.pixelSize: 15
                        weightAxis: 500
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    // Top-Right Player / Focused App Switch Dropdown Pill
                    Rectangle {
                        id: sourceDropdownBtn
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: Math.min(200, sourceBtnRow.implicitWidth + 20)
                        readonly property bool canSwitch: musicModule.realPlayers.length > 1
                        readonly property bool interactive: canSwitch || musicModule.hasPlayer
                        topLeftRadius: musicModule.playerDropdownOpen ? 10 : 14
                        topRightRadius: musicModule.playerDropdownOpen ? 10 : 14
                        bottomLeftRadius: musicModule.playerDropdownOpen ? 10 : 14
                        bottomRightRadius: musicModule.playerDropdownOpen ? 10 : 14
                        color: musicModule.playerDropdownOpen
                            ? Qt.alpha(musicModule.artTint, 0.20)
                            : (sourceMouse.containsMouse ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.text, 0.07))
                        scale: sourceMouse.pressed ? 0.985 : (sourceMouse.containsMouse ? 1.01 : 1.0)

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                        Matus.MatusRipple {
                            id: sourceRipple
                            anchors.fill: parent
                            topLeftRadius: sourceDropdownBtn.topLeftRadius
                            topRightRadius: sourceDropdownBtn.topRightRadius
                            bottomLeftRadius: sourceDropdownBtn.bottomLeftRadius
                            bottomRightRadius: sourceDropdownBtn.bottomRightRadius
                            rippleColor: musicModule.artTint
                        }

                        Row {
                            id: sourceBtnRow
                            anchors.centerIn: parent
                            spacing: 4
                            z: 2

                            MediaLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: musicModule.effectiveSource !== "" ? musicModule.effectiveSource : "No player"
                                color: Theme.text
                                font.pixelSize: 11
                                weightAxis: 460
                                width: Math.min(implicitWidth, 130)
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: musicModule.realPlayers.length > 0
                                text: "expand_more"
                                iconSize: 15
                                color: musicModule.playerDropdownOpen ? musicModule.artTint : Theme.subtext
                                rotation: musicModule.playerDropdownOpen ? 180 : 0
                                Behavior on rotation { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            }
                        }

                        MouseArea {
                            id: sourceMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: sourceDropdownBtn.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onPressed: (mouse) => sourceRipple.triggerRipple(mouse.x, mouse.y)
                            onClicked: {
                                if (musicModule.realPlayers.length > 0) {
                                    musicModule.playerDropdownOpen = !musicModule.playerDropdownOpen;
                                }
                            }
                        }
                    }
                }

                // Artist / Album Subtitle
                MediaLabel {
                    width: parent.width
                    text: musicModule.effectiveArtist
                    visible: text.length > 0
                    color: Qt.alpha(Theme.text, 0.68)
                    font.pixelSize: 13
                    weightAxis: 420
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    lineHeight: 1.15
                }
            }
        }

        // Lucid's audio spectrum, above the seek wave.
        Item {
            width: parent.width
            height: 24
            visible: musicModule.hasPlayer

            Row {
                anchors.centerIn: parent
                spacing: (parent.width - 40 * 5) / 39

                Repeater {
                    model: 40
                    Rectangle {
                        required property int index
                        readonly property real level: Math.max(0, Math.min(1, (musicSpectrum.points[index] || 0) / Math.max(20, musicSpectrum.normalizationCeiling)))
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5
                        height: Math.max(width, level * 24)
                        radius: width / 2
                        color: musicModule.artTint
                        opacity: 0.3 + 0.7 * Math.min(1, level * 2)
                        Behavior on height { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // ----------------------------------------------------
        // ROW 2: TIMELINE & LUCID WAVY PROGRESS SCRUBBER
        // ----------------------------------------------------
        Column {
            width: parent.width
            spacing: 4
            visible: musicModule.hasPlayer

            // Lucid Expressive Wavy Progress Scrubber with Variable Height Waviness
            IrisScrubber {
                id: timelineScrubber
                width: parent.width
                height: 24
                seekable: musicModule.hasPlayer && musicModule.activePlayer.canSeek && musicModule.effectiveLength > 0
                value: musicModule.effectiveLength > 0 ? Math.max(0, Math.min(1, musicModule.effectivePosition / musicModule.effectiveLength)) : 0
                fillColor: musicModule.artTint
                trackColor: Qt.rgba(1, 1, 1, 0.14)
                wavy: true
                isPlaying: musicModule.effectiveIsPlaying
                knob: false
                onSeekRequested: (next) => musicModule.seek(next * musicModule.effectiveLength)
                onMoved: (next) => { musicModule.livePosSec = next * musicModule.effectiveLength; }
            }

            // Elapsed time & Remaining / Total time
            Item {
                width: parent.width
                height: 16

                MediaLabel {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: musicModule.fmt(musicModule.effectivePosition)
                    color: Qt.alpha(Theme.text, 0.65)
                    font.pixelSize: 11
                    weightAxis: 450
                    tabular: true
                }

                MediaLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: musicModule.effectiveLength > 0
                        ? (musicModule.showRemaining ? ("-" + musicModule.fmt(Math.max(0, musicModule.effectiveLength - musicModule.effectivePosition))) : musicModule.fmt(musicModule.effectiveLength))
                        : "Live"
                    color: timeMouse.containsMouse ? Theme.text : Qt.alpha(Theme.text, 0.65)
                    font.pixelSize: 11
                    weightAxis: 450
                    tabular: true

                    MouseArea {
                        id: timeMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: musicModule.showRemaining = !musicModule.showRemaining
                    }
                }
            }
        }

        // ----------------------------------------------------
        // ROW 3: ZENITH + MATUSHELL TRANSPORT CONTROLS
        // ----------------------------------------------------
        Item {
            width: parent.width
            height: 44

            // Volume Mute/Level Pill (Left)
            Rectangle {
                id: volPill
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                width: volRow.implicitWidth + 18
                readonly property real targetRad: volMouse.pressed ? 10 : 16
                topLeftRadius: targetRad
                topRightRadius: targetRad
                bottomLeftRadius: targetRad
                bottomRightRadius: targetRad
                color: volMouse.containsMouse ? Qt.alpha(Theme.text, 0.12) : musicModule.tileSurface
                scale: volMouse.pressed ? 0.985 : (volMouse.containsMouse ? 1.01 : 1.0)

                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                Matus.MatusRipple {
                    id: volRipple
                    anchors.fill: parent
                    cornerRadius: volPill.topLeftRadius
                    rippleColor: musicModule.artTint
                }

                Row {
                    id: volRow
                    anchors.centerIn: parent
                    spacing: 5
                    z: 2

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: musicModule.getVolumeGlyph(musicModule.playerVolume)
                        iconSize: 16
                        fill: 1
                        color: musicModule.playerVolume <= 0.01 ? Qt.alpha(Theme.text, 0.40) : musicModule.artTint
                    }

                    MediaLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(musicModule.playerVolume * 100) + "%"
                        font.pixelSize: 11
                        weightAxis: 450
                        tabular: true
                        color: Theme.text
                    }
                }

                MouseArea {
                    id: volMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (mouse) => volRipple.triggerRipple(mouse.x, mouse.y)
                    onClicked: musicModule.toggleMute()
                    onWheel: (wheel) => {
                        musicModule.nudgeVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                    }
                }
            }

            // Centered Transport Row (MatusIconButton Cookie9Sided leaps + Expressive Play Pill)
            Row {
                anchors.centerIn: parent
                spacing: 10

                Matus.MatusIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool isShuffle: activePlayer ? (activePlayer.shuffle ?? false) : false
                    readonly property bool canShuffle: activePlayer ? (activePlayer.shuffleSupported ?? false) : false
                    visible: canShuffle
                    buttonSize: 34
                    iconSize: 18
                    iconName: "shuffle"
                    iconFill: isShuffle ? 1 : 0
                    active: isShuffle
                    flat: !isShuffle && !hovered
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: isShuffle ? musicModule.artTint : "transparent"
                    hoverColor: isShuffle ? musicModule.artTint : Qt.alpha(Theme.text, 0.12)
                    iconColor: isShuffle ? musicModule.onArtTint : Qt.alpha(Theme.text, 0.72)
                    hoverIconColor: isShuffle ? musicModule.onArtTint : Theme.text
                    rippleColor: isShuffle ? musicModule.onArtTint : musicModule.artTint
                    onClicked: {
                        if (activePlayer) activePlayer.shuffle = !activePlayer.shuffle;
                    }
                }

                Matus.MatusIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: 36
                    iconSize: 20
                    iconName: "skip_previous"
                    iconFill: 1
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: musicModule.tileSurface
                    hoverColor: Qt.alpha(musicModule.artTint, 0.22)
                    iconColor: Theme.text
                    hoverIconColor: Theme.text
                    rippleColor: musicModule.artTint
                    clickable: musicModule.hasPlayer
                    onClicked: musicModule.previous()
                }

                // Tactile Play/Pause Pill (pill -> squircle morph + reduced jump + GLSL ripple)
                Rectangle {
                    id: playPill
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    height: 40
                    readonly property real targetRad: playMouse.pressed ? 11 : (musicModule.effectiveIsPlaying ? 15 : 20)
                    topLeftRadius: targetRad
                    topRightRadius: targetRad
                    bottomLeftRadius: targetRad
                    bottomRightRadius: targetRad
                    color: musicModule.artTint
                    opacity: musicModule.hasPlayer ? 1.0 : 0.4
                    scale: playMouse.pressed ? 0.98 : (playMouse.containsMouse ? 1.015 : 1.0)

                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                    Matus.MatusRipple {
                        id: playRipple
                        anchors.fill: parent
                        topLeftRadius: playPill.topLeftRadius
                        topRightRadius: playPill.topRightRadius
                        bottomLeftRadius: playPill.bottomLeftRadius
                        bottomRightRadius: playPill.bottomRightRadius
                        rippleColor: musicModule.onArtTint
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: musicModule.effectiveIsPlaying ? "pause" : "play_arrow"
                        iconSize: 24
                        fill: 1
                        color: musicModule.onArtTint
                        z: 2
                    }

                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: musicModule.hasPlayer
                        onPressed: (mouse) => playRipple.triggerRipple(mouse.x, mouse.y)
                        onClicked: musicModule.togglePlaying()
                    }
                }

                Matus.MatusIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: 36
                    iconSize: 20
                    iconName: "skip_next"
                    iconFill: 1
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: musicModule.tileSurface
                    hoverColor: Qt.alpha(musicModule.artTint, 0.22)
                    iconColor: Theme.text
                    hoverIconColor: Theme.text
                    rippleColor: musicModule.artTint
                    clickable: musicModule.hasPlayer
                    onClicked: musicModule.next()
                }

                Matus.MatusIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool canLoop: activePlayer ? (activePlayer.loopSupported ?? false) : false
                    readonly property int loopState: activePlayer ? (activePlayer.loopState ?? 0) : 0
                    readonly property bool isLooping: loopState !== MprisLoopState.None
                    visible: canLoop
                    buttonSize: 34
                    iconSize: 18
                    iconName: (loopState === MprisLoopState.Track) ? "repeat_one" : "repeat"
                    iconFill: isLooping ? 1 : 0
                    active: isLooping
                    flat: !isLooping && !hovered
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: isLooping ? musicModule.artTint : "transparent"
                    hoverColor: isLooping ? musicModule.artTint : Qt.alpha(Theme.text, 0.12)
                    iconColor: isLooping ? musicModule.onArtTint : Qt.alpha(Theme.text, 0.72)
                    hoverIconColor: isLooping ? musicModule.onArtTint : Theme.text
                    rippleColor: isLooping ? musicModule.onArtTint : musicModule.artTint
                    onClicked: musicModule.cycleLoop()
                }
            }

            // Open Player App Button (Right, MatusExpressiveButton)
            MatusCtrl.MatusExpressiveButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: activePlayer && activePlayer.canRaise
                buttonHeight: 32
                height: 32
                fixedRounding: true
                fixedRadius: 16
                horizontalPadding: 12
                fontSize: 11
                fontWeightAxis: 450
                iconSize: 15
                iconName: "open_in_new"
                text: "Open"
                onClicked: musicModule.raisePlayer()
            }
        }

        // ----------------------------------------------------
        // ROW 4: AUDIO OUTPUT SINKS (Zenith + MatusExpressiveButton pills)
        // ----------------------------------------------------
        Column {
            width: parent.width
            visible: musicModule.cleanAudioSinks.length > 0
            spacing: 8

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.alpha(Theme.text, 0.08)
            }

            RowLayout {
                width: parent.width
                spacing: 8

                MediaLabel {
                    Layout.alignment: Qt.AlignVCenter
                    text: "Output"
                    font.pixelSize: 11
                    weightAxis: 450
                    color: Theme.subtext
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: musicModule.cleanAudioSinks

                        MatusCtrl.MatusExpressiveButton {
                            required property var modelData
                            readonly property bool isSelected: (modelData.isDefault || String(modelData.name) === String(musicModule.currentSinkName))
                            buttonHeight: 30
                            height: 30
                            squareRadius: 12
                            pressedRadius: 9
                            horizontalPadding: 11
                            fontSize: 11
                            fontWeightAxis: isSelected ? 480 : 440
                            iconSize: 15
                            iconName: musicModule.getSinkIcon(modelData.name, modelData.desc)
                            text: musicModule.cleanDeviceName(modelData.name, modelData.desc)
                            active: isSelected
                            accentColor: musicModule.artTint
                            onAccentColor: musicModule.onArtTint
                            onClicked: musicModule.switchSink(modelData.name)
                        }
                    }
                }
            }
        }

        // ----------------------------------------------------
        // ROW 5: PIPEWIRE APP AUDIO STREAM SLIDERS
        // ----------------------------------------------------
        Column {
            width: parent.width
            visible: musicModule.displayStreams.length > 0
            spacing: 8

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.alpha(Theme.text, 0.08)
            }

            MediaLabel {
                text: "App streams"
                font.pixelSize: 11
                weightAxis: 450
                color: Theme.subtext
            }

            Repeater {
                model: musicModule.displayStreams

                Row {
                    id: appLevel
                    required property var modelData
                    readonly property var nodes: Array.from(appLevel.modelData?.nodes ?? [])

                    PwObjectTracker {
                        objects: appLevel.nodes
                    }

                    readonly property bool isMuted: {
                        if (!appLevel.nodes || appLevel.nodes.length === 0) return false;
                        for (var i = 0; i < appLevel.nodes.length; i++) {
                            if (appLevel.nodes[i]?.audio?.muted) return true;
                        }
                        return false;
                    }

                    readonly property real streamVolume: {
                        if (!appLevel.nodes || appLevel.nodes.length === 0) return 1.0;
                        var maxV = 0;
                        var found = false;
                        for (var i = 0; i < appLevel.nodes.length; i++) {
                            var v = appLevel.nodes[i]?.audio?.volume;
                            if (typeof v === "number" && !isNaN(v)) {
                                found = true;
                                if (v > maxV) maxV = v;
                            }
                        }
                        return found ? Math.max(0, Math.min(1.0, maxV)) : 1.0;
                    }

                    width: parent.width
                    spacing: 10

                    IrisIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        height: 20
                        icon: {
                            const iconName = musicModule.streamIconName(appLevel.nodes[0]);
                            const p = Quickshell.iconPath(iconName, "") || Quickshell.iconPath("audio-x-generic", "");
                            return p ? ("file://" + p) : "graphic_eq";
                        }
                        iconSize: 16
                        fill: 1
                        fallbackSymbol: "graphic_eq"
                        color: Qt.rgba(1, 1, 1, appLevel.isMuted ? 0.35 : 0.70)
                        opacity: appLevel.isMuted ? 0.45 : 1.0
                    }

                    Text {
                        renderType: Text.NativeRendering
                        font.hintingPreference: Font.PreferVerticalHinting
                        anchors.verticalCenter: parent.verticalCenter
                        width: 90
                        text: appLevel.nodes.length > 1 ? appLevel.modelData.name + " · " + appLevel.nodes.length : appLevel.modelData.name
                        color: appLevel.isMuted ? Qt.rgba(1, 1, 1, 0.45) : "#f5f5f7"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    IrisScrubber {
                        id: appScrubber
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(80, appLevel.width - 20 - 90 - 28 - 30)
                        seekable: true
                        wavy: false
                        fillColor: appLevel.isMuted ? Qt.rgba(1, 1, 1, 0.35) : musicModule.artTint
                        value: appLevel.streamVolume
                        onMoved: (next) => {
                            musicModule.isDraggingAnyStream = true;
                            musicModule.setAppVolume(appLevel, next);
                        }
                        onSeekRequested: (next) => {
                            musicModule.isDraggingAnyStream = false;
                            musicModule.setAppVolume(appLevel, next);
                        }
                    }

                    Matus.MatusIconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        buttonSize: 28
                        iconSize: 15
                        iconName: appLevel.isMuted ? "volume_off" : "volume_up"
                        iconFill: 1
                        active: appLevel.isMuted
                        flat: !appLevel.isMuted
                        restShape: Matus.MaterialShape.Shape.Circle
                        morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                        engage: Matus.MatusIconButton.Engage.Morph
                        bgColor: appLevel.isMuted ? Qt.alpha(Theme.error, 0.20) : "transparent"
                        hoverColor: Qt.alpha(Theme.text, 0.12)
                        iconColor: appLevel.isMuted ? Theme.error : Theme.text
                        hoverIconColor: appLevel.isMuted ? Theme.error : Theme.text
                        rippleColor: appLevel.isMuted ? Theme.error : musicModule.artTint
                        onClicked: musicModule.toggleAppMute(appLevel)
                    }
                }
            }
        }
    }

    // ----------------------------------------------------
    // TOP-RIGHT PLAYER / FOCUSED APP DROPDOWN OVERLAY
    // ----------------------------------------------------
    MouseArea {
        anchors.fill: parent
        z: 40
        visible: musicModule.playerDropdownOpen
        onClicked: musicModule.playerDropdownOpen = false
    }

    Rectangle {
        id: playerDropdown
        z: 50
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 46
        anchors.rightMargin: 14
        width: 268
        height: visible ? (dropdownCol.implicitHeight + 12) : 0
        visible: musicModule.playerDropdownOpen && musicModule.realPlayers.length > 0
        radius: 16
        color: musicModule.dropdownSurface
        clip: true

        Column {
            id: dropdownCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 4

            Repeater {
                model: musicModule.realPlayers

                delegate: Rectangle {
                    id: dropItem
                    required property var modelData
                    readonly property bool isCurrent: modelData && musicModule.activePlayer && modelData.dbusName === musicModule.activePlayer.dbusName
                    readonly property bool isPlaying: Boolean(modelData && (modelData.playbackState === MprisPlaybackState.Playing || modelData.isPlaying))

                    width: dropdownCol.width
                    height: 48
                    radius: isCurrent ? 12 : 14
                    color: isCurrent
                        ? Qt.alpha(musicModule.artTint, 0.18)
                        : (dropMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : Qt.alpha(Theme.text, 0.035))

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Matus.MatusRipple {
                        id: dropRipple
                        anchors.fill: parent
                        cornerRadius: dropItem.radius
                        rippleColor: musicModule.artTint
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 10
                        spacing: 10
                        z: 2

                        // Circular Artwork Badge
                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: 16
                            color: dropItem.isCurrent ? musicModule.artTint : Qt.alpha(Theme.text, 0.08)
                            clip: true

                            IrisArtwork {
                                anchors.fill: parent
                                source: CoverArt.source(MprisController.rawArtUrlFor(dropItem.modelData))
                                circular: true
                                radius: 16
                            }

                            MaterialSymbol {
                                anchors.centerIn: parent
                                visible: CoverArt.source(MprisController.rawArtUrlFor(dropItem.modelData)) === ""
                                text: "music_note"
                                iconSize: 16
                                fill: 1
                                color: dropItem.isCurrent ? musicModule.onArtTint : Theme.subtext
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            MediaLabel {
                                Layout.fillWidth: true
                                text: String(dropItem.modelData?.identity || dropItem.modelData?.desktopEntry || "Player")
                                font.pixelSize: 12
                                weightAxis: dropItem.isCurrent ? 480 : 440
                                color: dropItem.isCurrent ? musicModule.artTint : Theme.text
                                elide: Text.ElideRight
                            }

                            MediaLabel {
                                Layout.fillWidth: true
                                text: String(dropItem.modelData?.trackTitle || "Paused")
                                font.pixelSize: 10
                                weightAxis: 420
                                color: Theme.subtext
                                elide: Text.ElideRight
                            }
                        }

                        MaterialSymbol {
                            visible: dropItem.isCurrent || dropItem.isPlaying
                            text: dropItem.isCurrent ? "check" : "graphic_eq"
                            iconSize: 16
                            fill: 1
                            color: musicModule.artTint
                        }
                    }

                    MouseArea {
                        id: dropMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => dropRipple.triggerRipple(mouse.x, mouse.y)
                        onClicked: {
                            musicModule.pinnedName = dropItem.modelData?.dbusName ?? "";
                            musicModule.playerDropdownOpen = false;
                        }
                    }
                }
            }
        }
    }
}
