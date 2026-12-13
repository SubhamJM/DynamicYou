pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "matusctrl" as MatusCtrl
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.UPower
import "../"
import "matusnip" as Matus

Item {
    id: batteryModule
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    readonly property var tone: Theme.toneFor("battery")
    readonly property color paper: Theme.m3.surface
    readonly property color white: Theme.text
    readonly property color quiet: Theme.subtext
    readonly property color tileSurface: Matus.Theming.mix(
        Matus.Theming.surfaceContainerHighest,
        Matus.Theming.surfaceContainerHigh,
        0.55
    )
    readonly property int inset: 14

    property bool activityOpen: false
    readonly property bool subpage: activityOpen

    readonly property int calculatedHeight: {
        const base = subpage ? Math.ceil(secondaryCol.implicitHeight + 2 * inset)
            : Math.ceil(mainCol.implicitHeight + mainCol.y + inset);
        return subpage ? Math.max(320, base) : base;
    }

    onVisibleChanged: {
        if (!visible && root.activeMode !== "battery") {
            batteryModule.activityOpen = false;
        }
    }

    Keys.onEscapePressed: (event) => {
        if (batteryModule.subpage) {
            batteryModule.activityOpen = false;
        } else {
            root.collapseToIdle();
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
    property int rawBatteryLevel: 98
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

    readonly property color onLevelColor: hasBatteryLevel && batteryLevel <= 15 && !isCharging && !isOnAC
        ? (Theme.m3.on_error ?? "#101014")
        : batteryModule.tone.onAccent

    // Hardware Telemetry
    property real currentPowerW: 0.0
    property real voltageV: 12.0
    property real currentEnergyWh: 37.7
    property real fullEnergyWh: 38.9
    property int healthPercentage: 87
    property string timeRemainingStr: "Calculating..."
    property int chargeThreshold: 100
    property bool chargeThresholdSupported: false
    property bool chargeLimitPending: false
    property string chargeLimitMessage: ""
    property string pendingAction: ""
    property int refreshRate: 144
    property int kbdBacklight: 0
    property bool refreshRateSupported: false
    property bool kbdBacklightSupported: false
    property string activeProfile: ""
    property var topDrainers: []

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

    function toggleKbdBacklight() {
        runTelemetryAction(["toggle_kbd"]);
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
        if (data.health !== undefined) batteryModule.healthPercentage = Math.min(100, Math.max(0, data.health));
        if (data.currentEnergyWh !== undefined) batteryModule.currentEnergyWh = data.currentEnergyWh;
        if (data.fullEnergyWh !== undefined) batteryModule.fullEnergyWh = data.fullEnergyWh;
        if (data.timeStr !== undefined) batteryModule.timeRemainingStr = data.timeStr;
        if (data.chargeThreshold !== undefined) batteryModule.chargeThreshold = data.chargeThreshold;
        if (data.chargeThresholdSupported !== undefined) batteryModule.chargeThresholdSupported = !!data.chargeThresholdSupported;
        if (data.refreshRate !== undefined) batteryModule.refreshRate = data.refreshRate;
        if (data.refreshRateSupported !== undefined) batteryModule.refreshRateSupported = !!data.refreshRateSupported;
        if (data.kbdBacklight !== undefined) batteryModule.kbdBacklight = data.kbdBacklight;
        if (data.kbdBacklightSupported !== undefined) batteryModule.kbdBacklightSupported = !!data.kbdBacklightSupported;
        if (Array.isArray(data.topDrainers)) batteryModule.topDrainers = data.topDrainers;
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
                return (hours > 0 ? hours + "h " : "") + minutes % 60 + "m to 80% cap";
            }
            return "Charging to 80% limit";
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

    readonly property string stateGlyph: {
        if (!hasBatteryLevel || isOnAC) return isCharging ? "bolt" : "power";
        if (activeProfile === "power-saver") return "eco";
        return "battery_std";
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
        property int weightAxis: 440
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": weightAxis })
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
        bgColor: batteryModule.tileSurface
        hoverColor: Qt.alpha(batteryModule.tone.accent, 0.22)
        iconColor: batteryModule.tone.accent
        Accessible.name: label
    }

    component Panel: Item {
        property bool shown: false
        width: batteryModule.width
        height: parent.height
        enabled: shown
        visible: opacity > 0.001
        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    component MetricRow: RowLayout {
        id: metric
        required property string title
        required property string value
        Layout.fillWidth: true
        spacing: 4
        BatteryLabel {
            Layout.fillWidth: true
            text: metric.title
            color: batteryModule.quiet
            font.pixelSize: 11
        }
        BatteryLabel {
            text: metric.value
            font.pixelSize: 12
            tabular: true
            weightAxis: 580
        }
    }

    component HardwareTile: MatusCtrl.MatusQuickTile {
        required property string explanation
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        Layout.preferredHeight: 50
        splitAction: false
        squareRadius: 11
        pressedRadius: 9
        hoverScale: 1
        nudgeY: 0
        opacity: enabled ? 1 : 0.5
        Accessible.role: Accessible.Button
        Accessible.name: title + ", " + subtitle
        Accessible.description: explanation
        Accessible.onPressAction: if (enabled) clicked()
    }

    Panel {
        id: primaryPanel
        shown: !batteryModule.subpage

        CircleAction {
            x: batteryModule.inset
            y: batteryModule.inset
            glyph: "arrow_back"
            label: "Back to Control Center"
            onClicked: root.switchMode("utility", true)
        }

        BatteryLabel {
            x: batteryModule.inset + 42
            y: batteryModule.inset
            height: 32
            verticalAlignment: Text.AlignVCenter
            text: "Power & battery"
            font.pixelSize: 17
            weightAxis: 590
        }

        MatusCtrl.MatusExpressiveButton {
            anchors.right: parent.right
            anchors.rightMargin: batteryModule.inset
            y: batteryModule.inset
            buttonHeight: 32
            fixedRounding: true
            fixedRadius: 10
            iconName: "monitoring"
            text: "Activity"
            Accessible.name: "Power activity"
            onClicked: batteryModule.activityOpen = true
        }

        // Main structured layout
        ColumnLayout {
            id: mainCol
            x: batteryModule.inset
            y: 59
            width: parent.width - 2 * batteryModule.inset
            spacing: 12

            // Horizontal ColorOS 17 Hero: Battery Vessel (Left) + Info Readout (Right)
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                spacing: 12

                // Left: Upright Frosted Battery Vessel
                Item {
                    id: vesselContainer
                    Layout.preferredWidth: 50
                    Layout.preferredHeight: 74
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        width: 18
                        height: 4
                        radius: 2
                        color: Qt.alpha(batteryModule.white, 0.30)
                    }

                    Rectangle {
                        id: vesselBody
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: 48
                        height: 68
                        radius: 9
                        color: Qt.alpha(batteryModule.white, 0.08)
                        border.width: 1
                        border.color: Qt.alpha(batteryModule.white, 0.16)

                        readonly property real fillLevel: batteryModule.hasBatteryLevel
                            ? Math.max(0, Math.min(1, batteryModule.batteryLevel / 100))
                            : 1.0

                        ClippingRectangle {
                            id: vesselInner
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 5
                            color: Qt.alpha(batteryModule.paper, 0.45)

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: Math.round(vesselInner.height * vesselBody.fillLevel)
                                color: batteryModule.levelColor
                                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            }

                            Rectangle {
                                visible: batteryModule.hasBatteryLevel && batteryModule.chargeThresholdSupported && batteryModule.chargeThreshold < 100 && batteryModule.batteryLevel !== batteryModule.chargeThreshold
                                anchors.left: parent.left
                                anchors.right: parent.right
                                y: Math.round(vesselInner.height * (1 - batteryModule.chargeThreshold / 100))
                                height: 1.5
                                color: Qt.alpha(batteryModule.white, 0.42)
                            }
                        }

                        Matus.MatusIcon {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 2
                            text: batteryModule.stateGlyph
                            font.pixelSize: 20
                            fill: 1
                            color: vesselBody.fillLevel >= 0.46
                                ? batteryModule.onLevelColor
                                : batteryModule.white
                        }
                    }
                }

                // Charge and status
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    BatteryLabel {
                        Layout.fillWidth: true
                        text: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : "AC"
                        font.pixelSize: 42
                        weightAxis: 680
                        tabular: true
                        font.letterSpacing: -1.2
                    }

                    BatteryLabel {
                        Layout.fillWidth: true
                        text: batteryModule.powerState
                        font.pixelSize: 15
                        weightAxis: 580
                        color: batteryModule.white
                        elide: Text.ElideRight
                    }

                    BatteryLabel {
                        Layout.fillWidth: true
                        text: batteryModule.batteryStatus
                        font.pixelSize: 12
                        weightAxis: 430
                        color: batteryModule.quiet
                        wrapMode: Text.WordWrap
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 72
                    color: Qt.alpha(batteryModule.white, 0.12)
                }
                ColumnLayout {
                    Layout.preferredWidth: 137
                    Layout.minimumWidth: 137
                    spacing: 6
                    readonly property bool ready: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                    MetricRow {
                        title: "Health"
                        value: parent.ready ? batteryModule.healthPercentage + "% · "
                            + (batteryModule.healthPercentage >= 80 ? "Good" : "Worn") : "—"
                    }
                    MetricRow {
                        title: batteryModule.isCharging ? "Charge rate" : "Power draw"
                        value: parent.ready ? Math.max(0, batteryModule.currentPowerW).toFixed(1) + " W" : "—"
                    }
                    MetricRow {
                        title: "Voltage"
                        value: parent.ready ? batteryModule.voltageV.toFixed(1) + " V" : "—"
                    }
                    MetricRow {
                        title: "Capacity"
                        value: parent.ready && batteryModule.fullEnergyWh > 0
                            ? batteryModule.fullEnergyWh.toFixed(1) + " Wh" : "—"
                    }
                }
            }

            // Sleek Energy Capacity Bar + Wh Endpoints
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    id: energyTrack
                    Layout.fillWidth: true
                    implicitHeight: 7
                    radius: 3.5
                    color: Qt.alpha(batteryModule.white, 0.14)
                    Accessible.role: Accessible.ProgressBar
                    Accessible.name: "Battery capacity"
                    Accessible.description: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : batteryModule.powerState

                    readonly property real ratio: batteryModule.hasBatteryLevel
                        ? Math.max(0, Math.min(1, batteryModule.batteryLevel / 100))
                        : 0

                    Rectangle {
                        width: Math.round(energyTrack.width * energyTrack.ratio)
                        height: energyTrack.height
                        radius: energyTrack.radius
                        color: batteryModule.levelColor
                        Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        visible: batteryModule.hasBatteryLevel && batteryModule.chargeThresholdSupported
                            && batteryModule.chargeThreshold < 100 && batteryModule.batteryLevel !== batteryModule.chargeThreshold
                        x: Math.round(energyTrack.width * batteryModule.chargeThreshold / 100) - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 14
                        radius: 1
                        color: Qt.alpha(batteryModule.white, 0.72)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    BatteryLabel {
                        Layout.fillWidth: true
                        tabular: true
                        font.pixelSize: 11
                        weightAxis: 450
                        color: batteryModule.quiet
                        text: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                            ? batteryModule.currentEnergyWh.toFixed(1) + " Wh stored"
                            : "Stored"
                    }
                    BatteryLabel {
                        tabular: true
                        font.pixelSize: 11
                        weightAxis: 450
                        color: batteryModule.quiet
                        text: batteryModule.telemetryReady && batteryModule.fullEnergyWh > 0
                            ? batteryModule.fullEnergyWh.toFixed(1) + " Wh max"
                            : "Capacity"
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                uniformCellSizes: true
                spacing: 8
                Repeater {
                    model: ["power-saver", "balanced", "performance"]
                    delegate: MatusCtrl.MatusExpressiveButton {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 10
                        text: ["Saver", "Balanced", "Performance"][index]
                        active: batteryModule.activeProfile === modelData
                        inactiveColor: Theme.surfaceHigh
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: text
                        Accessible.checked: active
                        onClicked: if (!active) batteryModule.setPowerProfile(modelData)
                    }
                }
            }

            // 3 Symmetric Expressive Hardware Quick Tiles
            RowLayout {
                Layout.fillWidth: true
                uniformCellSizes: true
                spacing: 8

                HardwareTile {
                    icon: "battery_saver"
                    title: "Limit"
                    subtitle: batteryModule.chargeLimitPending ? "Applying…"
                        : !batteryModule.chargeThresholdSupported ? "N/A"
                        : batteryModule.chargeThreshold === 80 ? "80%" : "100%"
                    active: batteryModule.chargeThresholdSupported && batteryModule.chargeThreshold === 80
                    enabled: batteryModule.chargeThresholdSupported && !actionRunner.running
                    explanation: "Toggle between an 80% longevity limit and a full 100% charge"
                    onClicked: batteryModule.toggleChargeThreshold()
                }

                HardwareTile {
                    icon: "speed"
                    title: "Refresh"
                    subtitle: batteryModule.refreshRateSupported ? batteryModule.refreshRate + " Hz" : "N/A"
                    active: batteryModule.refreshRateSupported && batteryModule.refreshRate <= 60
                    chipLit: batteryModule.refreshRateSupported && batteryModule.refreshRate > 60
                    enabled: batteryModule.refreshRateSupported && !actionRunner.running
                    explanation: "Switch between power-saving and high display refresh rate"
                    onClicked: batteryModule.toggleRefreshRate()
                }

                HardwareTile {
                    icon: "keyboard"
                    title: "Backlight"
                    subtitle: batteryModule.kbdBacklightSupported
                        ? (batteryModule.kbdBacklight > 0 ? "On" : "Off")
                        : "N/A"
                    active: batteryModule.kbdBacklightSupported && batteryModule.kbdBacklight > 0
                    enabled: batteryModule.kbdBacklightSupported && !actionRunner.running
                    explanation: "Toggle keyboard backlight"
                    onClicked: batteryModule.toggleKbdBacklight()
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

    // ========================================================
    // PANEL 2: POWER ACTIVITY & TOP DRAINERS SUBPAGE
    // ========================================================
    Panel {
        id: secondaryPanel
        shown: batteryModule.subpage

        ColumnLayout {
            id: secondaryCol
            x: batteryModule.inset
            y: batteryModule.inset
            width: parent.width - 2 * batteryModule.inset
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 54
                    Layout.preferredHeight: 54
                    radius: 10
                    color: Qt.alpha(batteryModule.levelColor, 0.18)

                    Column {
                        anchors.centerIn: parent
                        spacing: 0

                        Matus.MatusIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: batteryModule.stateGlyph
                            font.pixelSize: 20
                            fill: 1
                            color: batteryModule.levelColor
                        }
                        BatteryLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : "AC"
                            font.pixelSize: 12
                            weightAxis: 640
                            tabular: true
                            color: batteryModule.levelColor
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    BatteryLabel {
                        Layout.fillWidth: true
                        text: "Power activity"
                        font.pixelSize: 16
                        weightAxis: 580
                    }
                    BatteryLabel {
                        Layout.fillWidth: true
                        text: batteryModule.powerState + (batteryModule.hasBatteryLevel
                            ? " · " + Math.max(0, batteryModule.currentPowerW).toFixed(1) + " W"
                            : "")
                        font.pixelSize: 13
                        color: batteryModule.quiet
                        tabular: true
                        elide: Text.ElideRight
                    }
                }

                CircleAction {
                    buttonSize: 28
                    glyph: "close"
                    label: "Back to battery"
                    onClicked: batteryModule.activityOpen = false
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                BatteryLabel {
                    text: "Active power consumers"
                    font.pixelSize: 13
                    weightAxis: 560
                    color: batteryModule.quiet
                }

                Repeater {
                    model: batteryModule.topDrainers
                    delegate: Rectangle {
                        id: drainerRow
                        required property var modelData
                        readonly property real cpuRatio: Math.max(0.05, Math.min(1, Number(modelData?.cpuNum || 0) / 100))

                        Layout.fillWidth: true
                        height: 48
                        radius: 11
                        color: batteryModule.tileSurface
                        clip: true

                        Item {
                            width: Math.round(drainerRow.width * drainerRow.cpuRatio)
                            height: drainerRow.height
                            clip: true
                            Rectangle {
                                width: drainerRow.width
                                height: drainerRow.height
                                radius: drainerRow.radius
                                color: Qt.alpha(batteryModule.levelColor, 0.20)
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            Matus.MatusIcon {
                                text: batteryModule.drainerGlyph(drainerRow.modelData?.name)
                                font.pixelSize: 19
                                fill: 1
                                color: batteryModule.levelColor
                            }

                            BatteryLabel {
                                Layout.fillWidth: true
                                text: String(drainerRow.modelData?.name || "Process")
                                font.pixelSize: 14
                                weightAxis: 550
                                elide: Text.ElideRight
                            }

                            BatteryLabel {
                                text: String(drainerRow.modelData?.cpu || "0%")
                                font.pixelSize: 12
                                weightAxis: 580
                                tabular: true
                                color: batteryModule.quiet
                            }
                        }
                    }
                }

                Rectangle {
                    visible: !batteryModule.topDrainers || batteryModule.topDrainers.length === 0
                    Layout.fillWidth: true
                    height: 48
                    radius: 11
                    color: batteryModule.tileSurface

                    BatteryLabel {
                        anchors.centerIn: parent
                        text: "No heavy background consumers"
                        color: batteryModule.quiet
                        font.pixelSize: 12
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: detailCol.implicitHeight + 24
                radius: 12
                color: batteryModule.tileSurface

                ColumnLayout {
                    id: detailCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        BatteryLabel {
                            Layout.fillWidth: true
                            text: "Stored energy"
                            color: batteryModule.quiet
                            font.pixelSize: 12
                        }
                        BatteryLabel {
                            text: batteryModule.telemetryReady
                                ? batteryModule.currentEnergyWh.toFixed(1) + " / " + batteryModule.fullEnergyWh.toFixed(1) + " Wh"
                                : "—"
                            tabular: true
                            weightAxis: 580
                            font.pixelSize: 12
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        BatteryLabel {
                            Layout.fillWidth: true
                            text: "Battery care limit"
                            color: batteryModule.quiet
                            font.pixelSize: 12
                        }
                        BatteryLabel {
                            text: !batteryModule.chargeThresholdSupported ? "Unsupported"
                                : batteryModule.chargeThreshold === 80 ? "Capped at 80%" : "Full 100%"
                            weightAxis: 580
                            font.pixelSize: 12
                            color: batteryModule.chargeThreshold === 80 ? batteryModule.levelColor : batteryModule.white
                        }
                    }
                }
            }
        }
    }
}
