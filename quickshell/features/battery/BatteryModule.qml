pragma ComponentBehavior: Bound

import "../../components" as Ui
import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import QtQuick.Controls
import Quickshell.Services.UPower
import "../.."
import "../../modules/matusnip" as Matus

Item {
    id: batteryModule
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    readonly property var tone: Theme.toneFor("battery")
    readonly property color paper: Theme.colors.bg
    readonly property color white: Theme.text
    readonly property color quiet: Theme.subtext
    readonly property color tileSurface: Matus.Theming.mix(
        Matus.Theming.surfaceContainerHighest,
        Matus.Theming.surfaceContainerHigh,
        0.55
    )
    readonly property int inset: 14

    property bool activityOpen: false
    property real activityProgress: 1
    property int activityDir: 1
    readonly property bool subpage: activityOpen

    onActivityOpenChanged: {
        activityDir = activityOpen ? 1 : -1;
        activityAnim.stop();
        activityProgress = 0;
        activityAnim.restart();
    }

    NumberAnimation {
        id: activityAnim
        target: batteryModule
        property: "activityProgress"
        from: 0
        to: 1
        duration: 150
        easing.type: Easing.OutCubic
    }

    readonly property int calculatedHeight: Math.ceil(mainCol.implicitHeight + 2 * inset)

    onVisibleChanged: {
        if (!visible && root.activeMode !== "battery") {
            batteryModule.activityOpen = false;
        }
    }

    Keys.onEscapePressed: (event) => {
        if (batteryModule.subpage) {
            batteryModule.activityOpen = false;
        } else {
            root.navigateBack();
        }
        event.accepted = true;
    }

    // UPower Service Integration
    readonly property var upowerDev: typeof UPower !== "undefined" ? UPower.displayDevice : null
    readonly property bool hasUPowerBattery: !!(upowerDev && upowerDev.ready && upowerDev.isPresent)
    readonly property bool hasUPowerState: hasUPowerBattery && upowerDev.state !== UPowerDevice.Unknown
    readonly property bool hasBatteryLevel: hasUPowerBattery || (telemetryReady && telemetryHasBattery)

    property bool telemetryReady: false
    property bool telemetryHasBattery: false
    property int rawBatteryLevel: 0
    property bool rawIsCharging: false
    property bool rawIsFull: false

    readonly property int batteryLevel: hasUPowerBattery
        ? Math.round(upowerDev.percentage * 100)
        : rawBatteryLevel

    readonly property bool isCharging: hasUPowerState
        ? (upowerDev.state === UPowerDevice.Charging)
        : rawIsCharging

    readonly property bool isFull: hasUPowerState
        ? upowerDev.state === UPowerDevice.FullyCharged
        : rawIsFull

    readonly property bool isOnAC: hasUPowerBattery && !UPower.onBattery

    readonly property color levelColor: hasBatteryLevel && batteryLevel <= 15 && !isCharging && !isOnAC
        ? Theme.error
        : batteryModule.tone.accent

    // Hardware Telemetry
    property real currentPowerW: 0.0
    property real voltageV: 0
    property real currentEnergyWh: 0
    property real fullEnergyWh: 0
    property int healthPercentage: -1
    property int cycles: -1
    property real designWh: 0
    property string timeRemainingStr: "Calculating..."
    property int chargeThreshold: 100
    property bool chargeThresholdSupported: false
    property bool chargeLimitPending: false
    property string chargeLimitMessage: ""
    property string pendingAction: ""
    property int refreshRate: 144
    property bool refreshRateSupported: false
    property string activeProfile: ""
    property var topDrainers: []
    property int uptime: -1
    property int awake: -1

    // Keep the displayed split consistent with the total uptime.
    readonly property int suspended: uptime - awake
    readonly property int displaySuspended: awake < 60 || suspended < 60 ? suspended
        : (Math.floor(uptime / 60) - Math.floor(awake / 60)) * 60

    function duration(seconds) {
        if (uptime < 0 || seconds < 0) return "—";
        if (seconds < 60) return seconds + "s";
        const hours = Math.floor(seconds / 3600);
        return (hours ? hours + "h " : "") + Math.floor(seconds / 60) % 60 + "m";
    }

    component Readout: BatteryLabel {
        font.family: Theme.fontFamilyNerd
        font.pixelSize: 12
        tabular: true
    }

    // ========================================================
    // BACKEND PROCESSES & ON-DEMAND POLLING
    // ========================================================
    readonly property string scriptPath: NotchConfig.scriptsDir + "/battery_telemetry.py"

    Process {
        id: telemetryPoller
        running: false
        command: ["python3", batteryModule.scriptPath, "telemetry"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!this.text || this.text.trim() === "") return;
                try {
                    const data = JSON.parse(this.text.trim());
                    if (typeof root !== "undefined") root.cachedBatteryTelemetry = data;
                    batteryModule.applyTelemetry(data);
                } catch (e) {
                    console.warn("[BatteryModule] Telemetry parse error:", e);
                }
            }
        }
    }

    Process {
        id: profileChecker
        running: false
        command: ["sh", "-c", "powerprofilesctl get 2>/dev/null || echo 'balanced'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim();
                if (p !== "") batteryModule.activeProfile = p;
            }
        }
    }

    Process {
        id: actionRunner
        running: false
        onExited: {
            if (batteryModule.pendingAction === "set_threshold")
                batteryModule.chargeLimitPending = false;
            batteryModule.pendingAction = "";
            telemetryPoller.running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (batteryModule.pendingAction !== "set_threshold" || !this.text.trim()) return;
                try {
                    const result = JSON.parse(this.text.trim());
                    if (result.status === "ok") {
                        batteryModule.chargeThreshold = result.chargeThreshold;
                        batteryModule.chargeThresholdSupported = true;
                        batteryModule.chargeLimitMessage = "";
                    } else {
                        batteryModule.chargeLimitMessage = result.message || "Could not change charge limit";
                    }
                } catch (error) {
                    batteryModule.chargeLimitMessage = "Could not read charge limit result";
                }
            }
        }
    }

    function runTelemetryAction(cmdArgs) {
        if (actionRunner.running) return;
        pendingAction = cmdArgs.length ? cmdArgs[0] : "";
        actionRunner.command = ["python3", batteryModule.scriptPath].concat(cmdArgs);
        actionRunner.running = true;
    }

    function toggleRefreshRate() {
        runTelemetryAction(["toggle_hz"]);
    }

    function toggleChargeThreshold() {
        if (!chargeThresholdSupported || chargeLimitPending || actionRunner.running) return;
        const next = (batteryModule.chargeThreshold === 80) ? 100 : 80;
        chargeLimitPending = true;
        chargeLimitMessage = "";
        runTelemetryAction(["set_threshold", next.toString()]);
    }

    function setPowerProfile(profileName) {
        batteryModule.activeProfile = profileName;
        Quickshell.execDetached(["powerprofilesctl", "set", profileName]);
    }

    function applyTelemetry(data) {
        if (!data) return;
        batteryModule.telemetryHasBattery = data.status !== "AC Connected";
        if (data.percentage !== undefined) batteryModule.rawBatteryLevel = data.percentage;
        if (data.isCharging !== undefined) batteryModule.rawIsCharging = !!data.isCharging;
        if (data.isFull !== undefined) batteryModule.rawIsFull = !!data.isFull;
        if (data.powerW !== undefined) batteryModule.currentPowerW = data.powerW;
        if (data.voltageV !== undefined) batteryModule.voltageV = data.voltageV;
        if (data.health !== undefined) batteryModule.healthPercentage = Math.min(100, Math.max(-1, data.health));
        batteryModule.cycles = data.cycles ?? -1;
        batteryModule.designWh = data.designWh ?? 0;
        if (data.currentEnergyWh !== undefined) batteryModule.currentEnergyWh = data.currentEnergyWh;
        if (data.fullEnergyWh !== undefined) batteryModule.fullEnergyWh = data.fullEnergyWh;
        if (data.timeStr !== undefined) batteryModule.timeRemainingStr = data.timeStr;
        if (data.chargeThreshold !== undefined) batteryModule.chargeThreshold = data.chargeThreshold;
        if (data.chargeThresholdSupported !== undefined) batteryModule.chargeThresholdSupported = !!data.chargeThresholdSupported;
        if (data.refreshRate !== undefined) batteryModule.refreshRate = data.refreshRate;
        if (data.refreshRateSupported !== undefined) batteryModule.refreshRateSupported = !!data.refreshRateSupported;
        if (Array.isArray(data.topDrainers)) batteryModule.topDrainers = data.topDrainers;
        uptime = data.uptimeSeconds ?? -1;
        awake = data.awakeSeconds ?? -1;
        telemetryReady = true;
    }

    function pollAll() {
        if (!telemetryPoller.running) telemetryPoller.running = true;
        if (!profileChecker.running) profileChecker.running = true;
    }

    Timer {
        interval: 3000
        running: root.activeMode === "battery"
        repeat: true
        triggeredOnStart: true
        onTriggered: batteryModule.pollAll()
    }

    Timer {
        interval: 5000
        running: batteryModule.chargeLimitMessage !== ""
        repeat: false
        onTriggered: batteryModule.chargeLimitMessage = ""
    }

    Component.onCompleted: {
        if (typeof root !== "undefined" && root.cachedBatteryTelemetry) {
            batteryModule.applyTelemetry(root.cachedBatteryTelemetry);
        }
        batteryModule.pollAll();
    }

    readonly property string powerState: {
        if (!hasBatteryLevel) return telemetryReady ? "AC power" : "Reading battery";
        if (isCharging) return "Charging";
        if (isFull) return "Fully charged";
        return isOnAC ? "Plugged in" : "On battery";
    }

    readonly property string batteryStatus: {
        if (!hasBatteryLevel) return telemetryReady ? "No battery detected" : "";
        if (isCharging && chargeThresholdSupported && chargeThreshold < 100) {
            if (batteryLevel >= chargeThreshold) return "Charge limit reached";
            if (fullEnergyWh > 0 && currentPowerW > 0) {
                const targetWh = fullEnergyWh * chargeThreshold / 100;
                const minutes = Math.max(1, Math.ceil(60 * (targetWh - currentEnergyWh) / currentPowerW));
                const hours = Math.floor(minutes / 60);
                return (hours > 0 ? hours + "h " : "") + minutes % 60 + "m to " + chargeThreshold + "%";
            }
            return "Charging to " + chargeThreshold + "%";
        }
        if (isFull) return "Connected to power";
        if (isOnAC) {
            if (chargeThresholdSupported && chargeThreshold < 100 && batteryLevel >= chargeThreshold)
                return "Charge limit reached";
            return "On external power";
        }
        if (/until full|remaining/.test(timeRemainingStr)) return timeRemainingStr;
        return currentPowerW > 0.2 ? currentPowerW.toFixed(1) + " W draw" : "Estimating available time";
    }

    function drainerGlyph(name) {
        const n = String(name || "").toLowerCase();
        if (n.includes("zen") || n.includes("firefox") || n.includes("chrome") || n.includes("brave")) return "public";
        if (n.includes("discord") || n.includes("vesktop") || n.includes("telegram")) return "forum";
        if (n.includes("kitty") || n.includes("terminal") || n.includes("zsh") || n.includes("bash")) return "terminal";
        if (n.includes("code") || n.includes("zed") || n.includes("neovim") || n.includes("java")) return "code";
        if (n.includes("spotify") || n.includes("music") || n.includes("vlc") || n.includes("mpv")) return "music_note";
        if (n.includes("steam")) return "sports_esports";
        if (n.includes("obs")) return "videocam";
        return "memory";
    }

    // ========================================================
    // SHARED TYPOGRAPHY & SURFACE PRIMITIVES (MusicModule parity)
    // ========================================================
    component BatteryLabel: Text {
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: Font.Normal
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: batteryModule.white
    }

    component CircleAction: Matus.MatusIconButton {
        property string glyph
        property string label
        buttonSize: 32
        iconName: glyph
        iconSize: 17
        flat: true
        hoverColor: Qt.alpha(batteryModule.tone.accent, 0.22)
        iconColor: batteryModule.tone.accent
        Accessible.name: label
    }

    property int hours: 6
    property var history: []
    property double now: Date.now() / 1000
    readonly property bool measured: telemetryReady && hasBatteryLevel
    readonly property bool hasHistory: hasBatteryLevel && history.length > 0 && history.some(point => point[1] !== null)
    readonly property int columns: 60
    readonly property var levels: {
        const result = [];
        let index = 0, value = -1;
        for (let i = 0; i < columns; i++) {
            const at = sampleTime(i);
            while (index < history.length && history[index][0] <= at) {
                value = history[index][1] ?? -1;
                index++;
            }
            // Do not connect separate UPower sessions.
            if (index < history.length && history[index][1] === null) value = -1;
            result.push(i === columns - 1 ? batteryLevel : value);
        }
        return result;
    }
    function sampleTime(index) {
        return now - hours * 3600 * (1 - index / (columns - 1));
    }
    function clockText(index) {
        return Qt.formatTime(new Date(sampleTime(index) * 1000), "h:mm AP");
    }
    Process {
        id: historyReader
        command: ["python3", batteryModule.scriptPath, "history"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!this.text.trim()) return;
                try {
                    batteryModule.history = JSON.parse(this.text);
                    batteryModule.now = Date.now() / 1000;
                } catch (error) {
                    console.warn("Battery history unavailable", error);
                }
            }
        }
    }
    Timer {
        running: root.activeMode === "battery"
        triggeredOnStart: true
        repeat: true
        interval: 60000
        onTriggered: if (!historyReader.running) historyReader.running = true
    }

    component Stat: ColumnLayout {
        id: stat
        required property string caption
        property string detail: ""
        HoverHandler { id: infoHover }
        ToolTip.visible: infoHover.hovered && detail !== ""
        ToolTip.delay: 300
        ToolTip.text: detail
        required property string value
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 3
        BatteryLabel {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: stat.value
            font.pixelSize: 15
            tabular: true
        }
        BatteryLabel {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: stat.caption
            font.pixelSize: 11
            color: batteryModule.quiet
        }
    }

    component Setting: AbstractButton {
        id: setting
        required property string glyph
        required property string value
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        hoverEnabled: true
        padding: 0
        opacity: enabled ? 1 : 0.48
        Accessible.name: text + ", " + value
        HoverHandler { cursorShape: setting.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
        background: Rectangle {
            radius: ButtonShape.radius(height, setting.down, false)
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            color: Qt.alpha(Theme.text, setting.down ? 0.12 : setting.hovered || setting.visualFocus ? 0.06 : 0)
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        contentItem: Item {
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10
                Ui.MaterialSymbol { text: setting.glyph; iconSize: 17; color: batteryModule.quiet }
                BatteryLabel { text: setting.text; Layout.fillWidth: true; font.pixelSize: 13 }
                BatteryLabel { text: setting.value; color: batteryModule.tone.accent; tabular: true }
                Ui.MaterialSymbol { text: "swap_horiz"; iconSize: 15; color: batteryModule.quiet }
            }
        }
    }

    ColumnLayout {
        id: mainCol
        x: batteryModule.inset
        y: batteryModule.inset
        width: parent.width - 2 * batteryModule.inset
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            CircleAction {
                glyph: "arrow_back"
                label: batteryModule.activityOpen ? "Back to battery" : "Back"
                onClicked: {
                    if (batteryModule.activityOpen) batteryModule.activityOpen = false;
                    else root.navigateBack();
                }
            }
            BatteryLabel {
                Layout.fillWidth: true
                text: batteryModule.activityOpen ? "Battery activity" : "Power & battery"
                font.pixelSize: 18
            }
            AbstractButton {
                id: activityButton
                visible: !batteryModule.activityOpen
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                padding: 0
                hoverEnabled: true
                Accessible.name: "Battery activity"
                ToolTip.text: "Battery activity"
                ToolTip.visible: hovered && !down
                ToolTip.delay: 450
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: batteryModule.activityOpen = true
                background: Rectangle {
                    radius: ButtonShape.radius(height, activityButton.down, false)
                    Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    color: activityButton.hovered || activityButton.visualFocus
                        ? Qt.alpha(batteryModule.tone.accent, 0.20) : "transparent"
                    border.width: activityButton.hovered || activityButton.visualFocus ? 1 : 0
                    border.color: Qt.alpha(batteryModule.tone.accent, 0.42)
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Item {
                    id: pulseGlyph
                    property real hoverP: activityButton.hovered || activityButton.visualFocus ? 1 : 0
                    Behavior on hoverP { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Item {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        scale: activityButton.down ? 0.88 : (1 + 0.08 * pulseGlyph.hoverP)
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        // Subtle horizontal baseline tick marks
                        Rectangle {
                            x: 1.5
                            y: 9.2
                            width: 15
                            height: 1
                            radius: 0.5
                            color: Qt.alpha(batteryModule.tone.accent, 0.18 + 0.14 * pulseGlyph.hoverP)
                        }

                        // Crisp GPU-vector power-activity ECG pulse line
                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: batteryModule.tone.accent
                                strokeWidth: 1.65
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                fillColor: "transparent"
                                startX: 1.6; startY: 9.7
                                PathLine { x: 4.9; y: 9.7 }
                                PathLine { x: 7.0; y: 4.2 - 1.0 * pulseGlyph.hoverP }
                                PathLine { x: 10.1; y: 13.8 + 0.8 * pulseGlyph.hoverP }
                                PathLine { x: 12.6; y: 7.2 - 0.8 * pulseGlyph.hoverP }
                                PathLine { x: 14.0; y: 9.7 }
                                PathLine { x: 16.4; y: 9.7 }
                            }
                        }

                        // Crisp circular accent dot riding gently above the primary peak on hover
                        Shape {
                            anchors.fill: parent
                            opacity: pulseGlyph.hoverP
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: 0
                                fillColor: batteryModule.white
                                PathAngleArc {
                                    centerX: 7.0
                                    centerY: 3.2 - 1.0 * pulseGlyph.hoverP
                                    radiusX: 1.15
                                    radiusY: 1.15
                                    startAngle: 0
                                    sweepAngle: 360
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: !batteryModule.activityOpen
            opacity: batteryModule.activityProgress
            transform: Translate { x: (1 - batteryModule.activityProgress) * 8 * batteryModule.activityDir }
            Layout.preferredHeight: batteryModule.hasBatteryLevel || !batteryModule.telemetryReady ? 206 : 132
            color: Theme.glassLow
            radius: 16

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    BatteryLabel {
                        text: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : "AC"
                        font.pixelSize: 38
                        color: batteryModule.levelColor
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        BatteryLabel {
                            text: batteryModule.powerState
                            font.pixelSize: 14
                        }
                        BatteryLabel {
                            Layout.fillWidth: true
                            text: batteryModule.batteryStatus
                            color: batteryModule.quiet
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    Rectangle {
                        visible: batteryModule.hasHistory
                        Layout.preferredWidth: 84
                        Layout.preferredHeight: 32
                        radius: 11
                        color: Theme.glassLow
                        Rectangle {
                            x: batteryModule.hours === 6 ? 3 : 42
                            y: 3
                            width: 39
                            height: 26
                            radius: 8
                            color: batteryModule.tileSurface
                            Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }
                        Row {
                            anchors.centerIn: parent
                            Repeater {
                                model: [6, 24]
                                delegate: AbstractButton {
                                    id: period
                                    required property int modelData
                                    width: 39
                                    height: 32
                                    padding: 0
                                    Accessible.name: "Last " + modelData + " hours"
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    background: null
                                    contentItem: BatteryLabel {
                                        text: period.modelData + "h"
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        color: batteryModule.hours === period.modelData ? batteryModule.white : batteryModule.quiet
                                        font.pixelSize: 11
                                    }
                                    onClicked: batteryModule.hours = modelData
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: batteryModule.hasBatteryLevel && !batteryModule.hasHistory
                    spacing: 6
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 10
                        radius: 5
                        color: batteryModule.tileSurface
                        Rectangle {
                            height: parent.height
                            width: parent.width * batteryModule.batteryLevel / 100
                            radius: 5
                            color: batteryModule.levelColor
                        }
                    }
                    BatteryLabel {
                        text: historyReader.running ? "Reading charge history…" : "Charge history unavailable"
                        color: batteryModule.quiet
                    }
                }
                Item {
                    id: chart
                    visible: batteryModule.hasHistory
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    readonly property int selected: pointer.containsMouse
                        ? Math.min(batteryModule.columns - 1, Math.max(0, Math.floor(pointer.mouseX / width * batteryModule.columns))) : -1
                    Repeater {
                        model: batteryModule.columns
                        delegate: Rectangle {
                            required property int index
                            readonly property real step: chart.width / batteryModule.columns
                            readonly property int level: batteryModule.levels[index] ?? -1
                            x: Math.round(index * step)
                            width: Math.max(2, Math.round((index + 1) * step) - x - 2)
                            height: level < 0 ? 1 : Math.max(3, Math.round((chart.height - 18) * level / 100))
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 18
                            radius: 2
                            color: chart.selected === index ? batteryModule.white : level < 0
                                ? Qt.alpha(Theme.text, 0.18) : level <= 15 ? Theme.error : batteryModule.tone.accent
                            opacity: chart.selected < 0 || chart.selected === index ? 1 : 0.48
                            Behavior on opacity { NumberAnimation { duration: 100 } }
                        }
                    }
                    RowLayout {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        Repeater {
                            model: 5
                            delegate: BatteryLabel {
                                required property int index
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                horizontalAlignment: index === 0 ? Text.AlignLeft : index === 4 ? Text.AlignRight : Text.AlignHCenter
                                text: index === 4 ? "Now" : batteryModule.clockText(index * (batteryModule.columns - 1) / 4)
                                font.pixelSize: 10
                                color: batteryModule.quiet
                            }
                        }
                    }
                    MouseArea {
                        id: pointer
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }
                    Rectangle {
                        visible: chart.selected >= 0
                        x: Math.max(0, Math.min(chart.width - width, pointer.mouseX - width / 2))
                        width: reading.implicitWidth + 16
                        height: 23
                        radius: 7
                        color: batteryModule.white
                        BatteryLabel {
                            id: reading
                            anchors.centerIn: parent
                            text: batteryModule.clockText(chart.selected) + "   " + (batteryModule.levels[chart.selected] >= 0 ? batteryModule.levels[chart.selected] + "%" : "No data")
                            font.pixelSize: 11
                            color: batteryModule.paper
                            tabular: true
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(Theme.text, 0.09) }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Stat { caption: "Health"; value: batteryModule.measured && batteryModule.healthPercentage >= 0 ? batteryModule.healthPercentage + "%" : "—" }
                    Stat { caption: batteryModule.isCharging ? "Charge rate" : "Power draw"; value: batteryModule.measured ? batteryModule.currentPowerW.toFixed(1) + " W" : "—" }
                    Stat {
                        caption: "Stored"
                        value: batteryModule.measured ? batteryModule.currentEnergyWh.toFixed(1) + " Wh" : "—"
                        detail: !batteryModule.measured ? "" : "Full capacity  " + batteryModule.fullEnergyWh.toFixed(1) + " Wh"
                            + (batteryModule.designWh > 0 ? "\nDesign capacity  " + batteryModule.designWh.toFixed(1) + " Wh" : "")
                            + "\nVoltage  " + batteryModule.voltageV.toFixed(1) + " V"
                    }
                    Stat { caption: "Cycles"; value: batteryModule.measured && batteryModule.cycles >= 0 ? String(batteryModule.cycles) : "—" }
                }
            }
        }

        ColumnLayout {
            visible: !batteryModule.activityOpen
            opacity: batteryModule.activityProgress
            transform: Translate { x: (1 - batteryModule.activityProgress) * 8 * batteryModule.activityDir }
            Layout.fillWidth: true
            spacing: 8
            BatteryLabel { text: "Power mode"; color: batteryModule.quiet }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 13
                color: Theme.glassLow
                readonly property var profiles: ["power-saver", "balanced", "performance"]
                readonly property int selection: profiles.indexOf(batteryModule.activeProfile)
                id: modes
                Rectangle {
                    visible: modes.selection >= 0
                    width: (parent.width - 8) / 3
                    height: 32
                    x: 4 + Math.max(0, modes.selection) * width
                    y: 4
                    radius: ButtonShape.selected(height)
                    color: batteryModule.tone.accent
                    Behavior on x { enabled: modes.visible; Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                }
                Row {
                    anchors.fill: parent
                    anchors.margins: 4
                    Repeater {
                        model: modes.profiles
                        delegate: AbstractButton {
                            id: mode
                            required property string modelData
                            required property int index
                            readonly property color ink: index === modes.selection ? batteryModule.tone.onAccent : batteryModule.white
                            width: (modes.width - 8) / 3
                            height: 32
                            padding: 0
                            hoverEnabled: true
                            Accessible.name: ["Saver", "Balanced", "Performance"][index]
                            Accessible.role: Accessible.RadioButton
                            Accessible.checked: index === modes.selection
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            background: Rectangle {
                                radius: ButtonShape.radius(height, mode.down, mode.index === modes.selection)
                                color: Qt.alpha(mode.index === modes.selection ? batteryModule.tone.onAccent : Theme.text, ButtonShape.state(mode.down, mode.hovered || mode.visualFocus))
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }
                            contentItem: Item {
                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Ui.MaterialSymbol {
                                        text: ["eco", "waves", "rocket_launch"][mode.index]
                                        iconSize: 15
                                        color: mode.ink
                                    }
                                    BatteryLabel { text: mode.Accessible.name; color: mode.ink }
                                }
                            }
                            onClicked: if (index !== modes.selection) batteryModule.setPowerProfile(modelData)
                        }
                    }
                }
            }
        }

        ColumnLayout {
            visible: batteryModule.activityOpen
            opacity: batteryModule.activityProgress
            transform: Translate { x: (1 - batteryModule.activityProgress) * 8 * batteryModule.activityDir }
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                BatteryLabel { text: "Since boot"; color: batteryModule.quiet; Layout.fillWidth: true }
                Readout { text: batteryModule.duration(batteryModule.uptime) }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 7
                radius: 2
                color: batteryModule.tileSurface
                Rectangle {
                    width: Math.round(parent.width * batteryModule.awake / Math.max(1, batteryModule.uptime))
                    height: parent.height
                    radius: 2
                    color: batteryModule.tone.accent
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 20
                Repeater {
                    model: ["Awake", "Suspended"]
                    delegate: RowLayout {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 7
                        Ui.MaterialSymbol {
                            text: index ? "bedtime" : "light_mode"
                            iconSize: 15
                            color: index ? batteryModule.quiet : batteryModule.tone.accent
                        }
                        BatteryLabel {
                            Layout.fillWidth: true
                            text: modelData
                            color: batteryModule.quiet
                        }
                        Readout {
                            text: batteryModule.duration(index ? batteryModule.displaySuspended : batteryModule.awake)
                        }
                    }
                }
            }
            Rectangle {
                Layout.topMargin: 5
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.alpha(Theme.text, 0.12)
            }
            RowLayout {
                Layout.fillWidth: true
                BatteryLabel { text: "Process"; Layout.fillWidth: true; color: batteryModule.quiet }
                BatteryLabel { text: "Avg. CPU"; color: batteryModule.quiet }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: batteryModule.activityOpen ? batteryModule.topDrainers : []
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        spacing: 10
                        Ui.MaterialSymbol {
                            text: batteryModule.drainerGlyph(modelData.name)
                            iconSize: 16
                            color: batteryModule.tone.accent
                        }
                        BatteryLabel {
                            text: modelData.name
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: 13
                        }
                        Readout {
                            text: modelData.cpu
                            color: batteryModule.tone.accent
                        }
                    }
                }
                BatteryLabel {
                    visible: !batteryModule.topDrainers.length
                    Layout.preferredHeight: 32
                    text: batteryModule.telemetryReady ? "No processes reported" : "Reading processes…"
                    color: batteryModule.quiet
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                color: Theme.glassLow
                radius: 14
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 0
                    Setting {
                        glyph: "battery_charging_80"
                        text: "Charge limit"
                        value: batteryModule.chargeLimitPending ? "Applying…" : batteryModule.chargeThresholdSupported ? batteryModule.chargeThreshold + "%" : "Unavailable"
                        enabled: batteryModule.chargeThresholdSupported && !actionRunner.running
                        onClicked: batteryModule.toggleChargeThreshold()
                    }
                    Setting {
                        glyph: "speed"
                        text: "Display refresh rate"
                        value: batteryModule.refreshRateSupported ? batteryModule.refreshRate + " Hz" : "Unavailable"
                        enabled: batteryModule.refreshRateSupported && !actionRunner.running
                        onClicked: batteryModule.toggleRefreshRate()
                    }
                }
            }
            BatteryLabel {
                Layout.fillWidth: true
                visible: text !== ""
                text: batteryModule.chargeLimitMessage
                color: Theme.error
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
    }
}
