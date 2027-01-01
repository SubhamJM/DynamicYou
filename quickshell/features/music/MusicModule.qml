pragma ComponentBehavior: Bound

import "../../components" as Ui
import "../../modules" as Shared
import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import "../../modules/AudioDevices.js" as AudioDevices
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Qt5Compat.GraphicalEffects as FX
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl
import qs.services

Item {
    id: musicModule
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    property bool subpage: false
    property bool moreOpen: false
    signal detachRequested(string dbusName)

    component MediaLabel: Text {
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: Font.Normal
        textFormat: Text.PlainText
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    // Keep the outgoing layout intact until its fade has finished.
    onVisibleChanged: {
        if (!visible && root.activeMode !== "music") {
            musicModule.subpage = false;
        }
    }

    Keys.onEscapePressed: (event) => {
        if (musicModule.subpage) {
            musicModule.subpage = false;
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
    property bool outputDragging: false
    readonly property bool isDraggingSeek: outputDragging || (typeof timelineScrubber !== "undefined" && timelineScrubber.isDragging) || volumeScrubber.isDragging || isDraggingAnyStream

    // Keep the last tab mounted during the return to playback.
    property bool targetOutputs: false
    function togglePanel(panelName) {
        const outputs = panelName !== "players";
        if (!subpage) {
            switchTab.stop();
            deviceScroll.opacity = 1;
            targetOutputs = moreOpen = outputs;
            subpage = true;
        } else if (targetOutputs === outputs) {
            subpage = false;
        } else {
            selectTab(outputs);
        }
    }

    function selectTab(outputs) {
        if (targetOutputs === outputs) return;
        targetOutputs = outputs;
        switchTab.restart();
    }

    SequentialAnimation {
        id: switchTab
        NumberAnimation { target: deviceScroll; property: "opacity"; to: 0; duration: 85; easing.type: Easing.InQuad }
        ScriptAction { script: {
            musicModule.moreOpen = musicModule.targetOutputs;
            deviceScroll.contentY = 0;
        } }
        NumberAnimation { target: deviceScroll; property: "opacity"; to: 1; duration: 205; easing.type: Easing.InOutQuad }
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
        coverTone = Theme.m3.surface;
        coverEdge = Theme.m3.surface;
        if (effectiveIsPlaying && effectiveArtUrl !== "") {
            Theme.currentArtSource = effectiveArtUrl;
        }
    }
    onEffectiveIsPlayingChanged: {
        Qt.callLater(requestPosition);
        if (effectiveIsPlaying && effectiveArtUrl !== "") {
            Theme.currentArtSource = effectiveArtUrl;
        } else if (!effectiveIsPlaying) {
            Theme.currentArtSource = "";
        }
    }

    // Keep artwork colors local to this player, including paused tracks.
    property color coverTone: Theme.m3.surface
    property color coverEdge: Theme.m3.surface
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
                let edge = best;
                let contrast = 0;
                for (const sample of colors) {
                    const distance = Math.abs(sample.r - best.r) + Math.abs(sample.g - best.g)
                        + Math.abs(sample.b - best.b);
                    const score = distance * sample.hslSaturation;
                    if (score > contrast) { contrast = score; edge = sample; }
                }
                musicModule.coverTone = best;
                musicModule.coverEdge = edge;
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
    readonly property color tileSurface: Qt.alpha(white, 0.09)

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
    onTrackKeyChanged: {
        rememberLength();
        resetPosition();
    }
    Connections {
        target: musicModule.activePlayer
        function onLengthChanged() { musicModule.rememberLength(); }
        function onLengthSupportedChanged() { musicModule.rememberLength(); }
    }

    // PlaybackState can stay Playing during a network stall. Only a confirmed
    // MPRIS sample advances the clock, including at nonstandard playback rates.
    property real sampledPosition: 0
    property int positionSerial: 0
    property bool showRemaining: false
    readonly property real effectivePosition: timelineScrubber.dragValue >= 0
        ? timelineScrubber.dragValue * effectiveLength
        : Math.max(0, effectiveLength > 0 ? Math.min(effectiveLength, sampledPosition) : sampledPosition)

    function resetPosition() {
        ++positionSerial;
        sampledPosition = 0;
        Qt.callLater(requestPosition);
    }

    onActivePlayerChanged: {
        rememberLength();
        resetPosition();
    }

    function requestPosition() {
        if (!positionProbe.running || positionProbe.pending || !activePlayer || timelineScrubber.isDragging) return;
        positionProbe.pending = true;
        positionProbe.write((++positionSerial) + " " + activePlayer.dbusName + "\n");
    }

    Process {
        id: positionProbe
        property bool pending: false
        command: ["python3", Quickshell.shellPath("scripts/mpris-position.py")]
        stdinEnabled: true
        running: root.activeMode === "music" && !!musicModule.activePlayer
        onRunningChanged: {
            pending = false;
            if (running) Qt.callLater(musicModule.requestPosition);
            else ++musicModule.positionSerial;
        }
        stdout: SplitParser {
            onRead: line => {
                positionProbe.pending = false;
                const [serial, micros] = line.trim().split(" ").map(Number);
                if (serial !== musicModule.positionSerial || timelineScrubber.isDragging) return;
                if (Number.isFinite(micros) && micros >= 0)
                    musicModule.sampledPosition = micros / 1000000;
            }
        }
    }

    Timer {
        interval: musicModule.effectiveIsPlaying ? 400 : 1200
        running: positionProbe.running && !timelineScrubber.isDragging
        repeat: true
        onTriggered: musicModule.requestPosition()
    }

    function fmt(sec) {
        const s = Math.max(0, Math.floor(sec || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        const hours = Math.floor(m / 60);
        return (hours ? hours + ":" : "") + String(m % 60).padStart(2, "0") + ":" + String(r).padStart(2, "0");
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
        if (!activePlayer?.canSeek) return;
        ++positionSerial;
        activePlayer.position = s;
        sampledPosition = s;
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
    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property string outputName: {
        const name = defaultSink?.description || defaultSink?.nickname
        if (!name) return "Media output";
        const label = cleanDeviceName(defaultSink.name, name);
        if (/\bspeakers?\b/i.test(label) && !/bluez|usb/i.test(defaultSink.name)) return "Speakers";
        if (/hdmi|displayport/i.test(label)) return "HDMI";
        return label;
    }
    TextMetrics {
        id: outputMetrics
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        text: musicModule.outputName
    }

    readonly property var cleanAudioSinks: {
        return (musicModule.audioSinks || []).filter(function(s) {
            var text = ((s.desc || "") + " " + (s.name || "")).toLowerCase();
            return !text.includes("hdmi") && !text.includes("displayport");
        });
    }

    Process {
        id: fetchSinksProcess
        running: false
        command: ["wpctl", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = AudioDevices.parse(this.text);
                    // Keep delegates alive across polls, including during a drag.
                    const sinks = data.sinks || [];
                    if (musicModule.outputDragging) return;
                    if (!AudioDevices.equal(sinks, musicModule.audioSinks))
                        musicModule.audioSinks = sinks;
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
        running: musicModule.visible && musicModule.subpage && !musicModule.outputDragging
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
            const p = Quickshell.iconPath(hint, true);
            if (p && p.length > 0) return hint;
        }
        return "audio-x-generic";
    }

    function setAppVolume(appLevel, vol, commit = false) {
        const volume = Math.max(0, Math.min(1, vol));
        for (const node of appLevel.nodes) {
            if (!node?.audio) continue;
            node.audio.volume = volume;
            if (volume > 0.01) node.audio.muted = false;
            if (commit) root.soundMix.updateRemembered(node, volume > 0.01 ? {volume, muted: false} : {volume});
        }
    }

    function toggleAppMute(appLevel) {
        const muted = !appLevel.isMuted;
        for (const node of appLevel.nodes) {
            if (!node?.audio) continue;
            node.audio.muted = muted;
            root.soundMix.updateRemembered(node, {muted});
        }
    }

    // ========================================================
    property real sheetProgress: subpage ? 1 : 0
    Behavior on sheetProgress { NumberAnimation { duration: 345; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0, 0.14, 1, 1, 1] } }
    // Drive the background and the notch from the same height on every frame.
    readonly property bool resizingRows: subpage || sheetProgress > 0
    property real panelHeight: secondary.height
    Behavior on panelHeight {
        enabled: musicModule.sheetProgress > 0
        NumberAnimation { duration: 245; easing.type: Easing.OutCubic }
    }
    property bool choosingShare: false
    onMoreOpenChanged: choosingShare = false
    readonly property int calculatedHeight: Math.round(playback.height + (panelHeight - playback.height) * sheetProgress)
    property color paper: Qt.tint(Theme.m3.surface, Qt.alpha(coverTone, 0.15))
    property color edge: Qt.tint(Theme.m3.surface, Qt.alpha(coverEdge, 0.25))
    Behavior on paper { ColorAnimation { duration: 320 } }
    Behavior on edge { ColorAnimation { duration: 320 } }
    readonly property color white: "#f8f7fa"
    readonly property color selectedInk: "#16151a"
    readonly property color selectedSurface: Qt.alpha(white, 0.72)
    readonly property color quiet: Qt.alpha(white, 0.80)
    readonly property int inset: 14

    component PlayerAction: MatusCtrl.MatusExpressiveButton {
        id: action
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        buttonHeight: 32
        fontWeightAxis: 400
        horizontalPadding: 10
        chipIcon: false
        inactiveColor: Qt.alpha(musicModule.white, 0.115)
        accentColor: musicModule.selectedSurface
        onAccentColor: musicModule.selectedInk
        activeFocusOnTab: true
        border.width: activeFocus ? 1 : 0
        border.color: active ? onAccentColor : accentColor
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: if (enabled) action.clicked()
        Keys.onPressed: event => {
            if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return;
            event.accepted = true;
            if (enabled && !event.isAutoRepeat) action.clicked();
        }
    }

    component SymbolButton: Rectangle {
        id: control
        property string glyph
        property string label
        property real size: 23
        property color ink: musicModule.white
        property bool selected: false
        signal clicked()
        width: 40
        height: 40
        radius: ButtonShape.radius(height, pointer.containsPress, control.selected)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        property color base: "transparent"
        color: Qt.tint(base, Qt.alpha(selected ? musicModule.artTint : ink, pointer.containsPress ? 0.18 : pointer.containsMouse ? 0.12 : selected ? 0.10 : 0))
        opacity: enabled ? 1 : 0.34
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        Behavior on color { ColorAnimation { duration: 110 } }
        Ui.MaterialSymbol {
            anchors.centerIn: parent
            text: control.glyph
            iconSize: control.size
            fill: 1
            color: control.selected ? musicModule.artTint : control.ink
        }
        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.clicked()
        }
    }

    component Panel: Item {
        property bool shown: false
        width: musicModule.width
        height: parent.height
        enabled: shown && reveal > 0.8
        visible: opacity > 0.001
        property real reveal: 0
        opacity: Math.max(0, (reveal - 0.48) / 0.52)
        y: Math.round(12 * (1 - opacity))
    }

    component TrackTitle: MediaLabel {
        text: musicModule.effectiveTitle
        elide: Text.ElideRight
        font.pixelSize: 24
        color: musicModule.white
    }

    component Artist: MediaLabel {
        text: musicModule.effectiveArtist
        elide: Text.ElideRight
        font.pixelSize: 15
        color: musicModule.quiet
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: e => musicModule.nudgeVolume(e.angleDelta.y > 0 ? 0.05 : -0.05)
    }

    readonly property bool glassMode: Prefs.modulesGlassEnabled
    // Keep the controls sharp. Only the artwork layer is clipped to the shell.
    ClippingRectangle {
        anchors.fill: parent
        radius: 26
        topLeftRadius: Prefs.barAttached ? 0 : radius
        topRightRadius: topLeftRadius
        color: "transparent"
        visible: coverImage.status === Image.Ready
        Rectangle {
            anchors.fill: parent
            opacity: musicModule.glassMode ? 0.42 : 1
            gradient: Gradient {
                GradientStop { position: 0; color: musicModule.edge }
                GradientStop { position: 0.5 - 0.14 * musicModule.sheetProgress; color: musicModule.paper }
                GradientStop { position: 1; color: musicModule.edge }
            }
        }
        // Soften only the background copy, keeping the cover and controls crisp.
        Image {
            id: backdropArt
            anchors.horizontalCenter: parent.horizontalCenter
            // Half-resolution blur, centered behind the same full-size artwork.
            y: (playback.height - height) / 2
            width: (parent.width + 64) / 2
            height: (playback.height + 64) / 2
            source: coverImage.source
            retainWhileLoading: true
            sourceSize: Qt.size(196, 196)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: backdropArt
            scale: 2
            source: backdropArt
            visible: backdropArt.status === Image.Ready
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 24
            blur: 1
            opacity: (musicModule.glassMode ? 0.58 : 0.86) - 0.30 * musicModule.sheetProgress
        }
        Rectangle {
            anchors.fill: parent
            opacity: 1
            gradient: Gradient {
                GradientStop { position: 0; color: "#18000000" }
                GradientStop { position: 0.54; color: "#ad090b10" }
                GradientStop { position: 1; color: "#73060910" }
            }
        }
    }

    // A single cover travels into the header so it never fades through a duplicate.
    ClippingRectangle {
        id: artwork
        readonly property real t: musicModule.sheetProgress
        // The shelf stays the same size across tracks. Fit the sharp copy inside
        // it, leaving the enlarged, blurred copy visible through the margins.
        readonly property real heroHeight: Math.max(1, Math.min(musicModule.width, playback.height - 242))
        readonly property real ratio: coverImage.implicitHeight > 0
            ? coverImage.implicitWidth / coverImage.implicitHeight : 1
        readonly property real fitWidth: Math.min(musicModule.width, heroHeight * ratio)
        readonly property real fitHeight: Math.min(heroHeight, musicModule.width / Math.max(0.01, ratio))
        readonly property real sideFade: Math.max(0, Math.min(0.24, (1 - fitWidth / Math.max(1, musicModule.width)) * 1.2)) * (1 - t)
        readonly property real topFade: Math.max(0, Math.min(0.24, (1 - fitHeight / heroHeight) * 1.2)) * (1 - t)
        width: musicModule.width + (60 - musicModule.width) * t
        height: heroHeight + (60 - heroHeight) * t
        x: musicModule.inset * t
        y: x
        radius: 26 - 12 * t
        topLeftRadius: Prefs.barAttached ? 14 * t : radius
        topRightRadius: topLeftRadius
        color: "transparent"
        // Feather only the edges where the artwork meets the backdrop.
        // The bottom always dissolves into the label area.
        Rectangle {
            id: sideMask
            width: 256
            height: 2
            visible: false
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.alpha("white", Math.max(0, 1 - artwork.sideFade * 80)) }
                GradientStop { position: artwork.sideFade; color: "white" }
                GradientStop { position: 1 - artwork.sideFade; color: "white" }
                GradientStop { position: 1; color: Qt.alpha("white", Math.max(0, 1 - artwork.sideFade * 80)) }
            }
        }
        Rectangle {
            id: verticalMask
            width: 2
            height: 256
            visible: false
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha("white", Math.max(0, 1 - artwork.topFade * 80)) }
                GradientStop { position: artwork.topFade; color: "white" }
                GradientStop { position: 0.61; color: "white" }
                GradientStop { position: 0.74; color: Qt.alpha("white", 0.78 + 0.22 * artwork.t) }
                GradientStop { position: 0.88; color: Qt.alpha("white", 0.08 + 0.92 * artwork.t) }
                GradientStop { position: 1; color: Qt.alpha("white", artwork.t) }
            }
        }
        FX.OpacityMask {
            id: portraitMask
            width: 256
            height: 256
            source: verticalMask
            maskSource: sideMask
            visible: false
        }
        Image {
            id: coverImage
            layer.enabled: true
            layer.textureSize: Qt.size(512, 512)
            layer.effect: FX.OpacityMask { maskSource: artwork.sideFade > 0 ? portraitMask : verticalMask }
            width: artwork.fitWidth + (60 - artwork.fitWidth) * artwork.t
            height: artwork.fitHeight + (60 - artwork.fitHeight) * artwork.t
            anchors.horizontalCenter: parent.horizontalCenter
            y: (artwork.height - height) * 0.44
            source: musicModule.effectiveArtUrl
            sourceSize.width: 768
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            retainWhileLoading: true
            smooth: true
            mipmap: true
        }
        FX.RadialGradient {
            anchors.left: parent.left
            width: 68
            height: 68
            horizontalRadius: 34
            verticalRadius: 34
            opacity: 1 - artwork.t
            gradient: Gradient {
                GradientStop { position: 0; color: "#a0000000" }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        FX.RadialGradient {
            anchors.right: parent.right
            width: 68
            height: 68
            horizontalRadius: 34
            verticalRadius: 34
            opacity: 1 - artwork.t
            gradient: Gradient {
                GradientStop { position: 0; color: "#a0000000" }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Ui.MaterialSymbol {
            visible: coverImage.status !== Image.Ready
            anchors.centerIn: parent
            iconSize: Math.round(parent.height * 0.4)
            text: "music_note"
            color: musicModule.artTint
            fill: 1
        }
        MouseArea {
            anchors.fill: parent
            enabled: !musicModule.subpage
            cursorShape: Qt.PointingHandCursor
            onClicked: musicModule.raisePlayer()
        }
    }

    Panel {
        id: playback
        shown: !musicModule.subpage
        reveal: 1 - musicModule.sheetProgress
        height: Math.min(NotchConfig.modeDimensions.music.height, Math.max(360, Screen.height - 48))
        readonly property real artBottom: artwork.heroHeight
        AbstractButton {
            id: detachButton
            anchors.left: parent.left
            anchors.leftMargin: 12
            y: 12
            width: 32
            height: 32
            padding: 0
            hoverEnabled: true
            opacity: 1 - musicModule.sheetProgress
            visible: opacity > 0.01
            Accessible.name: "Pop out mini player"
            ToolTip.visible: hovered && !down
            ToolTip.delay: 420
            ToolTip.text: "Pop out mini player"
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            scale: down ? 0.90 : 1.0
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            onClicked: musicModule.detachRequested(musicModule.activePlayer?.dbusName ?? "")
            background: Rectangle {
                radius: height / 2
                color: detachButton.down ? Qt.rgba(1, 1, 1, 0.24)
                    : detachButton.hovered ? Qt.rgba(1, 1, 1, 0.16)
                    : "transparent"
                Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
            contentItem: Item {
                Matus.MatusIcon {
                    anchors.centerIn: parent
                    text: "picture_in_picture_alt"
                    font.pixelSize: 18
                    color: musicModule.white
                    opacity: detachButton.hovered ? 1.0 : 0.88
                }
            }
        }
        Item {
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 12
            width: 44
            height: 44
            Accessible.name: "Players, app volume and audio output"
            Shared.IrisIcon {
                anchors.centerIn: parent
                icon: musicModule.effectivePlayerIcon === "youtube-music"
                    ? Qt.resolvedUrl("../../assets/icons/youtube-music.svg").toString() : musicModule.effectivePlayerIcon
                iconSize: 30
                scale: sourceMouse.pressed ? 0.94 : sourceMouse.containsMouse ? 1.08 : 1
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                isApp: musicModule.hasPlayer
                fallbackSymbol: "queue_music"
                color: musicModule.white
            }
            MouseArea {
                id: sourceMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: musicModule.subpage = true
            }
        }

        Column {
            y: playback.artBottom - 17 - height / 2
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 2 * musicModule.inset
            spacing: 4
            TrackTitle {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 22
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 16
                maximumLineCount: 2
                wrapMode: Text.Wrap
            }
            Artist {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 14
                text: musicModule.effectiveArtist + (musicModule.effectiveAlbum ? "  ·  " + musicModule.effectiveAlbum : "")
            }
        }

        Item {
            y: playback.artBottom + 24
            x: musicModule.inset
            width: parent.width - 2 * x
            height: 26
            Shared.IrisScrubber {
                id: timelineScrubber
                HoverHandler { id: seekHover; enabled: timelineScrubber.seekable }
                anchors.fill: parent
                seekable: musicModule.hasPlayer && musicModule.activePlayer.canSeek && musicModule.effectiveLength > 0
                value: musicModule.effectiveLength > 0 ? musicModule.effectivePosition / musicModule.effectiveLength : 0
                fillColor: "transparent"
                trackColor: "transparent"
                property real thickness: engaged ? 6 : 3
                Behavior on thickness { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                // Interpolate only short, confirmed advances. Dragging and seeks snap.
                property real tip: shownValue * width
                Behavior on tip {
                    enabled: musicModule.effectiveIsPlaying && !timelineScrubber.isDragging
                        && targetValue > timelineScrubber.tip
                        && targetValue - timelineScrubber.tip < 5
                    NumberAnimation { duration: 360; easing.type: Easing.Linear }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: timelineScrubber.thickness
                    radius: height / 2
                    color: Qt.alpha("white", 0.17)
                }

                // Draw once. Move a soft, asymmetric trail with the confirmed position.
                Canvas {
                    width: 76
                    height: 24
                    anchors.verticalCenter: parent.verticalCenter
                    x: timelineScrubber.tip - width
                    transformOrigin: Item.Right
                    scale: Math.min(1, timelineScrubber.tip / width)
                    opacity: Math.min(1, timelineScrubber.tip / 28)
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        for (let i = 0; i < width; ++i) {
                            const t = i / width;
                            const radius = height / 2 * (1 - t * t) + 1.5;
                            const strength = 0.62 * t * t;
                            const ramp = ctx.createLinearGradient(0, height / 2 - radius, 0, height / 2 + radius);
                            ramp.addColorStop(0, "rgba(255,255,255,0)");
                            ramp.addColorStop(0.5, "rgba(255,255,255," + strength + ")");
                            ramp.addColorStop(1, "rgba(255,255,255,0)");
                            ctx.fillStyle = ramp;
                            ctx.fillRect(i, 0, 1, height);
                        }
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: timelineScrubber.tip
                    height: timelineScrubber.thickness
                    radius: height / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: musicModule.artTint }
                        GradientStop { position: Math.max(0, 1 - 56 / Math.max(1, timelineScrubber.tip)); color: "#ceffffff" }
                        GradientStop { position: 1; color: "white" }
                    }
                }
                onSeekRequested: next => musicModule.seek(next * musicModule.effectiveLength)
            }
        }
        Item {
            y: playback.artBottom + 46
            height: 18
            x: musicModule.inset
            width: parent.width - 2 * x
            MediaLabel {
                anchors.verticalCenter: parent.verticalCenter
                tabular: true
                color: musicModule.quiet
                text: musicModule.fmt(musicModule.effectivePosition)
            }
            MediaLabel {
                anchors.centerIn: parent
                visible: seekHover.hovered && !timelineScrubber.isDragging
                tabular: true
                color: musicModule.artTint
                text: musicModule.fmt(musicModule.effectiveLength * Math.max(0,
                    Math.min(1, seekHover.point.position.x / Math.max(1, timelineScrubber.width))))
            }
            MediaLabel {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                tabular: true
                color: musicModule.quiet
                text: musicModule.showRemaining ? "−" + musicModule.fmt(musicModule.effectiveLength - musicModule.effectivePosition)
                    : musicModule.fmt(musicModule.effectiveLength)
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: musicModule.showRemaining = !musicModule.showRemaining
                }
            }
        }

        Row {
            y: playback.artBottom + 78
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: (parent.width - 2 * musicModule.inset - 5 * 40) / 4
            SymbolButton {
                glyph: musicModule.activePlayer?.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                label: "Repeat"
                enabled: !!musicModule.activePlayer?.loopSupported
                selected: enabled && musicModule.activePlayer.loopState !== MprisLoopState.None
                onClicked: musicModule.cycleLoop()
            }
            SymbolButton { glyph: "skip_previous"; label: "Previous"; size: 25; onClicked: musicModule.previous() }
            SymbolButton {
                glyph: musicModule.effectiveIsPlaying ? "pause" : "play_arrow"
                label: musicModule.effectiveIsPlaying ? "Pause" : "Play"
                size: 26
                base: musicModule.artTint
                ink: musicModule.onArtTint
                onClicked: musicModule.togglePlaying()
            }
            SymbolButton { glyph: "skip_next"; label: "Next"; size: 25; onClicked: musicModule.next() }
            SymbolButton {
                glyph: "shuffle"
                label: "Shuffle"
                enabled: !!musicModule.activePlayer?.shuffleSupported
                selected: !!musicModule.activePlayer?.shuffle
                onClicked: musicModule.activePlayer.shuffle = !selected
            }
        }

        RowLayout {
            y: playback.artBottom + 139
            width: parent.width - 2 * musicModule.inset
            x: musicModule.inset
            spacing: 4
            SymbolButton {
                width: 32; height: 32
                size: 19
                ink: musicModule.quiet
                glyph: musicModule.playerVolume <= 0.01 ? "volume_off" : "volume_down"
                label: "Mute"
                onClicked: musicModule.toggleMute()
            }
            Shared.IrisScrubber {
                id: volumeScrubber
                Layout.fillWidth: true
                value: musicModule.playerVolume
                seekable: !!(musicModule.activePlayer?.volumeSupported || Pipewire.defaultAudioSink?.audio)
                fillColor: Qt.alpha(musicModule.white, 0.78)
                trackColor: Qt.alpha(musicModule.white, 0.22)
                onMoved: value => musicModule.setPlaybackVolume(value)
                onSeekRequested: value => musicModule.setPlaybackVolume(value)
            }
            SymbolButton {
                width: 32; height: 32
                size: 21
                ink: musicModule.quiet
                glyph: "volume_up"
                label: "Volume up"
                onClicked: musicModule.nudgeVolume(0.05)
            }
        }

        RowLayout {
            x: musicModule.inset
            width: parent.width - 2 * x
            anchors.bottom: parent.bottom
            anchors.bottomMargin: musicModule.inset
            spacing: 6
            PlayerAction {
                iconName: "graphic_eq"
                text: "Identify"
                Accessible.name: "Identify music"
                onClicked: root.switchMode("recognize", true)
            }
            PlayerAction {
                iconName: musicModule.getSinkIcon(musicModule.defaultSink?.name, musicModule.outputName)
                text: outputMetrics.width <= width - 2 * horizontalPadding - iconSize - 12 ? musicModule.outputName : "Media output"
                Accessible.name: "Media output, " + musicModule.outputName
                onClicked: musicModule.togglePanel("outputs")
            }
        }
    }

    Panel {
        shown: musicModule.subpage
        reveal: Math.max(0, (musicModule.sheetProgress - 0.46) / 0.54)
        id: secondary
        height: deviceScroll.y + deviceScroll.listHeight + musicModule.inset + (musicModule.moreOpen ? 46 : 0)
        RowLayout {
            x: musicModule.inset
            y: musicModule.inset
            width: parent.width - 2 * x
            spacing: 10
            Item {
                Layout.preferredWidth: 60
                Layout.preferredHeight: 60
            }
            ColumnLayout {
                opacity: Math.max(0, (musicModule.sheetProgress - 0.93) / 0.07)
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 4
                TrackTitle { Layout.fillWidth: true; Layout.minimumWidth: 0; font.pixelSize: 16 }
                Artist { Layout.fillWidth: true; Layout.minimumWidth: 0; font.pixelSize: 13 }
            }
            SymbolButton {
                width: 28; height: 28
                glyph: "close"; label: "Back to player"; size: 18
                onClicked: musicModule.subpage = false
            }
        }

        Rectangle {
            id: tabs
            x: musicModule.inset
            y: 88
            width: parent.width - 2 * x
            height: 38
            radius: 15
            color: musicModule.tileSurface
            Rectangle {
                x: 3 + (musicModule.targetOutputs ? width : 0)
                y: 3
                width: (parent.width - 6) / 2
                height: 32
                radius: 12
                color: Qt.alpha(musicModule.white, 0.17)
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
            Repeater {
                model: ["Players", "Audio output"]
                delegate: MediaLabel {
                    required property int index
                    required property string modelData
                    x: 3 + index * width
                    width: (tabs.width - 6) / 2
                    height: tabs.height
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: index && root.audioSharing ? "Sharing audio" : modelData
                    color: musicModule.targetOutputs === (index === 1) ? musicModule.white : musicModule.quiet
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    Accessible.onPressAction: musicModule.selectTab(index === 1)
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: musicModule.selectTab(index === 1)
                    }
                }
            }
        }

        Flickable {
            id: deviceScroll
            enabled: !switchTab.running
            x: musicModule.inset
            width: parent.width - 2 * x
            y: tabs.y + tabs.height + 10
            readonly property real listHeight: Math.min(356, Math.max(48, Math.ceil(contentHeight)))
            height: Math.min(listHeight, Math.max(0, musicModule.calculatedHeight - y - musicModule.inset))
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentHeight: devices.implicitHeight
            onVisibleChanged: contentY = 0

            Column {
                id: devices
                width: deviceScroll.width
                spacing: 8
                MediaLabel {
                    visible: musicModule.choosingShare
                    width: parent.width
                    color: musicModule.quiet
                    wrapMode: Text.Wrap
                    text: musicModule.cleanAudioSinks.length > 1 ? "Choose a second output for all system audio" : "Connect another audio device to share"
                }
                Repeater {
                    model: musicModule.moreOpen ? musicModule.cleanAudioSinks : musicModule.realPlayers
                    delegate: Rectangle {
                        id: device
                        required property var modelData
                        readonly property bool output: musicModule.moreOpen
                        readonly property bool current: output
                            ? modelData?.name === musicModule.currentSinkName
                            : modelData?.dbusName === musicModule.activePlayer?.dbusName
                        readonly property string title: output ? musicModule.cleanDeviceName(modelData?.name, modelData?.desc)
                            : String(modelData?.identity || "Media player")
                        readonly property var sink: output ? Pipewire.nodes.values.find(n =>
                            n && n.isSink && !n.isStream && String(n.id) === modelData?.name) ?? null : null
                        PwObjectTracker { objects: device.sink ? [device.sink] : [] }
                        readonly property var audio: sink?.audio ?? null
                        readonly property real level: audio && !audio.muted ? audio.volume : 0
                        width: devices.width
                        height: 48
                        radius: 24
                        color: current ? musicModule.selectedSurface : Qt.alpha(musicModule.white, deviceMouse.containsMouse ? 0.22 : 0.115)
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Item {
                            visible: device.output
                            width: Math.round(device.width * Math.min(1, device.level))
                            height: device.height
                            clip: true
                            Rectangle {
                                width: device.width
                                height: device.height
                                radius: device.radius
                                color: Qt.alpha(musicModule.white, device.current ? 0.78 : 0.18)
                            }
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10
                            Ui.MaterialSymbol {
                                text: device.output ? musicModule.getSinkIcon(device.modelData?.name, device.modelData?.desc) : "music_note"
                                iconSize: 20
                                color: device.current ? musicModule.selectedInk : musicModule.white
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 0
                                MediaLabel {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: device.title
                                    font.pixelSize: 14
                                    elide: Text.ElideRight
                                    color: device.current ? "#151419" : musicModule.white
                                }
                                MediaLabel {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    visible: device.current || !device.output
                                    text: device.output ? "In use" : String(device.modelData?.trackTitle || "")
                                    color: device.current ? "#36363b" : musicModule.quiet
                                    elide: Text.ElideRight
                                }
                            }
                            MediaLabel {
                                visible: device.output && !!device.audio
                                text: Math.round(device.level * 100) + "%"
                                tabular: true
                                color: device.current ? "#36363b" : musicModule.white
                            }
                            Ui.MaterialSymbol {
                                visible: device.current
                                text: "check_circle"
                                iconSize: 20
                                fill: 1
                                color: "#5d5c62"
                            }
                        }
                        MouseArea {
                            id: deviceMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            property real startX
                            property bool sliding: false
                            onPressed: mouse => {
                                startX = mouse.x;
                                sliding = false;
                            }
                            onPositionChanged: mouse => {
                                if (!pressed || !device.audio) return;
                                if (!sliding && Math.abs(mouse.x - startX) < 5) return;
                                sliding = true;
                                musicModule.outputDragging = true;
                                const level = Math.max(0, Math.min(1, mouse.x / width));
                                device.audio.volume = level;
                                if (level > 0 && device.audio.muted) device.audio.muted = false;
                            }
                            onReleased: if (sliding) musicModule.outputDragging = false
                            onCanceled: if (sliding) musicModule.outputDragging = false
                            onClicked: {
                                if (sliding) return;
                                if (!device.output) {
                                    musicModule.pinnedName = musicModule.pinnedName === device.modelData.dbusName ? "" : device.modelData.dbusName;
                                    musicModule.subpage = false;
                                } else if (!device.current && musicModule.choosingShare) {
                                    root.shareAudio(musicModule.currentSinkName, device.modelData.name);
                                    musicModule.choosingShare = false;
                                } else if (!device.current) {
                                    root.stopAudioShare();
                                    musicModule.switchSink(device.modelData.name);
                                }
                            }
                        }
                    }
                }
                MediaLabel {
                    visible: musicModule.moreOpen && !musicModule.cleanAudioSinks.length
                    text: "No audio outputs available"
                    color: musicModule.quiet
                }
                RowLayout {
                    visible: !musicModule.moreOpen
                    width: parent.width
                    spacing: 6
                    PlayerAction {
                        text: "Shuffle"
                        iconName: "shuffle"
                        enabled: !!musicModule.activePlayer?.shuffleSupported
                        active: !!musicModule.activePlayer?.shuffle
                        onClicked: musicModule.activePlayer.shuffle = !active
                    }
                    PlayerAction {
                        text: "Repeat"
                        iconName: musicModule.activePlayer?.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                        enabled: !!musicModule.activePlayer?.loopSupported
                        active: enabled && musicModule.activePlayer.loopState !== MprisLoopState.None
                        onClicked: musicModule.cycleLoop()
                    }
                }
                Rectangle {
                    width: parent.width
                    visible: !musicModule.moreOpen && musicModule.displayStreams.length > 0
                    // Column skips hidden rows. Keep the natural height while the panel fades.
                    height: streamContent.implicitHeight + 28
                    radius: 16
                    topLeftRadius: radius
                    topRightRadius: topLeftRadius
                    color: musicModule.tileSurface

                    Column {
                        id: streamContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10

                        RowLayout {
                            width: parent.width
                            MediaLabel {
                                Layout.fillWidth: true
                                text: "App volumes"
                                font.pixelSize: 13
                                color: Theme.text
                            }
                            PlayerAction {
                                Layout.fillWidth: false
                                Layout.preferredWidth: implicitWidth
                                text: "Mixer"
                                iconName: "tune"
                                onClicked: root.switchMode("mixer", true)
                            }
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

                                Shared.IrisIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    icon: {
                                        const iconName = musicModule.streamIconName(appLevel.nodes[0]);
                                        if (iconName === "youtube-music")
                                            return Qt.resolvedUrl("../../assets/icons/youtube-music.svg").toString();
                                        const p = Quickshell.iconPath(iconName, true) || Quickshell.iconPath("audio-x-generic", true);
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
                                    Layout.preferredWidth: 64
                                    text: appLevel.modelData.name
                                    color: appLevel.isMuted ? Qt.alpha(Theme.text, 0.45) : Theme.text
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }

                                Shared.IrisScrubber {
                                    id: appScrubber
                                    Layout.minimumWidth: 32
                                    Layout.preferredWidth: 56
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                    seekable: true
                                    wavy: false
                                    knob: true
                                    trackColor: Qt.alpha(Theme.text, 0.16)
                                    fillColor: appLevel.isMuted ? Qt.alpha(Theme.text, 0.35) : musicModule.artTint
                                    value: appLevel.streamVolume
                                    onIsDraggingChanged: musicModule.isDraggingAnyStream = isDragging
                                    onMoved: next => musicModule.setAppVolume(appLevel, next)
                                    onSeekRequested: next => musicModule.setAppVolume(appLevel, next, true)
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
                                    flat: true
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

        MatusCtrl.MatusExpressiveButton {
            visible: musicModule.moreOpen
            opacity: deviceScroll.opacity * Math.max(0, Math.min(1, (musicModule.calculatedHeight - y - height) / musicModule.inset))
            anchors.horizontalCenter: parent.horizontalCenter
            y: deviceScroll.y + deviceScroll.listHeight + musicModule.inset
            buttonHeight: 32
            fontSize: 15
            inactiveColor: "transparent"
            text: root.audioSharing ? "Stop sharing" : musicModule.choosingShare ? "Cancel" : "Audio sharing"
            onClicked: {
                if (root.audioSharing) root.stopAudioShare();
                else musicModule.choosingShare = !musicModule.choosingShare;
            }
        }
    }
}
