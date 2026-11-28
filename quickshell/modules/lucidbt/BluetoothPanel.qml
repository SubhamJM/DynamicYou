import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import ".." as Connectivity
import "." as BtUi
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: root

    Component.onDestruction: stopScan()

    property bool active: false
    property string expandedKey: ""
    property int resizingRows: 0

    signal closeRequested()

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: adapter ? adapter.enabled : false
    readonly property var deviceGroups: root.computeGroups()
    readonly property var connectedDevices: root.deviceGroups.connected
    readonly property var pairedDevices: root.deviceGroups.paired
    readonly property var nearbyDevices: root.deviceGroups.nearby
    readonly property bool anyConnecting: (adapter && adapter.devices) ? adapter.devices.values.some((d) => {
        return d.state === BluetoothDeviceState.Connecting;
    }) : false
    readonly property bool discovering: !!(root.adapter && root.adapter.discovering)
    property var scanAdapter: null
    property bool scanFailed: false
    property bool scanAttempted: false
    property string serviceStatus: ""
    readonly property bool hardwareBlocked: BtUi.Bt.hardBlocked

    readonly property string unavailableTitle: {
        if (hardwareBlocked) return BtUi.I18n.tr("Bluetooth is blocked");
        if (!adapter && ["inactive", "failed", "unknown"].includes(serviceStatus))
            return BtUi.I18n.tr("Bluetooth service is stopped");
        if (!adapter) return BtUi.I18n.tr("No Bluetooth adapter found");
        if (BtUi.Bt.powerPending) return BtUi.I18n.tr("Turning on Bluetooth…");
        return BtUi.I18n.tr("Bluetooth is off");
    }

    readonly property string unavailableDetail: {
        if (BtUi.Bt.blockReason !== "") return BtUi.Bt.blockReason;
        if (!adapter && ["inactive", "failed", "unknown"].includes(serviceStatus))
            return BtUi.I18n.tr("Start bluetooth.service, then reopen this panel.");
        if (!adapter) return BtUi.I18n.tr("Check that a Bluetooth adapter is enabled and recognized by the system.");
        return BtUi.I18n.tr("Turn it on to find nearby devices.");
    }

    readonly property string label: {
        if (!btEnabled)
            return unavailableTitle;

        if (root.connectedDevices.length === 1) {
            let d = root.connectedDevices[0];
            let batt = root.getBatteryText(d);
            return root.deviceName(d) + (batt !== "" ? " (" + batt + ")" : "");
        }
        if (root.connectedDevices.length > 1)
            return BtUi.I18n.tr("%1 devices connected", root.connectedDevices.length);

        if (root.anyConnecting)
            return BtUi.I18n.tr("Connecting...");

        if (root.discovering)
            return BtUi.I18n.tr("Scanning...");

        return BtUi.I18n.tr("Not connected");
    }

    function getBatteryText(dev) {
        if (!dev || !dev.batteryAvailable)
            return "";

        let b = dev.battery;
        if (b === undefined || b === null || b < 0)
            return "";

        let pct = (b <= 1 && b > 0) ? Math.round(b * 100) : Math.round(b);
        return pct + '%';
    }

    function isMacLike(name) {
        return /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/.test(name || "");
    }

    function deviceIconKind(iconName) {
        const n = (iconName || "").toLowerCase();
        if (n.includes("headphone") || n.includes("headset"))
            return "headphones";

        if (n.includes("phone") || n.includes("tablet"))
            return "phone";

        if (n.includes("computer") || n.includes("laptop") || n.includes("pc"))
            return "laptop";

        if (n.includes("keyboard"))
            return "keyboard";

        if (n.includes("mouse"))
            return "mouse";

        if (n.includes("speaker") || n.includes("audio") || n.includes("multimedia"))
            return "speaker";

        return "";
    }

    function computeGroups() {
        if (!root.adapter || !root.adapter.devices)
            return {
            "connected": [],
            "paired": [],
            "nearby": []
        };

        const devices = root.adapter.devices.values;
        const byName = (items) => items.sort((a, b) => {
            return Number(root.namedDevice(b)) - Number(root.namedDevice(a))
                || root.deviceName(a).localeCompare(root.deviceName(b))
                || a.address.localeCompare(b.address);
        });
        return {
            connected: byName(devices.filter(d => d.connected)),
            paired: byName(devices.filter(d => !d.connected && d.paired)),
            nearby: byName(devices.filter(d => !d.connected && !d.paired && !d.blocked))
        };
    }

    function namedDevice(device) {
        return !!(device.name && !root.isMacLike(device.name));
    }

    function deviceName(device) {
        return root.namedDevice(device) ? device.name : BtUi.I18n.tr("Unknown device");
    }

    function startScan() {
        if (!active || !btEnabled || hardwareBlocked || discovering || scanAdapter)
            return;
        scanFailed = false;
        scanAttempted = true;
        scanAdapter = adapter;
        scanStartTimeout.restart();
        scanAdapter.discovering = true;
    }

    function stopScan() {
        scanStartTimeout.stop();
        scanDuration.stop();
        if (!scanAdapter) return;
        const ownedAdapter = scanAdapter;
        scanAdapter = null;
        ownedAdapter.discovering = false;
    }

    onDiscoveringChanged: {
        if (discovering && scanAdapter === adapter) {
            scanStartTimeout.stop();
            scanDuration.restart();
        } else if (!discovering && scanDuration.running) {
            stopScan();
        }
    }

    onAdapterChanged: {
        if (scanAdapter && scanAdapter !== adapter) stopScan();
        Qt.callLater(startScan);
    }

    onBtEnabledChanged: {
        if (btEnabled) Qt.callLater(startScan);
        else stopScan();
    }

    implicitHeight: col.implicitHeight

    onActiveChanged: {
        if (active) {
            serviceStatus = "";
            BtUi.Bt.refresh();
            Qt.callLater(startScan);
        } else {
            expandedKey = "";
            scanFailed = false;
            scanAttempted = false;
            stopScan();
        }
    }

    Timer {
        id: scanStartTimeout
        interval: 4000
        onTriggered: {
            root.stopScan();
            root.scanFailed = true;
        }
    }

    Timer {
        id: scanDuration
        interval: 20000
        onTriggered: root.stopScan()
    }

    Process {
        running: root.active && !root.adapter
        command: ["systemctl", "is-active", "bluetooth.service"]
        stdout: StdioCollector {
            onStreamFinished: root.serviceStatus = text.trim()
        }
    }

    Column {
        id: col

        width: root.width
        spacing: BtUi.Theme.dp(10)

        Connectivity.ConnectivityScanButton {
            width: parent.width
            visible: root.btEnabled
            scanning: root.discovering || root.scanAdapter !== null
            enabled: !root.hardwareBlocked && (!root.discovering || root.scanAdapter !== null)
            glyph: "bluetooth_searching"
            text: scanning ? BtUi.I18n.tr("Scanning for devices…") : BtUi.I18n.tr("Scan for devices")
            actionLabel: scanning && root.scanAdapter !== null ? BtUi.I18n.tr("Stop") : ""
            onClicked: {
                if (root.scanAdapter) root.stopScan();
                else root.startScan();
            }
        }

        Rectangle {
            visible: root.btEnabled
            width: parent.width
            height: 46
            radius: 16
            color: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

            Matus.MatusText {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                size: 13
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 450, "wdth": 100 })
                color: Matus.Theming.surfaceOn
                text: BtUi.I18n.tr("Visible to other devices")
            }

            Connectivity.ConnectivityToggle {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                powered: !!(root.adapter && root.adapter.discoverable)
                enabled: root.btEnabled
                Accessible.name: BtUi.I18n.tr("Visible to other devices")
                onClicked: {
                    if (root.adapter)
                        root.adapter.discoverable = !powered;
                }
            }
        }

        Rectangle {
            visible: !root.btEnabled
            width: parent.width
            height: helpText.implicitHeight + 24
            radius: BtUi.Theme.dp(12)
            color: BtUi.Theme.alpha(BtUi.Theme.text, 0.055)

            Text {
                id: helpText
                anchors.fill: parent
                anchors.margins: 12
                text: root.unavailableDetail
                color: BtUi.Theme.subtext
                font.family: BtUi.Theme.fontFamily
                font.pixelSize: BtUi.Theme.fs(13)
                wrapMode: Text.WordWrap
            }
        }

        Text {
            visible: root.btEnabled && root.scanFailed
            width: parent.width
            text: BtUi.I18n.tr("Bluetooth couldn’t start scanning. Try again.")
            color: BtUi.Theme.error
            font.family: BtUi.Theme.fontFamily
            font.pixelSize: BtUi.Theme.fs(13)
            wrapMode: Text.WordWrap
        }

        Column {
            id: listCol

            visible: root.btEnabled
            width: parent.width
            spacing: BtUi.Theme.dp(14)

            Column {
                width: parent.width
                spacing: 8
                visible: root.connectedDevices.length > 0

                Matus.MatusText {
                    text: BtUi.I18n.tr("Connected")
                    color: Matus.Theming.surfaceVariantOn
                    size: 12
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "wdth": 100 })
                    leftPadding: 4
                    bottomPadding: 2
                }

                Repeater {
                    model: ScriptModel { values: root.connectedDevices }

                    BtDeviceRow {
                        group: "connected"
                    }

                }

            }

            Column {
                width: parent.width
                spacing: 8
                visible: root.pairedDevices.length > 0

                Matus.MatusText {
                    text: BtUi.I18n.tr("Paired")
                    color: Matus.Theming.surfaceVariantOn
                    size: 12
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "wdth": 100 })
                    leftPadding: 4
                    bottomPadding: 2
                }

                Repeater {
                    model: ScriptModel { values: root.pairedDevices }

                    BtDeviceRow {
                        group: "paired"
                    }

                }

            }

            Column {
                width: parent.width
                spacing: 8
                visible: root.nearbyDevices.length > 0

                Matus.MatusText {
                    text: BtUi.I18n.tr("Nearby")
                    color: Matus.Theming.surfaceVariantOn
                    size: 12
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "wdth": 100 })
                    leftPadding: 4
                    bottomPadding: 2
                }

                Repeater {
                    model: ScriptModel { values: root.nearbyDevices }

                    BtDeviceRow {
                        group: "nearby"
                    }

                }

            }

            Column {
                width: parent.width
                visible: root.connectedDevices.length === 0 && root.pairedDevices.length === 0 && root.nearbyDevices.length === 0
                topPadding: BtUi.Theme.dp(18)
                bottomPadding: BtUi.Theme.dp(6)
                spacing: BtUi.Theme.dp(4)

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.discovering || root.scanAdapter ? BtUi.I18n.tr("Looking for devices…") : BtUi.I18n.tr("No devices found")
                    color: BtUi.Theme.subtext
                    font.family: BtUi.Theme.fontFamily
                    font.pixelSize: BtUi.Theme.fs(12)
                    font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(12), 420, 0)
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root.scanFailed
                    text: root.discovering || root.scanAdapter || !root.scanAttempted
                        ? BtUi.I18n.tr("Put your device in pairing mode to find it here.")
                        : BtUi.I18n.tr("Put your device in pairing mode, then scan again.")
                    color: BtUi.Theme.alpha(BtUi.Theme.text, 0.50)
                    font.family: BtUi.Theme.fontFamily
                    font.pixelSize: BtUi.Theme.fs(10)
                    font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(10), 420, 0)
                }

            }

        }

    }

    component BtDeviceRow: Column {
        id: devItem

        required property var modelData
        required property string group
        readonly property bool isExpanded: root.expandedKey === modelData.address
        readonly property bool isConnected: modelData.connected
        readonly property string iconKind: root.deviceIconKind(modelData.icon)
        readonly property bool isConnecting: modelData.state === BluetoothDeviceState.Connecting
        readonly property bool isPairing: modelData.pairing
        readonly property bool isPaired: modelData.paired
        property bool actionFailed: false
        property bool wasBusy: false
        property bool renaming: false
        property string renameText: ""

        width: parent.width

        Connections {
            function onStateChanged() {
                if (devItem.modelData.state === BluetoothDeviceState.Connecting) {
                    devItem.wasBusy = true;
                    devItem.actionFailed = false;
                } else if (devItem.wasBusy && devItem.group !== "nearby") {
                    devItem.actionFailed = !devItem.modelData.connected;
                    devItem.wasBusy = false;
                }
            }

            function onPairingChanged() {
                if (devItem.modelData.pairing) {
                    devItem.wasBusy = true;
                    devItem.actionFailed = false;
                } else if (devItem.wasBusy && devItem.group === "nearby") {
                    devItem.wasBusy = false;
                    if (devItem.modelData.paired) {
                        devItem.actionFailed = false;
                        devItem.modelData.connect();
                    } else {
                        devItem.actionFailed = true;
                    }
                }
            }

            target: devItem.modelData
        }

        Rectangle {
            id: devCard
            readonly property bool isPressed: rowArea.containsPress
            readonly property bool isHovered: rowArea.containsMouse
            readonly property color elevatedBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

            width: parent.width
            height: 54
            radius: 16
            color: devItem.isConnected ? Matus.Theming.primary : devCard.elevatedBg
            scale: devCard.isPressed ? 0.985 : 1.0
            transformOrigin: Item.Center

            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

            Rectangle {
                anchors.fill: parent
                radius: devCard.radius
                color: Matus.Theming.withAlpha(
                    devItem.isConnected ? Matus.Theming.primaryOn : Matus.Theming.surfaceOn,
                    devCard.isPressed ? Matus.Theming.opacityPress : (devCard.isHovered ? Matus.Theming.opacityHover : 0)
                )
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }

            Matus.MatusRipple {
                id: devRipple
                anchors.fill: parent
                cornerRadius: devCard.radius
                rippleColor: devItem.isConnected ? Matus.Theming.primaryOn : Matus.Theming.primary
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 14
                spacing: 12
                z: 2

                Item {
                    width: 34
                    height: 34
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: devItem.isConnected
                            ? Matus.Theming.withAlpha(Matus.Theming.primaryOn, 0.16)
                            : (devItem.isPaired
                                ? Matus.Theming.primary
                                : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08))

                        Behavior on color {
                            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                        }
                    }

                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        text: ({"headphones": "headphones", "phone": "smartphone", "laptop": "computer", "speaker": "speaker", "keyboard": "keyboard", "mouse": "mouse"})[devItem.iconKind] || "bluetooth"
                        font.pixelSize: 19
                        fill: (devItem.isConnected || devItem.isPaired) ? 1 : 0
                        color: (devItem.isConnected || devItem.isPaired) ? Matus.Theming.primaryOn : Matus.Theming.surfaceVariantOn
                    }
                }

                Column {
                    width: parent.width - 34 - 24 - 30
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Matus.MatusText {
                        width: parent.width
                        text: root.deviceName(devItem.modelData)
                        color: devItem.isConnected ? Matus.Theming.primaryOn : Matus.Theming.surfaceOn
                        size: 14
                        weight: Matus.MatusText.Weight.Medium
                        axes: ({ "wght": 480, "wdth": 100 })
                        elide: Text.ElideRight
                    }

                    Row {
                        width: parent.width
                        spacing: 6

                        Matus.MatusText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                if (devItem.isPairing)
                                    return BtUi.I18n.tr("Pairing…");

                                if (devItem.isConnecting)
                                    return BtUi.I18n.tr("Connecting…");

                                if (devItem.isConnected) {
                                    let batt = root.getBatteryText(devItem.modelData);
                                    return BtUi.I18n.tr("Connected") + (batt !== "" ? " · " + batt : "");
                                }
                                if (devItem.isPaired)
                                    return devItem.modelData.trusted ? BtUi.I18n.tr("Paired · Trusted") : BtUi.I18n.tr("Paired");

                                return root.namedDevice(devItem.modelData) ? BtUi.I18n.tr("Available") : devItem.modelData.address;
                            }
                            color: devItem.isConnected ? Matus.Theming.withAlpha(Matus.Theming.primaryOn, 0.85) : Matus.Theming.surfaceVariantOn
                            size: 12
                            weight: Matus.MatusText.Weight.Regular
                            axes: ({ "wght": 420, "wdth": 100 })
                        }

                        Rectangle {
                            visible: devItem.isConnected && devItem.modelData.batteryAvailable
                            width: 24
                            height: 5
                            radius: 2.5
                            color: Matus.Theming.withAlpha(Matus.Theming.primaryOn, 0.25)
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                readonly property real pct: devItem.modelData.battery <= 1 ? devItem.modelData.battery : devItem.modelData.battery / 100

                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(2, parent.width * Math.max(0, Math.min(1, pct)))
                                height: parent.height
                                radius: 2.5
                                color: pct < 0.2 ? BtUi.Theme.error : Matus.Theming.primaryOn
                            }
                        }
                    }
                }

                Matus.MatusIcon {
                    text: "expand_more"
                    font.pixelSize: 20
                    color: devItem.isConnected ? Matus.Theming.withAlpha(Matus.Theming.primaryOn, 0.85) : Matus.Theming.surfaceVariantOn
                    anchors.verticalCenter: parent.verticalCenter
                    rotation: devItem.isExpanded ? 180 : 0

                    Behavior on rotation {
                        Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
                    }
                }
            }

            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => devRipple.triggerRipple(mouse.x, mouse.y)
                onClicked: {
                    devItem.renaming = false;
                    root.expandedKey = devItem.isExpanded ? "" : devItem.modelData.address;
                }
            }
        }

        Connectivity.ConnectivityDisclosure {
            id: expandArea

            width: parent.width
            panel: root
            expanded: devItem.isExpanded
            contentHeight: expandContent.implicitHeight

            Column {
                id: expandContent

                width: parent.width
                leftPadding: 8
                rightPadding: 8
                topPadding: 8
                bottomPadding: 10
                spacing: 10
                opacity: expandArea.reveal
                enabled: devItem.isExpanded

                Row {
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    height: 36
                    spacing: 8

                    MatusCtrl.MatusExpressiveButton {
                        id: primaryBtn
                        readonly property bool busy: devItem.isPairing || devItem.isConnecting

                        width: devItem.group === "nearby" ? parent.width : (parent.width - 8) / 2
                        height: parent.height
                        buttonHeight: 36
                        fixedRounding: true
                        fixedRadius: 12
                        horizontalPadding: 14
                        fontSize: 13
                        fontWeightAxis: 480
                        active: !busy
                        enabled: !busy
                        text: {
                            if (devItem.isPairing)
                                return BtUi.I18n.tr("Pairing…");

                            if (devItem.isConnecting)
                                return BtUi.I18n.tr("Connecting…");

                            if (devItem.group === "nearby")
                                return BtUi.I18n.tr("Pair");

                            return devItem.isConnected ? BtUi.I18n.tr("Disconnect") : BtUi.I18n.tr("Connect");
                        }
                        onClicked: {
                            devItem.actionFailed = false;
                            if (devItem.group === "nearby")
                                BtUi.Bt.pair(devItem.modelData);
                            else if (devItem.isConnected)
                                devItem.modelData.disconnect();
                            else
                                devItem.modelData.connect();
                        }
                    }

                    MatusCtrl.MatusExpressiveButton {
                        id: forgetBtn
                        visible: devItem.group !== "nearby"
                        width: (parent.width - 8) / 2
                        height: parent.height
                        buttonHeight: 36
                        fixedRounding: true
                        fixedRadius: 12
                        horizontalPadding: 14
                        fontSize: 13
                        fontWeightAxis: 460
                        active: false
                        text: BtUi.I18n.tr("Forget")
                        onClicked: {
                            root.expandedKey = "";
                            devItem.modelData.forget();
                        }
                    }
                }

                Text {
                    visible: devItem.isPairing
                    text: BtUi.I18n.tr("Cancel pairing")
                    color: BtUi.Theme.subtext
                    font.family: BtUi.Theme.fontFamily
                    font.pixelSize: BtUi.Theme.fs(11)
                    font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(11), 420, 0)
                    font.underline: cancelPairArea.containsMouse

                    MouseArea {
                        id: cancelPairArea

                        anchors.fill: parent
                        anchors.margins: -BtUi.Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: devItem.modelData.cancelPair()
                    }

                }

                Text {
                    visible: devItem.actionFailed && !devItem.isConnected && !devItem.isPairing && !devItem.isConnecting
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    text: devItem.group === "nearby" ? BtUi.I18n.tr("Pairing failed. Please try again.") : BtUi.I18n.tr("Failed to connect. The device may be out of range.")
                    color: BtUi.Theme.error
                    font.family: BtUi.Theme.fontFamily
                    font.pixelSize: BtUi.Theme.fs(10)
                    font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(10), 420, 0)
                    wrapMode: Text.WordWrap
                }

                Flow {
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    visible: devItem.group !== "nearby"
                    spacing: BtUi.Theme.dp(12)

                    Row {
                        spacing: BtUi.Theme.dp(8)

                        Rectangle {
                            width: BtUi.Theme.dp(16)
                            height: BtUi.Theme.dp(16)
                            radius: BtUi.Theme.dp(4)
                            anchors.verticalCenter: parent.verticalCenter
                            color: devItem.modelData.trusted ? BtUi.Theme.accent : BtUi.Theme.alpha(BtUi.Theme.text, 0.14)

                            Icon {
                                anchors.centerIn: parent
                                visible: devItem.modelData.trusted
                                name: "check"
                                size: BtUi.Theme.dp(12)
                                color: BtUi.Theme.cOnPrimary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devItem.modelData.trusted = !devItem.modelData.trusted
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: BtUi.Theme.barMs(120)
                                }

                            }

                        }

                        Text {
                            text: BtUi.I18n.tr("Auto-reconnect")
                            color: BtUi.Theme.subtext
                            font.family: BtUi.Theme.fontFamily
                            font.bold: true
                            font.pixelSize: BtUi.Theme.fs(11)
                            font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(11), 640, 0)
                            anchors.verticalCenter: parent.verticalCenter

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devItem.modelData.trusted = !devItem.modelData.trusted
                            }

                        }

                    }

                    Row {
                        visible: devItem.isConnected
                        spacing: BtUi.Theme.dp(8)

                        Rectangle {
                            width: BtUi.Theme.dp(16)
                            height: BtUi.Theme.dp(16)
                            radius: BtUi.Theme.dp(4)
                            anchors.verticalCenter: parent.verticalCenter
                            color: devItem.modelData.wakeAllowed ? BtUi.Theme.accent : BtUi.Theme.alpha(BtUi.Theme.text, 0.14)

                            Icon {
                                anchors.centerIn: parent
                                visible: devItem.modelData.wakeAllowed
                                name: "check"
                                size: BtUi.Theme.dp(12)
                                color: BtUi.Theme.cOnPrimary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devItem.modelData.wakeAllowed = !devItem.modelData.wakeAllowed
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: BtUi.Theme.barMs(120)
                                }

                            }

                        }

                        Text {
                            text: BtUi.I18n.tr("Allow wake")
                            color: BtUi.Theme.subtext
                            font.family: BtUi.Theme.fontFamily
                            font.bold: true
                            font.pixelSize: BtUi.Theme.fs(11)
                            font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(11), 640, 0)
                            anchors.verticalCenter: parent.verticalCenter

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devItem.modelData.wakeAllowed = !devItem.modelData.wakeAllowed
                            }

                        }

                    }

                    Row {
                        spacing: BtUi.Theme.dp(8)

                        Rectangle {
                            width: BtUi.Theme.dp(16)
                            height: BtUi.Theme.dp(16)
                            radius: BtUi.Theme.dp(4)
                            anchors.verticalCenter: parent.verticalCenter
                            color: devItem.modelData.blocked ? BtUi.Theme.error : BtUi.Theme.alpha(BtUi.Theme.text, 0.14)

                            Icon {
                                anchors.centerIn: parent
                                visible: devItem.modelData.blocked
                                name: "check"
                                size: BtUi.Theme.dp(12)
                                color: BtUi.Theme.fgError ?? "#ffffff"
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devItem.modelData.blocked = !devItem.modelData.blocked
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: BtUi.Theme.barMs(120)
                                }

                            }

                        }

                        Text {
                            text: BtUi.I18n.tr("Block")
                            color: BtUi.Theme.subtext
                            font.family: BtUi.Theme.fontFamily
                            font.bold: true
                            font.pixelSize: BtUi.Theme.fs(11)
                            font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(11), 640, 0)
                            anchors.verticalCenter: parent.verticalCenter

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devItem.modelData.blocked = !devItem.modelData.blocked
                            }

                        }

                    }

                }

                Row {
                    visible: devItem.group !== "nearby" && !devItem.renaming
                    spacing: BtUi.Theme.dp(16)

                    // object push needs no open link: a paired phone that is not
                    // connected takes files just the same
                    Text {
                        visible: BtUi.Bt.canReceiveFiles(devItem.modelData.address)
                        text: BtUi.I18n.tr("Send files")
                        color: BtUi.Theme.subtext
                        font.family: BtUi.Theme.fontFamily
                        font.pixelSize: BtUi.Theme.fs(11)
                        font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(11), 420, 0)
                        font.underline: sendArea.containsMouse

                        MouseArea {
                            id: sendArea

                            anchors.fill: parent
                            anchors.margins: -BtUi.Theme.dp(4)
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                // the file chooser opens next, and the panel would sit over it
                                root.closeRequested();
                                BtUi.Bt.sendFiles(devItem.modelData.address, devItem.modelData.name, []);
                            }
                        }

                    }

                    Text {
                        text: BtUi.I18n.tr("Rename")
                        color: BtUi.Theme.subtext
                        font.family: BtUi.Theme.fontFamily
                        font.pixelSize: BtUi.Theme.fs(11)
                        font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(11), 420, 0)
                        font.underline: renameArea.containsMouse

                        MouseArea {
                            id: renameArea

                            anchors.fill: parent
                            anchors.margins: -BtUi.Theme.dp(4)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                devItem.renameText = devItem.modelData.name;
                                devItem.renaming = true;
                            }
                        }

                    }

                }

                Rectangle {
                    id: renameBox

                    visible: devItem.renaming
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    height: BtUi.Theme.dp(30)
                    radius: BtUi.Theme.rad(8)
                    color: renameInput.activeFocus ? BtUi.Theme.alpha(BtUi.Theme.text, 0.10) : BtUi.Theme.alpha(BtUi.Theme.text, 0.055)
                    Behavior on color {
                        ColorAnimation {
                            duration: BtUi.Theme.barMs(120)
                        }
                    }

                    Connections {
                        function onRenamingChanged() {
                            if (devItem.renaming)
                                renameInput.forceActiveFocus();

                        }

                        target: devItem
                    }

                    TextInput {
                        id: renameInput

                        anchors.fill: parent
                        anchors.leftMargin: BtUi.Theme.dp(10)
                        anchors.rightMargin: BtUi.Theme.dp(10)
                        verticalAlignment: Text.AlignVCenter
                        color: BtUi.Theme.text
                        font.family: BtUi.Theme.fontFamily
                        font.pixelSize: BtUi.Theme.fs(12)
                        font.variableAxes: BtUi.Theme.axes(BtUi.Theme.fs(12), 420, 0)
                        selectByMouse: true
                        text: devItem.renameText
                        Keys.onReturnPressed: {
                            if (text.trim().length > 0)
                                devItem.modelData.name = text.trim();

                            devItem.renaming = false;
                        }
                        Keys.onEscapePressed: devItem.renaming = false
                    }
                }

            }
        }

    }


}
