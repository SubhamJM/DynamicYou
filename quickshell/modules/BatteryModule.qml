import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

Item {
    id: batteryModule
    anchors.fill: parent
    focus: true

    Keys.onEscapePressed: (event) => {
        root.collapseToIdle();
        event.accepted = true;
    }

    readonly property int calculatedHeight: 476

    // Theming & Color Tokens
    readonly property color textSecondary: Theme.alpha(Theme.text, 0.72)
    readonly property color textMuted: Theme.alpha(Theme.text, 0.58)
    readonly property color chargingColor: (typeof Theme !== "undefined" && Theme.success) ? Theme.success : "#4ade80"
    readonly property color warningColor: "#ecc46e"
    readonly property color errorColor: (typeof Theme !== "undefined" && Theme.error) ? Theme.error : "#ff5449"

    // UPower Service Integration
    readonly property var upowerDev: typeof UPower !== "undefined" ? UPower.displayDevice : null
    readonly property bool hasUPowerBattery: !!(upowerDev && upowerDev.ready && upowerDev.isPresent)
    readonly property bool hasUPowerState: hasUPowerBattery && upowerDev.state !== UPowerDevice.Unknown
    readonly property bool hasBatteryLevel: hasUPowerBattery || telemetryReady

    property bool telemetryReady: false
    property int rawBatteryLevel: 98
    property bool rawIsCharging: false
    property bool rawIsFull: false

    property int batteryLevel: hasUPowerBattery
        ? Math.round(upowerDev.percentage * 100)
        : rawBatteryLevel

    property bool isCharging: hasUPowerState
        ? (upowerDev.state === UPowerDevice.Charging)
        : rawIsCharging

    property bool isFull: hasUPowerState
        ? upowerDev.state === UPowerDevice.FullyCharged
        : rawIsFull

    readonly property bool isWarningLevel: batteryLevel <= 25 && batteryLevel > 15 && !isCharging
    readonly property bool isLowLevel: batteryLevel <= 15 && !isCharging

    readonly property color statusColor: {
        if (isCharging) return chargingColor;
        if (hasBatteryLevel && isLowLevel) return errorColor;
        if (hasBatteryLevel && isWarningLevel) return warningColor;
        return (typeof Theme !== "undefined" && Theme.accent) ? Theme.accent : "#7aa2f7";
    }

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
                var p = this.text.trim();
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
        var next = (batteryModule.chargeThreshold === 80) ? 100 : 80;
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

    readonly property bool isOnAC: hasUPowerBattery && !UPower.onBattery
    readonly property string powerState: {
        if (isCharging) return "Charging";
        if (isFull || isOnAC) return "AC power";
        return hasBatteryLevel ? "Discharging" : "Battery";
    }
    readonly property string batteryStatus: {
        if (isFull) return "Fully charged";
        if (isOnAC && !isCharging) return "Not charging";
        if (timeRemainingStr && !/^(Calculating\.\.\.|Fully Charged|Charging|\d+% Discharging)$/.test(timeRemainingStr))
            return timeRemainingStr;
        return isCharging ? "Calculating charge time…" : "Calculating time left…";
    }

    // ========================================================
    // UI LAYOUT
    // ========================================================
    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        spacing: 10

        // 1. Header Bar
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Matus.MatusIconButton {
                buttonSize: 32
                iconName: "arrow_back"
                iconSize: 16
                bgColor: Theme.surfaceHigh
                iconColor: Theme.text
                hoverIconColor: Theme.text
                hoverColor: Qt.alpha(Theme.accent, 0.22)
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Morph
                rippleColor: Theme.accent
                Accessible.role: Accessible.Button
                Accessible.name: "Back to Control Center"
                onClicked: root.switchMode("utility", true)
            }

            Label {
                text: "Power & Battery"
                font.pixelSize: 17
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Item { Layout.fillWidth: true }
        }

        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 176

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 7

                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 9

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: batteryModule.isCharging ? "battery_charging_full" : "battery_std"
                        iconSize: 22
                        color: batteryModule.statusColor
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : "—"
                        font.pixelSize: 40
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }

                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: batteryModule.powerState + " · " + batteryModule.batteryStatus
                    color: batteryModule.textSecondary
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    radius: 2
                    color: Theme.surfaceHighest

                    Rectangle {
                        width: batteryModule.hasBatteryLevel
                            ? parent.width * Math.max(0, Math.min(100, batteryModule.batteryLevel)) / 100 : 0
                        height: parent.height
                        radius: parent.radius
                        color: batteryModule.statusColor

                        Behavior on width {
                            Matus.MatusAnim { type: Matus.MatusAnim.DefaultSpatial }
                        }
                    }

                    Rectangle {
                        visible: batteryModule.hasBatteryLevel && batteryModule.chargeThresholdSupported
                            && batteryModule.chargeThreshold < 100
                        x: Math.round((parent.width - width) * batteryModule.chargeThreshold / 100)
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 8
                        radius: 1
                        color: Theme.text
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    Metric {
                        Layout.fillHeight: true
                        title: "Battery health"
                        value: batteryModule.telemetryReady ? batteryModule.healthPercentage + "%" : "—"
                        detail: !batteryModule.telemetryReady ? "" : batteryModule.healthPercentage >= 80 ? "Good" : "Service"
                        detailColor: batteryModule.healthPercentage >= 80 ? batteryModule.chargingColor : batteryModule.warningColor
                    }

                    MetricSeparator {}

                    Metric {
                        Layout.fillHeight: true
                        title: "Full capacity"
                        value: batteryModule.telemetryReady && batteryModule.fullEnergyWh > 0
                            ? batteryModule.fullEnergyWh.toFixed(1) + " Wh" : "—"
                        detail: batteryModule.telemetryReady ? batteryModule.currentEnergyWh.toFixed(1) + " Wh now" : ""
                    }

                    MetricSeparator {}

                    Button {
                        id: powerMetric
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 1
                        padding: 0
                        hoverEnabled: true
                        Accessible.name: "Refresh power draw"
                        onClicked: batteryModule.pollAll()

                        contentItem: Metric {
                            highlighted: powerMetric.hovered || powerMetric.activeFocus
                            title: "Power draw"
                            value: batteryModule.telemetryReady ? Math.max(0, batteryModule.currentPowerW).toFixed(1) + " W" : "—"
                            detail: batteryModule.telemetryReady ? batteryModule.voltageV.toFixed(1) + " V" : ""
                        }
                        background: null
                    }
                }
            }
        }

        // 3. Power Profile Selector (MatusConnectedToggleRow with neighbor push/squeeze physics)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            Label {
                Layout.leftMargin: 4
                text: "Power profile"
                color: batteryModule.textSecondary
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            MatusCtrl.MatusConnectedToggleRow {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                buttonHeight: 32
                spacing: 6
                bounceExpand: 5
                fixedRounding: true
                fixedRadius: 8
                centerContent: true
                model: [
                    { id: "power-saver", text: "Power Saver", icon: "energy_savings_leaf", active: batteryModule.activeProfile === "power-saver", iconOnly: false, tint: Theme.accent, onTint: Theme.onAccent },
                    { id: "balanced", text: "Balanced", icon: "airwave", active: batteryModule.activeProfile === "balanced", iconOnly: false, tint: Theme.accent, onTint: Theme.onAccent },
                    { id: "performance", text: "Performance", icon: "rocket_launch", active: batteryModule.activeProfile === "performance", iconOnly: false, tint: Theme.accent, onTint: Theme.onAccent }
                ]
                onToggled: (idx) => {
                    var keys = ["power-saver", "balanced", "performance"];
                    if (idx >= 0 && idx < keys.length)
                        batteryModule.setPowerProfile(keys[idx]);
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 4

            SettingRow {
                glyph: "battery_saver"
                title: "Battery care"
                subtitle: batteryModule.chargeLimitMessage !== ""
                    ? batteryModule.chargeLimitMessage
                    : !batteryModule.chargeThresholdSupported
                        ? "Charge threshold limit not supported"
                        : batteryModule.chargeThreshold === 80
                            ? "Charge capped at 80% to protect health"
                            : "Charging to 100% full capacity"
                buttonLabel: batteryModule.chargeLimitPending ? "Applying…"
                    : !batteryModule.chargeThresholdSupported ? "Unavailable"
                    : batteryModule.chargeThreshold === 80 ? "80% Limit" : "100% Full"
                settingActive: batteryModule.chargeThreshold === 80
                supported: batteryModule.chargeThresholdSupported && !batteryModule.chargeLimitPending
                showWhenDisabled: true
                onClicked: batteryModule.toggleChargeThreshold()
            }


            SettingRow {
                glyph: "speed"
                title: "Display eco"
                subtitle: batteryModule.refreshRateSupported ? "Switch between available refresh rates" : "No alternate refresh rate available"
                buttonLabel: batteryModule.refreshRateSupported ? batteryModule.refreshRate + " Hz" : "Unavailable"
                supported: batteryModule.refreshRateSupported
                showWhenDisabled: true
                settingActive: batteryModule.refreshRate <= 60
                onClicked: batteryModule.toggleRefreshRate()
            }


            SettingRow {
                glyph: "keyboard"
                title: "Keyboard backlight"
                subtitle: !batteryModule.kbdBacklightSupported ? "No keyboard backlight detected" : batteryModule.kbdBacklight > 0
                    ? "Hardware key illumination enabled"
                    : "Backlight off to conserve battery"
                buttonLabel: !batteryModule.kbdBacklightSupported ? "Unavailable" : batteryModule.kbdBacklight > 0 ? "On" : "Off"
                supported: batteryModule.kbdBacklightSupported
                showWhenDisabled: true
                settingActive: batteryModule.kbdBacklight > 0
                onClicked: batteryModule.toggleKbdBacklight()
            }
        }
    }

    // ========================================================
    // REUSABLE SUBCOMPONENTS
    // ========================================================
    component Label: Text {
        color: Theme.text
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        renderType: Text.NativeRendering
    }

    component Panel: Rectangle {
        radius: 14
        color: Theme.surfaceHigh
        border.width: 0
    }

    component MetricSeparator: Rectangle {
        Layout.preferredWidth: 1
        Layout.preferredHeight: 28
        color: Qt.alpha(Theme.text, 0.12)
    }

    component Metric: Item {
        id: metric
        required property string title
        required property string value
        property string detail: ""
        property bool highlighted: false
        property color detailColor: batteryModule.textSecondary

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        Layout.maximumWidth: Infinity
        Layout.alignment: Qt.AlignVCenter

        implicitHeight: readings.implicitHeight + 8

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: metric.highlighted
                ? Qt.alpha(Theme.text, 0.10) : "transparent"
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }

        Column {
            id: readings
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: metric.title
                color: batteryModule.textSecondary
                font.pixelSize: 10
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: metric.value
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: metric.detail
                color: metric.detailColor
                font.pixelSize: 10
            }
        }
    }

    component SettingRow: Button {
        id: setting
        required property string glyph
        required property string title
        required property string subtitle
        required property string buttonLabel
        required property bool settingActive
        property bool supported: true
        property bool showWhenDisabled: false

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 46
        leftPadding: 14
        rightPadding: 14
        topPadding: 0
        bottomPadding: 0
        hoverEnabled: true
        enabled: batteryModule.telemetryReady && supported
        Accessible.role: Accessible.Button
        Accessible.name: title + ", " + buttonLabel
        Accessible.description: subtitle

        contentItem: RowLayout {
            spacing: 10

            // Circular Icon Badge (concentric inside rounded card)
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 8
                color: setting.settingActive
                    ? Qt.alpha(Theme.accent, 0.14)
                    : Theme.surfaceHighest
                border.width: 0

                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                Matus.MatusIcon {
                    anchors.centerIn: parent
                    text: setting.glyph
                    fill: setting.settingActive ? 1 : 0
                    font.pixelSize: 17
                    color: setting.settingActive ? Theme.accent : Theme.subtext
                }
            }

            // Title & Subtitle Column
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Label {
                    Layout.fillWidth: true
                    text: setting.title
                    font.weight: Font.Medium
                    font.pixelSize: 13
                    color: Theme.text
                    elide: Text.ElideRight
                }

                Label {
                    Layout.fillWidth: true
                    text: setting.subtitle
                    font.pixelSize: 10
                    color: batteryModule.textMuted
                    elide: Text.ElideRight
                }
            }

            // Interactive Tonal State Pill Button / Toggle
            Rectangle {
                id: pillBtn
                Layout.preferredHeight: 32
                Layout.preferredWidth: 94
                radius: setting.down ? 6 : 8
                Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                color: {
                    if (!setting.enabled && !setting.showWhenDisabled)
                        return Theme.alpha(Theme.text, 0.05);
                    if (setting.settingActive)
                        return setting.hovered ? Qt.lighter(Theme.accent, 1.08) : Theme.accent;
                    return setting.hovered ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.07);
                }
                border.width: 0

                Behavior on color { ColorAnimation { duration: 140 } }

                RowLayout {
                    id: pillRow
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialSymbol {
                        visible: setting.settingActive && setting.enabled
                        text: "check"
                        iconSize: 13
                        color: setting.settingActive ? (Theme.fgPrimary || "#101014") : batteryModule.textSecondary
                    }

                    Label {
                        text: setting.buttonLabel
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: {
                            if (!setting.enabled && !setting.showWhenDisabled)
                                return batteryModule.textMuted;
                            if (setting.settingActive)
                                return Theme.onAccent || "#101014";
                            return batteryModule.textSecondary;
                        }
                    }
                }
            }
        }

        background: Rectangle {
            radius: 10
            color: setting.down || setting.hovered ? Theme.surfaceHighest : Theme.surfaceHigh
            border.width: 0
            Behavior on color { ColorAnimation { duration: 100 } }
        }
    }
}
