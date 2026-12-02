pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../"
import "matusnip" as Matus
import "calendar" as ClockParts

Item {
    id: batteryModule
    anchors.fill: parent
    focus: true

    Keys.onEscapePressed: (event) => {
        root.collapseToIdle();
        event.accepted = true;
    }

    readonly property int calculatedHeight: Math.ceil(mainCol.implicitHeight + 24)

    readonly property color textSecondary: Theme.subtext
    readonly property color levelColor: hasBatteryLevel && batteryLevel <= 15 && !isCharging && !isOnAC
        ? Theme.error : Theme.accent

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

    property int batteryLevel: hasUPowerBattery
        ? Math.round(upowerDev.percentage * 100)
        : rawBatteryLevel

    property bool isCharging: hasUPowerState
        ? (upowerDev.state === UPowerDevice.Charging)
        : rawIsCharging

    property bool isFull: hasUPowerState
        ? upowerDev.state === UPowerDevice.FullyCharged
        : rawIsFull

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
                return (hours > 0 ? hours + "h " : "") + minutes % 60 + "m to charge limit";
            }
            return "Estimating time to charge limit";
        }
        if (isFull) return "Connected to power";
        if (isOnAC) {
            if (chargeThresholdSupported && chargeThreshold < 100 && batteryLevel >= chargeThreshold)
                return "Charge limit reached";
            return "Battery is not charging";
        }
        if (/until full|remaining/.test(timeRemainingStr)) return timeRemainingStr;
        return "Estimating available time";
    }
    readonly property string chargeLimitText: {
        if (!chargeThresholdSupported) return "";
        return chargeThreshold === 80 ? "80% charge limit" : "Full charge enabled";
    }

    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Matus.MatusIconButton {
                buttonSize: 32
                iconName: "arrow_back"
                iconSize: 17
                bgColor: Theme.surfaceHigh
                iconColor: Theme.text
                hoverColor: Qt.alpha(Theme.accent, 0.18)
                rippleColor: Theme.accent
                Accessible.name: "Back to Control Center"
                onClicked: root.switchMode("utility", true)
            }

            BatteryText {
                Layout.fillWidth: true
                text: "Power & battery"
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }

            Matus.MatusIconButton {
                buttonSize: 32
                iconName: "refresh"
                iconSize: 17
                flat: true
                iconColor: Theme.subtext
                hoverIconColor: Theme.accent
                Accessible.name: "Refresh battery readings"
                ToolTip.text: "Refresh readings"
                ToolTip.visible: hovered
                ToolTip.delay: 400
                onClicked: batteryModule.pollAll()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 140
            radius: 16
            color: Theme.surfaceHigh

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 16

                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 110
                    Layout.alignment: Qt.AlignVCenter

                    ClockParts.CalRing {
                        id: chargeDial
                        anchors.centerIn: parent
                        width: 110
                        height: width
                        thickness: 7
                        value: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel / 100 : 0
                        progressColor: batteryModule.levelColor
                        trackColor: Theme.surfaceHighest
                        Behavior on value { Matus.MatusAnim { type: Matus.MatusAnim.DefaultEffects } }

                        Rectangle {
                            readonly property real angle: 2 * Math.PI * batteryModule.chargeThreshold / 100
                            visible: batteryModule.hasBatteryLevel && batteryModule.chargeThresholdSupported
                                && batteryModule.chargeThreshold < 100
                            width: 3
                            height: chargeDial.thickness + 4
                            radius: width / 2
                            color: Theme.text
                            x: chargeDial.width / 2 + Math.sin(angle) * chargeDial.radiusPx - width / 2
                            y: chargeDial.height / 2 - Math.cos(angle) * chargeDial.radiusPx - height / 2
                            rotation: batteryModule.chargeThreshold * 3.6
                        }

                        BatteryText {
                            anchors.centerIn: parent
                            text: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : "—"
                            font.pixelSize: 32
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    Matus.MatusIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: batteryModule.isCharging || batteryModule.isOnAC ? "power"
                            : batteryModule.hasBatteryLevel ? "battery_std" : "power"
                        font.pixelSize: 21
                        color: batteryModule.levelColor
                    }

                    BatteryText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: batteryModule.powerState
                        font.pixelSize: 23
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    BatteryText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: batteryModule.batteryStatus
                        color: batteryModule.textSecondary
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }

                    BatteryText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        visible: text !== ""
                        text: batteryModule.chargeLimitText
                        font.pixelSize: 11
                        color: batteryModule.levelColor
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: readings.implicitHeight + 20
            radius: 12
            color: Qt.alpha(Theme.text, 0.035)

            RowLayout {
                id: readings
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8
                uniformCellSizes: true

                Reading {
                    title: "Health"
                    value: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                        ? batteryModule.healthPercentage + "%" : "—"
                    detail: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                        ? (batteryModule.healthPercentage >= 80 ? "Good" : "Worn") : ""
                }

                Reading {
                    title: "Full capacity"
                    value: batteryModule.telemetryReady && batteryModule.fullEnergyWh > 0
                        ? batteryModule.fullEnergyWh.toFixed(1) + " Wh" : "—"
                    detail: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                        ? batteryModule.currentEnergyWh.toFixed(1) + " Wh stored" : ""
                }

                Reading {
                    title: batteryModule.isCharging ? "Charge rate" : "Battery draw"
                    value: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                        ? Math.max(0, batteryModule.currentPowerW).toFixed(1) + " W" : "—"
                    detail: batteryModule.hasBatteryLevel && batteryModule.telemetryReady
                        ? batteryModule.voltageV.toFixed(1) + " V" : ""
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel { text: "Power mode" }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 11
                color: Theme.surfaceHigh

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 3
                    uniformCellSizes: true

                    Repeater {
                        model: [
                            { key: "power-saver", title: "Saver", glyph: "energy_savings_leaf" },
                            { key: "balanced", title: "Balanced", glyph: "airwave" },
                            { key: "performance", title: "Performance", glyph: "rocket_launch" }
                        ]

                        delegate: Button {
                            id: profile
                            required property var modelData
                            readonly property bool selected: batteryModule.activeProfile === modelData.key
                            readonly property color ink: selected ? Theme.onAccent : Theme.text

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 32
                            padding: 0
                            hoverEnabled: true
                            Accessible.name: modelData.title + " power mode"
                            Accessible.selected: selected
                            onClicked: batteryModule.setPowerProfile(modelData.key)

                            background: Rectangle {
                                radius: profile.down ? 6 : 8
                                color: profile.selected ? Theme.accent
                                    : profile.hovered || profile.activeFocus ? Theme.surfaceHighest : "transparent"
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            }

                            contentItem: Item {
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Matus.MatusIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: profile.modelData.glyph
                                        font.pixelSize: 15
                                        color: profile.ink
                                    }

                                    BatteryText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: profile.modelData.title
                                        color: profile.ink
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel { text: "Device controls" }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: settings.implicitHeight + 8
                radius: 12
                color: Theme.surfaceHigh

                ColumnLayout {
                    id: settings
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 4
                    spacing: 1

                    DeviceControl {
                        glyph: "battery_saver"
                        title: "Charge limit"
                        value: batteryModule.chargeLimitPending ? "Applying…"
                            : !batteryModule.chargeThresholdSupported ? "Unavailable"
                            : batteryModule.chargeThreshold === 80 ? "80% cap" : "100%"
                        active: batteryModule.chargeThresholdSupported && batteryModule.chargeThreshold === 80
                        enabled: batteryModule.chargeThresholdSupported && !actionRunner.running
                        explanation: "Switch between an 80% limit and a full charge"
                        onClicked: batteryModule.toggleChargeThreshold()
                    }

                    DeviceControl {
                        glyph: "speed"
                        title: "Display refresh rate"
                        value: batteryModule.refreshRateSupported ? batteryModule.refreshRate + " Hz" : "Unavailable"
                        active: batteryModule.refreshRateSupported && batteryModule.refreshRate <= 60
                        enabled: batteryModule.refreshRateSupported && !actionRunner.running
                        explanation: "Switch between available refresh rates"
                        onClicked: batteryModule.toggleRefreshRate()
                    }

                    DeviceControl {
                        glyph: "keyboard"
                        title: "Keyboard backlight"
                        value: batteryModule.kbdBacklightSupported ? (batteryModule.kbdBacklight > 0 ? "On" : "Off") : "Unavailable"
                        active: batteryModule.kbdBacklightSupported && batteryModule.kbdBacklight > 0
                        enabled: batteryModule.kbdBacklightSupported && !actionRunner.running
                        explanation: "Toggle keyboard lighting"
                        onClicked: batteryModule.toggleKbdBacklight()
                    }
                }
            }

            BatteryText {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                visible: text !== ""
                text: batteryModule.chargeLimitMessage
                color: Theme.error
                wrapMode: Text.Wrap
            }
        }
    }

    component BatteryText: Text {
        color: Theme.text
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
    }

    component SectionLabel: BatteryText {
        Layout.leftMargin: 4
        color: batteryModule.textSecondary
        font.weight: Font.DemiBold
    }

    component Reading: ColumnLayout {
        id: reading
        required property string title
        required property string value
        required property string detail
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        spacing: 2

        BatteryText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: reading.title
            color: batteryModule.textSecondary
            elide: Text.ElideRight
        }

        BatteryText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: reading.value
            font.pixelSize: 17
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
        }

        BatteryText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: reading.detail || " "
            font.pixelSize: 11
            color: batteryModule.textSecondary
            elide: Text.ElideRight
        }
    }

    component DeviceControl: Button {
        id: control
        required property string glyph
        required property string title
        required property string value
        required property string explanation
        property bool active: false

        Layout.fillWidth: true
        Layout.preferredHeight: 32
        leftPadding: 10
        rightPadding: 10
        topPadding: 0
        bottomPadding: 0
        hoverEnabled: true
        Accessible.name: title + ", " + value
        Accessible.description: explanation
        ToolTip.text: explanation
        ToolTip.visible: enabled && hovered
        ToolTip.delay: 500

        background: Rectangle {
            radius: 8
            color: control.down ? Qt.alpha(Theme.accent, 0.12)
                : control.enabled && (control.hovered || control.activeFocus) ? Theme.surfaceHighest : "transparent"
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }

        contentItem: RowLayout {
            spacing: 9

            Matus.MatusIcon {
                text: control.glyph
                font.pixelSize: 16
                color: control.active ? Theme.accent : Theme.subtext
            }

            BatteryText {
                Layout.fillWidth: true
                text: control.title
                color: control.enabled ? Theme.text : Theme.subtext
                elide: Text.ElideRight
            }

            Rectangle {
                Layout.preferredWidth: 82
                Layout.preferredHeight: 22
                radius: 6
                color: control.active ? Qt.alpha(Theme.accent, 0.12)
                    : Qt.alpha(Theme.text, 0.06)

                BatteryText {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: control.value
                    color: control.active ? Theme.accent : Theme.subtext
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }

            Matus.MatusIcon {
                text: "swap_horiz"
                opacity: control.enabled ? 1 : 0
                font.pixelSize: 14
                color: Theme.subtext
            }
        }
    }
}
