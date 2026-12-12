pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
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
    property bool moreOpen: false

    readonly property bool resizingRows: playerDisclosure.resizing || optionsDisclosure.resizing

    component MediaDisclosure: Item {
        id: disclosure
        property bool expanded: false
        readonly property bool resizing: disclosureMotion.running
        default property alias content: disclosureContent.data
        width: parent.width
        height: expanded ? disclosureContent.implicitHeight : 0
        visible: expanded || height > 0
        enabled: expanded
        clip: true
        opacity: Math.min(1, height / Math.max(1, disclosureContent.implicitHeight * 0.7))

        Behavior on height {
            NumberAnimation {
                id: disclosureMotion
                duration: NotchConfig.animFloatingSwitch
                easing.type: Easing.BezierSpline
                easing.bezierCurve: NotchConfig.curveFloating
            }
        }
        Column {
            id: disclosureContent
            width: parent.width
        }
    }

    component MediaLabel: Text {
        property int weightAxis: 440
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": weightAxis })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    // Keep the outgoing layout intact until its fade has finished.
    onVisibleChanged: {
        if (!visible && root.activeMode !== "music") {
            musicModule.playerDropdownOpen = false;
            musicModule.moreOpen = false;
        }
    }

    Keys.onEscapePressed: (event) => {
        if (musicModule.playerDropdownOpen) {
            musicModule.playerDropdownOpen = false;
        } else if (musicModule.moreOpen) {
            musicModule.moreOpen = false;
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
    readonly property bool isDraggingSeek: (typeof timelineScrubber !== "undefined" && timelineScrubber.isDragging) || volumeScrubber.isDragging || isDraggingAnyStream

    function togglePanel(panelName) {
        if (panelName === "players" && realPlayers.length > 0) {
            playerDropdownOpen = !playerDropdownOpen;
        } else if (panelName === "more") {
            moreOpen = !moreOpen;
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

    readonly property var mediaTone: Theme.toneFor("media")
    readonly property color artTint: mediaTone.accent
    readonly property color onArtTint: mediaTone.onAccent
    readonly property color tileSurface: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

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
    readonly property string effectiveAlbum: {
        if (!activePlayer) return "";
        const alb = String(activePlayer.trackAlbum || "").trim();
        if (!alb || alb.toLowerCase() === effectiveTitle.toLowerCase() || alb.toLowerCase() === effectiveArtist.toLowerCase()) return "";
        return alb;
    }
    readonly property string effectivePlayerIcon: {
        if (!activePlayer) return "music_note";
        const id = [activePlayer.desktopEntry || "", activePlayer.identity || ""].join(" ").toLowerCase();
        if (/youtube.?music|youtube_music|ytmusic|ytmdesktop|pear.?desktop/.test(id))
            return "youtube-music";
        if (id.includes("spotify")) return "spotify";
        if (id.includes("firefox")) return "firefox";
        if (id.includes("zen")) return "zen-browser";
        if (id.includes("brave")) return "brave-desktop";
        if (id.includes("chrom")) return "google-chrome";
        if (id.includes("vlc")) return "vlc";
        if (id.includes("mpv")) return "mpv";
        return String(activePlayer.desktopEntry || activePlayer.identity || "") || "music_note";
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
    readonly property real playerVolume: (activePlayer && activePlayer.volumeSupported) ? (activePlayer.volume ?? 1.0) : (Pipewire.defaultAudioSink?.audio?.muted ? 0 : (Pipewire.defaultAudioSink?.audio?.volume ?? 0))
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    function setPlaybackVolume(value: real): void {
        const level = Math.max(0, Math.min(1, value));
        if (activePlayer?.volumeSupported) {
            activePlayer.volume = level;
        } else if (Pipewire.defaultAudioSink?.audio) {
            Pipewire.defaultAudioSink.audio.volume = level;
            if (level > 0) Pipewire.defaultAudioSink.audio.muted = false;
        }
    }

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

        if (/youtube.?music|youtube_music|ytmusic|ytmdesktop|pear.?desktop/.test(combined))
            return "youtube-music";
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
    readonly property real calculatedHeight: Math.round(mainContent.implicitHeight + 32)

    // ========================================================
    // 6. VISUAL CARD STRUCTURE & MATUSHELL ZENITH STYLING
    // ========================================================

    // Obsidian tonal container plate
    Rectangle {
        anchors.fill: parent
        topLeftRadius: Prefs.barAttached ? 0 : 22
        topRightRadius: topLeftRadius
        bottomLeftRadius: 22
        bottomRightRadius: 22
        color: Matus.Theming.surface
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
        id: mainContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 16
        spacing: 12

        RowLayout {
            width: parent.width
            spacing: 12

            Item {
                id: artWrap
                Layout.preferredWidth: 72
                Layout.preferredHeight: 72

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: musicModule.tileSurface
                    layer.enabled: artWrap.visible && width > 1 && height > 1
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: "#000000"
                        shadowOpacity: 0.36
                        shadowBlur: 0.36
                        shadowVerticalOffset: 3
                        autoPaddingEnabled: true
                    }
                }

                ClippingRectangle {
                    id: artBox
                    anchors.fill: parent
                    radius: 14
                    color: musicModule.tileSurface
                    clip: true

                    Image {
                        id: coverImage
                        anchors.fill: parent
                        source: musicModule.effectiveArtUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 192
                        visible: status === Image.Ready
                        smooth: true
                        cache: false
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: coverImage.status !== Image.Ready
                        text: "music_note"
                        iconSize: 34
                        fill: 1
                        color: musicModule.artTint
                    }

                    // Crisp 1px inner specular frame
                    Rectangle {
                        anchors.fill: parent
                        radius: artBox.radius
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.alpha(Theme.text, 0.14)
                    }

                    // Dark tactile hover overlay
                    Rectangle {
                        anchors.fill: parent
                        radius: artBox.radius
                        color: "black"
                        opacity: artMouse.containsMouse ? 0.42 : 0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: (activePlayer && activePlayer.canRaise) ? "open_in_new" : (musicModule.effectiveIsPlaying ? "pause" : "play_arrow")
                        iconSize: 24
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
            }

            Column {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                MediaLabel {
                    width: parent.width
                    text: musicModule.effectiveTitle
                    font.pixelSize: 16
                    weightAxis: 580
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                MediaLabel {
                    width: parent.width
                    text: musicModule.effectiveArtist
                    visible: text.length > 0
                    font.pixelSize: 13
                    weightAxis: 450
                    color: Qt.alpha(Theme.text, 0.78)
                    elide: Text.ElideRight
                }
                MediaLabel {
                    width: parent.width
                    text: musicModule.effectiveAlbum
                    visible: text.length > 0
                    font.pixelSize: 11
                    weightAxis: 420
                    color: Qt.alpha(Theme.text, 0.50)
                    elide: Text.ElideRight
                }
            }

            Matus.MatusIconButton {
                Layout.alignment: Qt.AlignTop
                buttonSize: 32
                iconName: musicModule.moreOpen ? "expand_less" : "more_horiz"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Circle
                Accessible.name: musicModule.moreOpen ? "Hide player options" : "More player options"
                active: musicModule.moreOpen
                bgColor: musicModule.moreOpen ? Qt.alpha(musicModule.artTint, 0.20) : musicModule.tileSurface
                hoverColor: Qt.alpha(musicModule.artTint, 0.24)
                iconColor: musicModule.moreOpen ? musicModule.artTint : Theme.text
                hoverIconColor: musicModule.artTint
                onClicked: {
                    musicModule.playerDropdownOpen = false;
                    musicModule.moreOpen = !musicModule.moreOpen;
                }
            }
        }

        RowLayout {
            width: parent.width
            spacing: 6
            visible: musicModule.hasPlayer
            MediaLabel {
                Layout.minimumWidth: 32
                text: musicModule.fmt(musicModule.effectivePosition)
                tabular: true
                font.pixelSize: 11
                weightAxis: 480
                color: Qt.alpha(Theme.text, 0.76)
            }
            IrisScrubber {
                id: timelineScrubber
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                height: 26
                seekable: musicModule.hasPlayer && musicModule.activePlayer.canSeek && musicModule.effectiveLength > 0
                value: musicModule.effectiveLength > 0 ? Math.max(0, Math.min(1, musicModule.effectivePosition / musicModule.effectiveLength)) : 0
                fillColor: musicModule.artTint
                trackColor: Qt.alpha(Theme.text, 0.16)
                wavy: true
                wavelength: 38
                isPlaying: musicModule.effectiveIsPlaying
                knob: true
                onSeekRequested: (next) => musicModule.seek(next * musicModule.effectiveLength)
                onMoved: (next) => { musicModule.livePosSec = next * musicModule.effectiveLength; }
            }

            Rectangle {
                Layout.preferredWidth: timeLbl.implicitWidth + 8
                Layout.preferredHeight: 20
                radius: 6
                color: timeMouse.containsMouse ? Qt.alpha(Theme.text, 0.10) : "transparent"
                Behavior on color { ColorAnimation { duration: 110 } }

                MediaLabel {
                    id: timeLbl
                    anchors.centerIn: parent
                    text: musicModule.effectiveLength > 0
                        ? (musicModule.showRemaining ? ("-" + musicModule.fmt(Math.max(0, musicModule.effectiveLength - musicModule.effectivePosition))) : musicModule.fmt(musicModule.effectiveLength))
                        : "Live"
                    color: timeMouse.containsMouse ? Theme.text : Qt.alpha(Theme.text, 0.65)
                    font.pixelSize: 11
                    weightAxis: 460
                    tabular: true
                }

                MouseArea {
                    id: timeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: musicModule.showRemaining = !musicModule.showRemaining
                }
            }
        }

        Item {
            width: parent.width
            height: 46
            // Centered Transport Row (MatusIconButton Cookie9Sided leaps + Expressive Play Pill)
            Row {
                id: transport
                anchors.centerIn: parent
                spacing: 8

                Matus.MatusIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool isShuffle: activePlayer ? (activePlayer.shuffle ?? false) : false
                    readonly property bool canShuffle: activePlayer ? (activePlayer.shuffleSupported ?? false) : false
                    enabled: canShuffle
                    opacity: canShuffle ? 1 : 0.32
                    buttonSize: 34
                    iconSize: 18
                    iconName: "shuffle"
                    iconFill: isShuffle ? 1 : 0
                    active: isShuffle
                    flat: !isShuffle && !hovered
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: isShuffle ? Qt.alpha(musicModule.artTint, 0.20) : "transparent"
                    hoverColor: isShuffle ? Qt.alpha(musicModule.artTint, 0.28) : Qt.alpha(Theme.text, 0.12)
                    iconColor: isShuffle ? musicModule.artTint : Qt.alpha(Theme.text, 0.72)
                    hoverIconColor: isShuffle ? musicModule.artTint : Theme.text
                    rippleColor: musicModule.artTint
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

                // Tactile Play/Pause Pill (circle when paused -> expressive squircle when playing)
                Rectangle {
                    id: playPill
                    anchors.verticalCenter: parent.verticalCenter
                    width: musicModule.effectiveIsPlaying ? 52 : 44
                    height: 42
                    readonly property real targetRad: playMouse.pressed ? 10 : (musicModule.effectiveIsPlaying ? 14 : 21)
                    topLeftRadius: targetRad
                    topRightRadius: targetRad
                    bottomLeftRadius: targetRad
                    bottomRightRadius: targetRad
                    color: musicModule.artTint
                    opacity: musicModule.hasPlayer ? 1.0 : 0.4
                    scale: playMouse.pressed ? 0.96 : (playMouse.containsMouse ? 1.02 : 1.0)

                    Behavior on width { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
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
                    enabled: canLoop
                    opacity: canLoop ? 1 : 0.32
                    buttonSize: 34
                    iconSize: 18
                    iconName: (loopState === MprisLoopState.Track) ? "repeat_one" : "repeat"
                    iconFill: isLooping ? 1 : 0
                    active: isLooping
                    flat: !isLooping && !hovered
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: isLooping ? Qt.alpha(musicModule.artTint, 0.20) : "transparent"
                    hoverColor: isLooping ? Qt.alpha(musicModule.artTint, 0.28) : Qt.alpha(Theme.text, 0.12)
                    iconColor: isLooping ? musicModule.artTint : Qt.alpha(Theme.text, 0.72)
                    hoverIconColor: isLooping ? musicModule.artTint : Theme.text
                    rippleColor: musicModule.artTint
                    onClicked: musicModule.cycleLoop()
                }
            }

        }

        Rectangle {
            width: parent.width
            height: footerContent.implicitHeight + 8
            radius: 14
            color: musicModule.tileSurface

            Column {
                id: footerContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 4

                RowLayout {
                    width: parent.width
                    height: 34
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 10
                        color: musicModule.playerDropdownOpen ? Qt.alpha(musicModule.artTint, 0.14) : sourceMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            IrisIcon {
                                icon: musicModule.effectivePlayerIcon === "youtube-music"
                                    ? Qt.resolvedUrl("../assets/icons/youtube-music.svg").toString()
                                    : musicModule.effectivePlayerIcon
                                iconSize: 17
                                isApp: musicModule.hasPlayer
                                color: musicModule.artTint
                                fallbackSymbol: "queue_music"
                            }
                            MediaLabel {
                                Layout.fillWidth: true
                                text: musicModule.effectiveSource || "No player"
                                elide: Text.ElideRight
                                weightAxis: 520
                            }
                            MaterialSymbol {
                                visible: musicModule.realPlayers.length > 0
                                text: musicModule.playerDropdownOpen ? "expand_less" : "expand_more"
                                iconSize: 16
                                color: Theme.subtext
                            }
                        }
                        MouseArea {
                            id: sourceMouse
                            anchors.fill: parent
                            enabled: musicModule.realPlayers.length > 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: musicModule.playerDropdownOpen = !musicModule.playerDropdownOpen
                        }
                    }

                    Rectangle { implicitWidth: 1; implicitHeight: 16; color: Qt.alpha(Theme.text, 0.12) }
                    Matus.MatusIconButton {
                        buttonSize: 32
                        iconSize: 17
                        flat: true
                        iconName: musicModule.getVolumeGlyph(musicModule.playerVolume)
                        Accessible.name: "Toggle mute"
                        onClicked: musicModule.toggleMute()
                    }
                    IrisScrubber {
                        id: volumeScrubber
                        Layout.preferredWidth: 74
                        value: musicModule.playerVolume
                        seekable: !!(musicModule.activePlayer?.volumeSupported || Pipewire.defaultAudioSink?.audio)
                        fillColor: musicModule.playerVolume <= 0.01 ? Qt.alpha(Theme.text, 0.35) : musicModule.artTint
                        knob: true
                        onMoved: value => musicModule.setPlaybackVolume(value)
                        onSeekRequested: value => musicModule.setPlaybackVolume(value)
                    }
                    MediaLabel {
                        Layout.preferredWidth: 38
                        Layout.rightMargin: 8
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(musicModule.playerVolume * 100) + "%"
                        color: musicModule.playerVolume <= 0.01 ? Qt.alpha(Theme.text, 0.45) : Theme.text
                        tabular: true
                        font.pixelSize: 11
                    }
                }

                MediaDisclosure {
                    id: playerDisclosure
                    expanded: musicModule.playerDropdownOpen && musicModule.realPlayers.length > 0
                Column {
                    id: dropdownCol
                        spacing: 4
                        topPadding: 4
                    width: parent.width
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 20
                        height: 1
                        color: Qt.alpha(Theme.text, 0.12)
                    }
                    Repeater {
                        model: musicModule.realPlayers

                        delegate: Rectangle {
                            id: dropItem
                            required property var modelData
                            readonly property bool isCurrent: modelData && musicModule.activePlayer && modelData.dbusName === musicModule.activePlayer.dbusName
                            readonly property bool isPlaying: Boolean(modelData && (modelData.playbackState === MprisPlaybackState.Playing || modelData.isPlaying))

                            width: dropdownCol.width
                            height: 48
                            radius: 10
                            color: dropMouse.containsMouse ? Qt.alpha(Theme.text, 0.09) : Matus.Theming.surfaceContainer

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

                                IrisArtwork {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    source: CoverArt.source(MprisController.rawArtUrlFor(dropItem.modelData))
                                    circular: false
                                    radius: 5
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
                                        text: (dropItem.isPlaying ? "Playing" : "Paused") + (dropItem.isCurrent ? " · Current player" : (dropItem.modelData?.trackTitle ? " · " + dropItem.modelData.trackTitle : ""))
                                        font.pixelSize: 11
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
        }

        MediaDisclosure {
            id: optionsDisclosure
            expanded: musicModule.moreOpen && (musicModule.cleanAudioSinks.length > 0 || musicModule.displayStreams.length > 0)
        Column {
            width: parent.width
            spacing: 3

            // ----------------------------------------------------
            // AUDIO OUTPUT CARD
            // ----------------------------------------------------
            Rectangle {
                width: parent.width
                visible: musicModule.cleanAudioSinks.length > 0
                height: visible ? outputContent.implicitHeight + 28 : 0
                radius: 16
                bottomLeftRadius: musicModule.displayStreams.length ? 5 : radius
                bottomRightRadius: bottomLeftRadius
                color: musicModule.tileSurface

                Column {
                    id: outputContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    MediaLabel {
                        text: "Audio output"
                        font.pixelSize: 13
                        weightAxis: 600
                        color: Theme.text
                    }

                    Column {
                        id: sinkList
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: musicModule.cleanAudioSinks

                            Rectangle {
                                id: sinkRow
                                required property var modelData
                                readonly property bool isSelected: (modelData.isDefault || String(modelData.name) === String(musicModule.currentSinkName))

                                width: sinkList.width
                                height: 42
                                radius: 12
                                color: isSelected
                                    ? Qt.alpha(musicModule.artTint, sinkMa.containsMouse ? 0.22 : 0.15)
                                    : (sinkMa.containsMouse ? Qt.alpha(Theme.text, 0.07) : Matus.Theming.surfaceContainer)
                                scale: sinkMa.pressed ? 0.985 : 1.0

                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                                Matus.MatusRipple {
                                    id: sinkRipple
                                    anchors.fill: parent
                                    topLeftRadius: sinkRow.radius
                                    topRightRadius: sinkRow.radius
                                    bottomLeftRadius: sinkRow.radius
                                    bottomRightRadius: sinkRow.radius
                                    rippleColor: musicModule.artTint
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 11
                                    spacing: 10

                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: 14
                                        color: sinkRow.isSelected
                                            ? musicModule.artTint
                                            : Matus.Theming.surfaceContainerHigh

                                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                                        Matus.MatusIcon {
                                            anchors.fill: parent
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            text: musicModule.getSinkIcon(sinkRow.modelData.name, sinkRow.modelData.desc)
                                            font.pixelSize: 16
                                            fill: sinkRow.isSelected ? 1 : 0
                                            color: sinkRow.isSelected ? musicModule.onArtTint : Theme.subtext
                                        }
                                    }

                                    MediaLabel {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.fillWidth: true
                                        text: musicModule.cleanDeviceName(sinkRow.modelData.name, sinkRow.modelData.desc)
                                        font.pixelSize: 12
                                        weightAxis: sinkRow.isSelected ? 560 : 460
                                        color: sinkRow.isSelected ? Theme.text : Qt.alpha(Theme.text, 0.80)
                                        elide: Text.ElideRight
                                    }

                                    Matus.MatusIcon {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        text: sinkRow.isSelected ? "check" : ""
                                        font.pixelSize: 18
                                        fill: sinkRow.isSelected ? 1 : 0
                                        color: sinkRow.isSelected ? musicModule.artTint : Qt.alpha(Theme.text, 0.28)
                                    }
                                }

                                MouseArea {
                                    id: sinkMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => sinkRipple.triggerRipple(mouse.x, mouse.y)
                                    onClicked: musicModule.switchSink(sinkRow.modelData.name)
                                }
                            }
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // PIPEWIRE APP AUDIO STREAM SLIDERS
            // ----------------------------------------------------
            Rectangle {
                width: parent.width
                visible: musicModule.displayStreams.length > 0
                height: visible ? streamContent.implicitHeight + 28 : 0
                radius: 16
                topLeftRadius: musicModule.cleanAudioSinks.length ? 5 : radius
                topRightRadius: topLeftRadius
                color: musicModule.tileSurface

                Column {
                    id: streamContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    MediaLabel {
                        text: "App volumes"
                        font.pixelSize: 13
                        weightAxis: 600
                        color: Theme.text
                    }

                    Repeater {
                        model: musicModule.displayStreams

                        RowLayout {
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
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                icon: {
                                    const iconName = musicModule.streamIconName(appLevel.nodes[0]);
                                    if (iconName === "youtube-music")
                                        return Qt.resolvedUrl("../assets/icons/youtube-music.svg").toString();
                                    const p = Quickshell.iconPath(iconName, "") || Quickshell.iconPath("audio-x-generic", "");
                                    return p || "graphic_eq";
                                }
                                iconSize: 16
                                fill: 1
                                fallbackSymbol: "graphic_eq"
                                color: Qt.alpha(Theme.text, appLevel.isMuted ? 0.36 : 0.74)
                                opacity: appLevel.isMuted ? 0.45 : 1.0
                            }

                            MediaLabel {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredWidth: 82
                                text: appLevel.modelData.name
                                color: appLevel.isMuted ? Qt.alpha(Theme.text, 0.45) : Theme.text
                                font.pixelSize: 12
                                weightAxis: 480
                                elide: Text.ElideRight
                            }

                            IrisScrubber {
                                id: appScrubber
                                Layout.alignment: Qt.AlignVCenter
                                Layout.fillWidth: true
                                seekable: true
                                wavy: false
                                knob: true
                                trackColor: Qt.alpha(Theme.text, 0.16)
                                fillColor: appLevel.isMuted ? Qt.alpha(Theme.text, 0.35) : musicModule.artTint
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

                            MediaLabel {
                                Layout.preferredWidth: 36
                                horizontalAlignment: Text.AlignRight
                                text: Math.round(appLevel.streamVolume * 100) + "%"
                                color: appLevel.isMuted ? Theme.subtext : Theme.text
                                font.pixelSize: 11
                                tabular: true
                            }

                            Matus.MatusIconButton {
                                Layout.alignment: Qt.AlignVCenter
                                buttonSize: 32
                                iconSize: 15
                                iconName: appLevel.isMuted ? "volume_off" : "volume_up"
                                iconFill: 1
                                active: appLevel.isMuted
                                flat: false
                                restShape: Matus.MaterialShape.Shape.Circle
                                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                                engage: Matus.MatusIconButton.Engage.Morph
                                bgColor: appLevel.isMuted ? Qt.alpha(Theme.error, 0.22) : Matus.Theming.surfaceContainer
                                hoverColor: appLevel.isMuted ? Qt.alpha(Theme.error, 0.30) : Qt.alpha(Theme.text, 0.14)
                                iconColor: appLevel.isMuted ? Theme.error : Theme.text
                                hoverIconColor: appLevel.isMuted ? Theme.error : Theme.text
                                rippleColor: appLevel.isMuted ? Theme.error : musicModule.artTint
                                onClicked: musicModule.toggleAppMute(appLevel)
                            }
                        }
                    }
                }
            }
        }
        }
    }

}
