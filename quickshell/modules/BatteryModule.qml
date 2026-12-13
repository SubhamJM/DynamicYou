pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../"
import "matusnip" as Matus

Item {
    id: batteryModule
    readonly property var tone: Theme.toneFor("battery")
    anchors.fill: parent
    focus: true

    Keys.onEscapePressed: (event) => {
        root.collapseToIdle();
        event.accepted = true;
    }

    readonly property int calculatedHeight: Math.ceil(mainCol.implicitHeight + 28)

    readonly property color textSecondary: Theme.subtext
    readonly property color levelColor: hasBatteryLevel && batteryLevel <= 15 && !isCharging && !isOnAC
        ? Theme.error : batteryModule.tone.accent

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

    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        anchors.margins: 2
        spacing: 12

        RowLayout {
            spacing: 6
            Matus.MatusIconButton {
                buttonSize: 32
                iconName: "arrow_back"
                iconSize: 19
                flat: true
                iconColor: Theme.text
                Accessible.name: "Back to Control Center"
                onClicked: root.switchMode("utility", true)
            }
            BatteryText {
                text: "Power & battery"
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: overview.implicitHeight + 28
            color: Theme.surfaceHigh
            radius: 22

            ColumnLayout {
                id: overview
                anchors.fill: parent
                anchors.margins: 14
                spacing: 15

                RowLayout {
                    spacing: 12
                    BatteryText {
                        text: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : "—"
                        font.pixelSize: 46
                        font.weight: Font.Medium
                        font.letterSpacing: -1.5
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        BatteryText {
                            Layout.fillWidth: true
                            text: batteryModule.powerState
                            horizontalAlignment: Text.AlignRight
                            font.pixelSize: 17
                            font.weight: Font.Medium
                        }
                        BatteryText {
                            Layout.fillWidth: true
                            text: batteryModule.batteryStatus
                            color: Theme.subtext
                            horizontalAlignment: Text.AlignRight
                            wrapMode: Text.WordWrap
                        }
                    }
                }
                Rectangle {
                    id: gauge
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: 12
                    color: Theme.surfaceHighest
                    readonly property real level: batteryModule.hasBatteryLevel
                        ? Math.max(0, Math.min(1, batteryModule.batteryLevel / 100)) : 0
                    Accessible.role: Accessible.ProgressBar
                    Accessible.name: "Battery charge"
                    Accessible.description: batteryModule.hasBatteryLevel ? batteryModule.batteryLevel + "%" : batteryModule.powerState

                    Item {
                        width: Math.round(gauge.width * gauge.level)
                        height: gauge.height
                        clip: true
                        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        Rectangle {
                            width: Math.max(parent.width, gauge.height)
                            height: gauge.height
                            radius: gauge.radius
                            color: batteryModule.levelColor
                            Matus.MatusIcon {
                                visible: (batteryModule.isCharging || batteryModule.isOnAC) && gauge.level * gauge.width >= 32
                                x: 9
                                anchors.verticalCenter: parent.verticalCenter
                                text: batteryModule.isCharging ? "bolt" : "power"
                                font.pixelSize: 16
                                color: batteryModule.tone.onAccent
                            }
                        }
                    }
                    Rectangle {
                        visible: batteryModule.hasBatteryLevel && batteryModule.chargeThresholdSupported
                            && batteryModule.chargeThreshold < 100 && batteryModule.batteryLevel !== batteryModule.chargeThreshold
                        x: Math.round(gauge.width * batteryModule.chargeThreshold / 100) - width / 2
                        width: 4
                        height: gauge.height
                        radius: 2
                        color: Theme.surfaceHigh
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    uniformCellSizes: true
                    spacing: 6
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
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            BatteryText {
                Layout.leftMargin: 8
                text: "Power mode"
                color: Theme.subtext
                font.weight: Font.Medium
            }
            Rectangle {
                id: modes
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 20
                color: Theme.surfaceHigh
                readonly property var keys: ["power-saver", "balanced", "performance"]
                readonly property int selected: keys.indexOf(batteryModule.activeProfile)
                Rectangle {
                    visible: modes.selected >= 0
                    y: 4
                    height: 32
                    radius: 16
                    width: (modes.width - 8) / 3
                    x: 4 + Math.max(0, modes.selected) * width
                    color: batteryModule.tone.accent
                    Behavior on x { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
                }
                Row {
                    anchors.fill: parent
                    anchors.margins: 4
                    Repeater {
                        model: ["Saver", "Balanced", "Performance"]
                        delegate: Button {
                            id: profile
                            required property int index
                            required property string modelData
                            width: parent.width / 3
                            height: 32
                            padding: 0
                            text: modelData
                            Accessible.selected: modes.selected === index
                            onClicked: batteryModule.setPowerProfile(modes.keys[index])
                            background: Rectangle {
                                radius: 16
                                color: profile.hovered ? Qt.alpha(Theme.text, 0.06) : "transparent"
                            }
                            contentItem: BatteryText {
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: profile.text
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: modes.selected === profile.index ? batteryModule.tone.onAccent : Theme.text
                                Behavior on color { ColorAnimation { duration: 130 } }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            radius: 21
            color: Theme.surfaceHigh
            implicitHeight: settings.implicitHeight + 20
            ColumnLayout {
                id: settings
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10
                DeviceControl {
                    glyph: "battery_saver"
                    title: "Limit charging to 80%"
                    available: batteryModule.chargeThresholdSupported
                    pending: batteryModule.chargeLimitPending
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
                    binary: false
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
                    available: batteryModule.kbdBacklightSupported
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

    component BatteryText: Text {
        color: Theme.text
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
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
        property bool binary: true
        property bool available: true
        property bool pending: false
        Layout.preferredHeight: 32
        leftPadding: 4
        rightPadding: 4
        topPadding: 0
        bottomPadding: 0
        hoverEnabled: true
        Accessible.name: title + ", " + value
        Accessible.description: explanation
        Accessible.checkable: binary
        Accessible.checked: binary && active
        background: null
        contentItem: RowLayout {
            spacing: 12
            Matus.MatusIcon {
                text: control.glyph
                font.pixelSize: 18
                color: control.hovered || control.active ? batteryModule.tone.accent : Theme.subtext
            }
            BatteryText {
                Layout.fillWidth: true
                text: control.title
                font.pixelSize: 13
                color: control.enabled ? Theme.text : Theme.subtext
                elide: Text.ElideRight
            }
            BatteryText {
                visible: !control.binary || !control.available || control.pending
                text: control.value
                color: control.enabled ? batteryModule.tone.accent : Theme.subtext
                font.pixelSize: 13
            }
            Matus.MatusIcon {
                visible: !control.binary && control.enabled
                text: "swap_vert"
                font.pixelSize: 17
                color: Theme.subtext
            }
            Rectangle {
                visible: control.binary && control.available
                implicitWidth: 38
                implicitHeight: 22
                radius: 11
                color: control.active ? batteryModule.tone.accent : Theme.m3.surface_container_highest
                Behavior on color { ColorAnimation { duration: 160 } }
                Rectangle {
                    x: control.active ? parent.width - width - 3 : 3
                    y: 3
                    width: 16
                    height: 16
                    radius: 8
                    color: control.active ? batteryModule.tone.onAccent : Theme.subtext
                    Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                }
            }
        }
    }
}
