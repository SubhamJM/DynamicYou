pragma ComponentBehavior: Bound

import "../../modules" as Shared
import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../.."
import "../../modules/matusnip" as Matus

Item {
    id: recorder
    anchors.fill: parent
    focus: true

    readonly property string scriptPath: Quickshell.shellPath("scripts/record.sh")
    readonly property string videoFolder: root.recSaveDirectory.replace(/^~/, Quickshell.env("HOME"))
    readonly property bool isRecording: root.isScreenRecording
    readonly property bool isPaused: root.isScreenRecordingPaused

    readonly property color cAccent: Theme.accent
    readonly property color cOnAccent: Theme.onAccent
    readonly property color cCardBg: Matus.Theming.surfaceContainer
    readonly property color cTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color cTileHover: Matus.Theming.surfaceContainerHighest
    readonly property color cText: Matus.Theming.surfaceOn
    readonly property color cSubtext: Matus.Theming.surfaceVariantOn
    readonly property color cError: (Theme.colors && Theme.colors.error) ? Theme.colors.error : Theme.error
    readonly property color liveColor: isPaused ? (Theme.colors?.warning ?? "#fbbf24") : cError

    readonly property int calculatedHeight: Math.ceil(mainCol.implicitHeight + 28)

    property string freeSpace: ""
    property var lastRecording: null
    property string recentError: ""
    property var pendingRecording: null
    readonly property bool busy: actionProcess.running

    function captureAction(action) {
        if (actionProcess.running) return;
        recentError = "";
        if (action === "--stop" || action === "--stop-only") {
            root.isScreenRecording = false;
            root.isScreenRecordingPaused = false;
            root.screenRecordSeconds = 0;
        }
        actionProcess.lastAction = action;
        actionProcess.command = [scriptPath, action];
        actionProcess.running = true;
    }

    Process {
        id: actionProcess
        property string failure: ""
        property string lastAction: ""
        environment: ({ "REC_VIDEOS_DIR": recorder.videoFolder })
        onStarted: failure = ""
        stderr: StdioCollector { onStreamFinished: actionProcess.failure = text.trim() }
        onExited: code => {
            if (code !== 0) {
                recorder.recentError = actionProcess.failure || "The recording could not be updated. Please try again.";
            }
            refreshAfterSave.stop();
            recorder.refreshLastRecording();
            diskChecker.running = true;
        }
    }

    Process {
        id: pendingProcess
        environment: ({ "REC_VIDEOS_DIR": recorder.videoFolder })
        command: [recorder.scriptPath, "--pending"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text.trim());
                    recorder.pendingRecording = parsed?.path ? parsed : null;
                } catch (error) {
                    recorder.pendingRecording = null;
                }
            }
        }
    }

    Keys.onEscapePressed: event => {
        root.navigateBack();
        event.accepted = true;
    }

    function formatTime(seconds) {
        const total = Math.max(0, Math.floor(seconds));
        const hours = Math.floor(total / 3600);
        const minutes = String(Math.floor((total % 3600) / 60)).padStart(2, "0");
        const remainder = String(total % 60).padStart(2, "0");
        return (hours ? hours + ":" : "") + minutes + ":" + remainder;
    }

    function humanSize(bytes) {
        if (!(bytes > 0)) return "";
        const units = ["B", "KB", "MB", "GB"];
        let unit = 0;
        while (bytes >= 1024 && unit < units.length - 1) {
            bytes /= 1024;
            unit++;
        }
        return bytes.toFixed(unit >= 2 ? 1 : 0) + " " + units[unit];
    }

    function openFolder(dirPath) {
        if (!dirPath) return;
        Quickshell.execDetached([
            "sh", "-c",
            'if command -v dolphin >/dev/null 2>&1; then exec dolphin "$1"; ' +
            'elif command -v nautilus >/dev/null 2>&1; then exec nautilus "$1"; ' +
            'elif command -v thunar >/dev/null 2>&1; then exec thunar "$1"; ' +
            'else exec xdg-open "$1"; fi',
            "sh", dirPath
        ]);
        root.collapseToIdle();
    }

    function revealInFolder(filePath) {
        if (!filePath) return;
        Quickshell.execDetached([
            "sh", "-c",
            'if command -v dolphin >/dev/null 2>&1; then exec dolphin --select "$1"; ' +
            'elif command -v nautilus >/dev/null 2>&1; then exec nautilus --select "$1"; ' +
            'elif command -v thunar >/dev/null 2>&1; then exec thunar "$(dirname "$1")"; ' +
            'else exec xdg-open "$(dirname "$1")"; fi',
            "sh", filePath
        ]);
        root.collapseToIdle();
    }

    function playVideo(filePath) {
        if (!filePath) return;
        Quickshell.execDetached(["xdg-open", filePath]);
        root.collapseToIdle();
    }

    function deleteLastVideo() {
        const path = lastRecording?.path;
        if (!path || deleteProcess.running) return;
        recentError = "";
        deleteProcess.command = ["rm", "-f", "--", path];
        deleteProcess.running = true;
    }

    function refreshLastRecording() {
        if (!pendingProcess.running) pendingProcess.running = true;
        if (!lastRecProcess.running && !deleteProcess.running)
            lastRecProcess.running = true;
    }

    Component.onCompleted: {
        refreshLastRecording();
        diskChecker.running = true;
    }

    onIsRecordingChanged: {
        if (isRecording) {
            refreshAfterSave.stop();
        } else if (!actionProcess.running) {
            refreshAfterSave.restart();
        }
    }

    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode !== "recorder") return;
            if (!actionProcess.running) recorder.refreshLastRecording();
            diskChecker.running = true;
        }
    }

    Timer {
        id: refreshAfterSave
        interval: 450
        onTriggered: {
            recorder.refreshLastRecording();
            diskChecker.running = true;
        }
    }

    Process {
        id: lastRecProcess
        environment: ({ "REC_VIDEOS_DIR": recorder.videoFolder })
        command: [recorder.scriptPath, "--last"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const entry = JSON.parse(text.trim());
                    recorder.lastRecording = entry?.path ? entry : null;
                } catch (error) {
                    recorder.lastRecording = null;
                }
            }
        }
    }

    Process {
        id: deleteProcess
        onExited: code => {
            if (code === 0) {
                recorder.lastRecording = null;
                Qt.callLater(recorder.refreshLastRecording);
                diskChecker.running = true;
            } else {
                recorder.recentError = "Couldn’t delete the recording";
            }
        }
    }

    Process {
        id: diskChecker
        command: ["sh", "-c", 'directory=$1; [ -d "$directory" ] || directory=$HOME; LC_ALL=C df -h --output=avail -- "$directory" | tail -n 1',
            "sh", recorder.videoFolder]
        stdout: StdioCollector {
            onStreamFinished: {
                const available = text.trim();
                recorder.freeSpace = available ? available + " free" : "";
            }
        }
    }

    component RLabel: Text {
        property int weightAxis: 440
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(600, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: recorder.cText
    }

    component CircleGlyphButton: Rectangle {
        id: cbtn
        property int size: 30
        property int glyphSize: 16
        property string glyph: ""
        property bool filled: false
        property color bgColor: recorder.cTileBg
        property color hoverBg: Qt.alpha(recorder.cAccent, 0.22)
        property color glyphColor: recorder.cText
        property color hoverGlyphColor: recorder.cText
        property color rippleTint: recorder.cAccent
        property bool btnEnabled: true
        property string accessibleName: ""
        signal triggered()

        implicitWidth: size
        implicitHeight: size
        width: size
        height: size
        radius: ButtonShape.radius(height, cMa.containsPress, false)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        color: cMa.containsMouse && btnEnabled ? hoverBg : bgColor
        opacity: btnEnabled ? 1.0 : 0.45
        scale: (btnEnabled && cMa.containsPress) ? 0.94 : 1.0
        Accessible.role: Accessible.Button
        Accessible.name: accessibleName

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

        Matus.MatusRipple {
            id: cRipple
            anchors.fill: parent
            cornerRadius: cbtn.radius
            rippleColor: cbtn.rippleTint
        }

        Matus.MatusIcon {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: cbtn.glyph
            fill: cbtn.filled ? 1 : 0
            font.pixelSize: cbtn.glyphSize
            color: (cMa.containsMouse && cbtn.btnEnabled) ? cbtn.hoverGlyphColor : cbtn.glyphColor
        }

        MouseArea {
            id: cMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: cbtn.btnEnabled
            cursorShape: cbtn.btnEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => cRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: cbtn.triggered()
        }
    }

    component ActionPillButton: Controls.AbstractButton {
        id: apb
        property string glyph: ""
        property bool filled: false
        property color restBg: recorder.cTileBg
        property color activeBg: recorder.cAccent
        property color fgColor: recorder.cText
        property color activeFgColor: recorder.cOnAccent

        implicitHeight: 34
        padding: 0
        topPadding: 0
        bottomPadding: 0
        leftPadding: 0
        rightPadding: 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        background: Rectangle {
            radius: ButtonShape.radius(height, apb.down, false)
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            color: apb.filled
                ? (apb.hovered && apb.enabled ? Qt.tint(apb.activeBg, Qt.alpha(apb.activeFgColor, 0.08)) : apb.activeBg)
                : (apb.hovered && apb.enabled ? Matus.Theming.surfaceContainerHighest : apb.restBg)
            opacity: apb.enabled ? 1.0 : 0.45
            scale: (apb.pressed && apb.enabled) ? 0.985 : 1.0
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

            Matus.MatusRipple {
                anchors.fill: parent
                cornerRadius: parent.radius
                rippleColor: apb.filled ? apb.activeFgColor : recorder.cAccent
            }
        }

        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 6

                Matus.MatusIcon {
                    visible: apb.glyph !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: apb.glyph
                    fill: apb.filled ? 1 : 0
                    font.pixelSize: 16
                    color: apb.filled ? apb.activeFgColor : apb.fgColor
                    opacity: apb.enabled ? 1.0 : 0.45
                }

                RLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: apb.text
                    font.pixelSize: 12
                    weightAxis: apb.filled ? 540 : 480
                    color: apb.filled ? apb.activeFgColor : apb.fgColor
                    opacity: apb.enabled ? 1.0 : 0.45
                }
            }
        }
    }

    component RecordTile: Rectangle {
        id: rtile
        property string glyph: ""
        property string title: ""
        property string subtitle: ""
        property bool primaryBadge: false
        property bool tileEnabled: true
        signal triggered()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 54
        radius: (tileMa.pressed && tileEnabled) ? 14 : 27
        color: (tileMa.containsMouse && tileEnabled) ? recorder.cTileHover : recorder.cTileBg
        opacity: tileEnabled ? 1.0 : 0.5
        scale: (tileMa.pressed && tileEnabled) ? 0.98 : 1.0

        Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

        Matus.MatusRipple {
            id: rRipple
            anchors.fill: parent
            cornerRadius: rtile.radius
            rippleColor: recorder.cAccent
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 12
            spacing: 10
            z: 2

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 19
                color: rtile.primaryBadge ? recorder.cAccent : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)

                Matus.MatusIcon {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: rtile.glyph
                    fill: rtile.primaryBadge ? 1 : 0
                    font.pixelSize: 18
                    color: rtile.primaryBadge ? recorder.cOnAccent : recorder.cText
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                RLabel {
                    Layout.fillWidth: true
                    text: rtile.title
                    font.pixelSize: 13
                    weightAxis: 520
                    elide: Text.ElideRight
                }

                RLabel {
                    Layout.fillWidth: true
                    text: rtile.subtitle
                    font.pixelSize: 11
                    color: recorder.cSubtext
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: tileMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: rtile.tileEnabled
            cursorShape: rtile.tileEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => rRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: rtile.triggered()
        }
    }

    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Qt.alpha(Theme.text, 0.06)
    }

    component OptionRow: RowLayout {
        id: option
        required property string label
        required property string glyph
        required property bool powered
        signal toggled()

        Layout.fillWidth: true
        Layout.preferredHeight: 36
        spacing: 10

        Matus.MatusIcon {
            Layout.alignment: Qt.AlignVCenter
            text: option.glyph
            fill: option.powered ? 1 : 0
            font.pixelSize: 18
            color: option.powered ? recorder.cAccent : recorder.cSubtext
        }

        RLabel {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: option.label
            font.pixelSize: 13
            weightAxis: 460
            color: recorder.cText
            elide: Text.ElideRight
        }

        Shared.ConnectivityToggle {
            Layout.alignment: Qt.AlignVCenter
            tone: ({ accent: recorder.cAccent, onAccent: recorder.cOnAccent })
            powered: option.powered
            Accessible.name: option.label
            onClicked: option.toggled()
        }
    }

    // ========================================================
    // MAIN CONTENT LAYOUT (14px margins matching Control Center)
    // ========================================================
    ColumnLayout {
        id: mainCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 14
        spacing: 10

        // 1. Header Row (no duplicate folder icon)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            spacing: 10

            CircleGlyphButton {
                Layout.alignment: Qt.AlignVCenter
                size: 32
                glyphSize: 16
                glyph: "arrow_back"
                accessibleName: "Back"
                onTriggered: root.navigateBack()
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                RLabel {
                    Layout.fillWidth: true
                    text: "Screen Recorder"
                    font.pixelSize: 16
                    weightAxis: 540
                    color: recorder.cText
                    elide: Text.ElideRight
                }

                RLabel {
                    Layout.fillWidth: true
                    text: recorder.isRecording
                        ? (recorder.isPaused ? "Paused · " : "Recording · ") + recorder.formatTime(root.screenRecordSeconds)
                        : recorder.pendingRecording
                            ? "Draft ready to save"
                            : actionProcess.running
                                ? "Finalizing recording…"
                                : (recorder.freeSpace !== "" ? "Ready · " + recorder.freeSpace : "Ready")
                    font.pixelSize: 12
                    weightAxis: 430
                    tabular: true
                    color: recorder.isRecording ? recorder.liveColor : recorder.cSubtext
                    elide: Text.ElideRight
                }
            }

            CircleGlyphButton {
                visible: recorder.isRecording
                Layout.alignment: Qt.AlignVCenter
                size: 32
                glyphSize: 16
                glyph: recorder.isPaused ? "play_arrow" : "pause"
                filled: true
                btnEnabled: !recorder.busy
                accessibleName: recorder.isPaused ? "Resume recording" : "Pause recording"
                onTriggered: root.togglePauseRecording()
            }
        }

        // 2A. Idle Capture Tiles (Record Screen & Record Area only)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            visible: !recorder.isRecording && recorder.pendingRecording === null
            spacing: 8

            RecordTile {
                glyph: "videocam"
                title: "Record Screen"
                subtitle: actionProcess.running ? "Finalizing…" : "Full display"
                primaryBadge: true
                tileEnabled: !recorder.busy
                onTriggered: root.startRecording(false)
            }

            RecordTile {
                glyph: "crop_free"
                title: "Record Area"
                subtitle: "Select region"
                primaryBadge: false
                tileEnabled: !recorder.busy
                onTriggered: root.startRecording(true)
            }
        }

        // 2B. Live Recording Control Card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: liveCol.implicitHeight + 28
            visible: recorder.isRecording
            radius: 16
            color: recorder.cCardBg

            ColumnLayout {
                id: liveCol
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        width: 10
                        height: 10
                        radius: 5
                        color: recorder.liveColor

                        SequentialAnimation on opacity {
                            running: recorder.isRecording && !recorder.isPaused
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: 600; easing.type: Easing.InOutQuad }
                            NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                        }
                    }

                    RLabel {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: recorder.isPaused ? "Capture paused" : "Capturing screen"
                        font.pixelSize: 13
                        weightAxis: 520
                    }

                    RLabel {
                        Layout.alignment: Qt.AlignVCenter
                        text: recorder.formatTime(root.screenRecordSeconds)
                        font.pixelSize: 20
                        weightAxis: 600
                        tabular: true
                        color: recorder.liveColor
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ActionPillButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        glyph: "stop"
                        text: "Review draft"
                        enabled: !recorder.busy
                        onClicked: recorder.captureAction("--stop-only")
                    }

                    ActionPillButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        glyph: "stop_circle"
                        text: "Stop & save"
                        filled: true
                        activeBg: recorder.cError
                        activeFgColor: "#101014"
                        enabled: !recorder.busy
                        onClicked: recorder.captureAction("--stop")
                    }
                }
            }
        }

        // 2C. Pending Draft Card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: draftColumn.implicitHeight + 28
            visible: recorder.pendingRecording !== null
            radius: 16
            color: recorder.cCardBg

            ColumnLayout {
                id: draftColumn
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ClippingRectangle {
                        Layout.preferredWidth: 64
                        Layout.preferredHeight: 40
                        radius: 8
                        color: Matus.Theming.surfaceContainerLowest
                        visible: Boolean(recorder.pendingRecording?.thumb)

                        Image {
                            anchors.fill: parent
                            source: recorder.pendingRecording?.thumb ? "file://" + recorder.pendingRecording.thumb : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RLabel {
                            Layout.fillWidth: true
                            text: "Keep this recording?"
                            font.pixelSize: 14
                            weightAxis: 540
                        }

                        RLabel {
                            Layout.fillWidth: true
                            text: {
                                const p = recorder.pendingRecording;
                                if (!p) return "Save it to Videos or discard this draft.";
                                const parts = [
                                    p.duration > 0 ? recorder.formatTime(p.duration) : "",
                                    recorder.humanSize(p.size)
                                ].filter(x => x !== "");
                                return parts.length ? parts.join(" · ") + " · Ready to save" : "Save it to Videos or discard this draft.";
                            }
                            font.pixelSize: 11
                            tabular: true
                            color: recorder.cSubtext
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ActionPillButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        glyph: "delete"
                        text: "Discard"
                        enabled: !recorder.busy
                        onClicked: recorder.captureAction("--discard-pending")
                    }

                    ActionPillButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        glyph: "save"
                        text: "Save recording"
                        filled: true
                        enabled: !recorder.busy
                        onClicked: recorder.captureAction("--save-pending")
                    }
                }
            }
        }

        // 3. Audio & DND Settings Card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: optionRows.implicitHeight + 12
            radius: 16
            color: recorder.cCardBg

            ColumnLayout {
                id: optionRows
                anchors.fill: parent
                anchors.topMargin: 6
                anchors.bottomMargin: 6
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 0

                OptionRow {
                    enabled: !recorder.isRecording && !recorder.busy
                    label: "Device audio"
                    glyph: root.recSoundEnabled ? "volume_up" : "volume_off"
                    powered: root.recSoundEnabled
                    onToggled: root.recSoundEnabled = !root.recSoundEnabled
                }

                Separator {}

                OptionRow {
                    enabled: !recorder.isRecording && !recorder.busy
                    label: "Microphone"
                    glyph: root.recAudioEnabled ? "mic" : "mic_off"
                    powered: root.recAudioEnabled
                    onToggled: root.recAudioEnabled = !root.recAudioEnabled
                }

                Separator {}

                OptionRow {
                    label: "Do not disturb"
                    glyph: root.dndEnabled ? "notifications_off" : "notifications"
                    powered: root.dndEnabled
                    onToggled: root.toggleDnd()
                }
            }
        }

        // 4. Last Recording / Videos Folder Card (single folder button location)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: recorder.lastRecording ? 68 : 44
            radius: 16
            color: recorder.cCardBg

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 10
                anchors.bottomMargin: 10
                spacing: 10
                visible: recorder.lastRecording !== null

                ClippingRectangle {
                    id: thumbBox
                    Layout.preferredWidth: 74
                    Layout.preferredHeight: 48
                    radius: 9
                    color: Matus.Theming.surfaceContainerLowest

                    Image {
                        id: thumbnail
                        anchors.fill: parent
                        source: recorder.lastRecording?.thumb ? "file://" + recorder.lastRecording.thumb : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Matus.MatusIcon {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        visible: thumbnail.status !== Image.Ready
                        text: "movie"
                        font.pixelSize: 20
                        color: recorder.cSubtext
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.alpha("#000000", thumbTap.containsMouse ? 0.35 : 0.0)
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Matus.MatusIcon {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "play_arrow"
                            fill: 1
                            font.pixelSize: 22
                            color: "#ffffff"
                            opacity: thumbTap.containsMouse ? 0.95 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 110 } }
                        }
                    }

                    MouseArea {
                        id: thumbTap
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: recorder.playVideo(recorder.lastRecording?.path)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2

                    RLabel {
                        Layout.fillWidth: true
                        text: recorder.lastRecording?.name ?? ""
                        font.pixelSize: 12
                        weightAxis: 520
                        color: recorder.cText
                        elide: Text.ElideMiddle
                    }

                    RLabel {
                        Layout.fillWidth: true
                        text: {
                            const file = recorder.lastRecording;
                            if (!file) return "";
                            return [
                                file.duration > 0 ? recorder.formatTime(file.duration) : "",
                                recorder.humanSize(file.size),
                                file.mtime > 0 ? Qt.formatDateTime(new Date(file.mtime * 1000), "dd MMM · hh:mm") : ""
                            ].filter(part => part !== "").join(" · ");
                        }
                        font.pixelSize: 11
                        tabular: true
                        color: recorder.cSubtext
                        elide: Text.ElideRight
                    }
                }

                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    CircleGlyphButton {
                        size: 30
                        glyphSize: 16
                        glyph: "play_arrow"
                        filled: true
                        accessibleName: "Play recording"
                        onTriggered: recorder.playVideo(recorder.lastRecording?.path)
                    }

                    CircleGlyphButton {
                        size: 30
                        glyphSize: 16
                        glyph: "folder_open"
                        accessibleName: "Show recording in file manager"
                        onTriggered: recorder.revealInFolder(recorder.lastRecording?.path)
                    }

                    CircleGlyphButton {
                        size: 30
                        glyphSize: 16
                        glyph: "delete"
                        btnEnabled: !deleteProcess.running
                        hoverBg: Qt.alpha(recorder.cError, 0.20)
                        glyphColor: recorder.cSubtext
                        hoverGlyphColor: recorder.cError
                        rippleTint: recorder.cError
                        accessibleName: "Delete recording"
                        onTriggered: recorder.deleteLastVideo()
                    }
                }
            }

            // Sleek compact row when no recordings exist (single folder button)
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 10
                visible: recorder.lastRecording === null

                Matus.MatusIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "movie"
                    font.pixelSize: 16
                    color: recorder.cSubtext
                }

                RLabel {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: actionProcess.running ? "Finalizing recording…" : "No recent recordings"
                    font.pixelSize: 12
                    color: recorder.cSubtext
                }

                CircleGlyphButton {
                    size: 30
                    glyphSize: 16
                    glyph: "folder_open"
                    glyphColor: recorder.cSubtext
                    hoverGlyphColor: recorder.cText
                    accessibleName: "Open Videos in file manager"
                    onTriggered: recorder.openFolder(recorder.videoFolder)
                }
            }
        }

        RLabel {
            Layout.fillWidth: true
            visible: recorder.recentError !== ""
            text: recorder.recentError
            font.pixelSize: 11
            weightAxis: 500
            color: recorder.cError
        }
    }
}
