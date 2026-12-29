pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs
import "../lucidwifi" as Radio
import "." as BtUi
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: root

    Component.onDestruction: stopScan()

    property var tone: Theme.toneFor("connectivity")
    readonly property var connTone: root.tone || Theme.toneFor("connectivity")
    property bool active: false
    property string expandedKey: ""
    property int resizingRows: 0

    signal closeRequested()

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: adapter ? adapter.enabled : false
    readonly property var deviceGroups: root.computeGroups()
    readonly property var connectedDevices: root.deviceGroups.connected
    readonly property var savedDevices: root.connectedDevices.concat(root.deviceGroups.paired)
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

    readonly property bool scanning: btEnabled && (discovering || scanAdapter !== null)
    property string forgetKey: ""
    onExpandedKeyChanged: forgetKey = ""

    Column {
        id: col
        width: root.width
        spacing: 12

        Column {
            width: parent.width
            visible: !root.btEnabled
            spacing: 10
            Radio.MatusWifiCookie {
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: "bluetooth_disabled"
                labelText: BtUi.I18n.tr("Bluetooth off")
                containerColor: root.connTone.container
                iconColor: root.connTone.onContainer
                textColor: root.connTone.onContainer
            }
            Matus.MatusText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: !root.adapter || root.hardwareBlocked || BtUi.Bt.powerPending || !!BtUi.Bt.blockReason
                text: BtUi.Bt.powerPending ? root.unavailableTitle : root.unavailableDetail
                size: 13
                color: Matus.Theming.surfaceVariantOn
            }
        }

        // BluetoothDetail puts connected devices first in one continuous saved group.
        DeviceGroup {
            groupName: "saved"
            label: BtUi.I18n.tr("Saved devices")
            devices: root.savedDevices
        }
        DeviceGroup {
            groupName: "nearby"
            label: BtUi.I18n.tr("Available devices")
            devices: root.nearbyDevices
        }

        RowLayout {
            visible: root.btEnabled
            width: parent.width
            spacing: 9
            Matus.MatusIcon {
                Layout.leftMargin: 4
                text: visibilityToggle.checked ? "visibility" : "visibility_off"
                font.pixelSize: 18
                color: Matus.Theming.surfaceVariantOn
            }
            Matus.MatusText {
                id: visibilityLabel
                Layout.fillWidth: true
                text: BtUi.I18n.tr("Discoverable")
                size: 13
                color: Matus.Theming.surfaceOn
                elide: Text.ElideRight
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: visibilityToggle.toggled()
                }
            }
            Radio.MatusWifiToggle {
                id: visibilityToggle
                checked: !!root.adapter?.discoverable
                Accessible.name: visibilityLabel.text
                accentColor: root.connTone.accent
                accentFg: root.connTone.onAccent
                onToggled: if (root.adapter) root.adapter.discoverable = !checked
            }
        }
    }

    component DeviceGroup: Column {
        id: section
        required property string groupName
        required property string label
        required property var devices
        readonly property bool nearby: groupName === "nearby"
        property int downIndex: -1
        width: parent.width
        visible: root.btEnabled && (nearby || devices.length > 0)
        spacing: 4

        Radio.MatusSectionHeader {
            label: section.label
            accentColor: root.connTone.accent
            interactive: section.nearby && !root.hardwareBlocked
                && (!root.discovering || !!root.scanAdapter)
            actionName: root.scanAdapter ? BtUi.I18n.tr("Stop scan") : BtUi.I18n.tr("Scan for devices")
            onClicked: root.scanAdapter ? root.stopScan() : root.startScan()
        }
        Matus.MatusText {
            visible: section.nearby && !section.devices.length && !root.scanFailed
            width: parent.width
            leftPadding: 4
            bottomPadding: 4
            text: root.scanning ? BtUi.I18n.tr("Put your device in pairing mode to find it here.")
                : BtUi.I18n.tr("No devices found")
            size: 12
            color: Matus.Theming.surfaceOn
            opacity: Matus.Theming.opacityHint
            wrapMode: Text.WordWrap
        }
        MatusCtrl.MatusExpressiveButton {
            visible: section.nearby && !root.scanning && !root.savedDevices.length
                && !section.devices.length && !root.hardwareBlocked
            anchors.horizontalCenter: parent.horizontalCenter
            text: BtUi.I18n.tr("Rescan")
            iconName: "refresh"
            chipIcon: false
            motionEnabled: false
            buttonHeight: 32
            fontWeightAxis: 400
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: text
            Accessible.onPressAction: clicked()
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onSpacePressed: clicked()
            border.width: activeFocus ? 1 : 0
            border.color: Matus.Theming.surfaceOn
            onClicked: root.startScan()
        }
        Repeater {
            model: ScriptModel { values: section.devices }
            BtDeviceRow {
                required property int index
                group: section.groupName
                rowIndex: index
                rowCount: section.devices.length
                pressedIndex: section.downIndex
                onPressedChanged: {
                    if (pressed) section.downIndex = index;
                    else if (section.downIndex === index) section.downIndex = -1;
                }
            }
        }
        Matus.MatusText {
            visible: section.nearby && root.scanFailed
            width: parent.width
            leftPadding: 4
            topPadding: 4
            bottomPadding: 4
            wrapMode: Text.WordWrap
            size: 13
            color: Matus.Theming.error
            text: BtUi.I18n.tr("Scan failed. Try again.")
        }
    }

    component BtCheckOption: Item {
        id: opt
        required property string label
        required property bool checked
        property color tintColor: root.connTone.accent
        property color onTintColor: root.connTone.onAccent
        signal toggled()

        readonly property bool hovered: optMa.containsMouse

        implicitHeight: 32
        implicitWidth: optRow.implicitWidth
        height: 32

        Row {
            id: optRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            Rectangle {
                id: box
                width: 16
                height: 16
                radius: 6
                anchors.verticalCenter: parent.verticalCenter
                color: {
                    if (opt.checked)
                        return opt.hovered ? Theme.alpha(opt.tintColor, 0.88) : opt.tintColor;
                    return opt.hovered
                        ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.22)
                        : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.14);
                }
                scale: optMa.containsPress ? 0.92 : 1.0
                transformOrigin: Item.Center

                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                Matus.MatusIcon {
                    anchors.centerIn: parent
                    text: "check"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: opt.onTintColor
                    opacity: opt.checked ? 1 : 0
                    scale: opt.checked ? 1 : 0.6

                    Behavior on opacity { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                }
            }

            Matus.MatusText {
                anchors.verticalCenter: parent.verticalCenter
                text: opt.label
                size: 12
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 400, "wdth": 100 })
                color: (opt.checked || opt.hovered) ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn

                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }
        }

        MouseArea {
            id: optMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: opt.toggled()
        }
    }

    component BtDeviceRow: Radio.MatusDeviceRow {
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

        tone: root.connTone
        connected: isConnected
        expanded: isExpanded
        busy: isPairing || isConnecting
        title: root.deviceName(modelData)
        icon: iconKind === "phone" ? "smartphone" : iconKind || "bluetooth"
        battery: isConnected && modelData.batteryAvailable
            ? (modelData.battery > 1 ? modelData.battery / 100 : modelData.battery) : -1
        actions: [
            Radio.MatusActionIcon {
                visible: devItem.isConnected && !devItem.busy
                text: "link_off"
                restColor: devItem.ink
                Accessible.name: BtUi.I18n.tr("Disconnect")
                onClicked: devItem.modelData.disconnect()
            },
            Radio.MatusActionIcon {
                visible: devItem.isPaired && !devItem.isConnected && !devItem.busy
                text: "delete"
                restColor: devItem.muted
                Accessible.name: BtUi.I18n.tr("Forget %1?", devItem.title)
                onClicked: {
                    devItem.renaming = false;
                    root.expandedKey = devItem.modelData.address;
                    root.forgetKey = devItem.modelData.address;
                }
            },
            Radio.MatusActionIcon {
                visible: !devItem.isPaired && !devItem.isConnected && !devItem.busy
                text: "add_circle_outline"
                restColor: root.connTone.accent
                hoverColor: devItem.ink
                Accessible.name: BtUi.I18n.tr("Pair")
                onClicked: {
                    root.expandedKey = devItem.modelData.address;
                    devItem.actionFailed = false;
                    BtUi.Bt.pair(devItem.modelData);
                }
            }
        ]
        subtitle: {
            if (isPairing) return BtUi.I18n.tr("Pairing…");
            if (isConnecting) return BtUi.I18n.tr("Connecting…");
            if (modelData.blocked) return BtUi.I18n.tr("Blocked");
            if (isConnected) return BtUi.I18n.tr("Connected") + (battery >= 0 ? "  ·  " + root.getBatteryText(modelData) : "");
            if (isPaired) return modelData.trusted ? BtUi.I18n.tr("Saved · Trusted") : BtUi.I18n.tr("Saved");
            return root.namedDevice(modelData) ? BtUi.I18n.tr("Available") : modelData.address;
        }
        onActivated: {
            renaming = false;
            root.expandedKey = isExpanded ? "" : modelData.address;
        }

        details: Radio.MatusDisclosure {
            id: expandArea
            width: parent.width
            panel: root
            expanded: devItem.isExpanded
            contentHeight: expandContent.implicitHeight
            onSettledClosed: devItem.renaming = false
            Rectangle {
                x: 14
                width: parent.width - 28
                height: 1
                color: Qt.alpha(devItem.ink, 0.13)
            }
            Column {
                id: expandContent
                x: 14
                width: parent.width - 28
                topPadding: 12
                bottomPadding: 14
                spacing: 8
                opacity: expandArea.contentOpacity
                enabled: devItem.isExpanded
                readonly property bool confirming: root.forgetKey === devItem.modelData.address
                Matus.MatusText {
                    visible: expandContent.confirming || devItem.actionFailed
                    width: parent.width
                    wrapMode: Text.WordWrap
                    size: 13
                    color: expandContent.confirming ? devItem.ink : Matus.Theming.error
                    textFormat: Text.PlainText
                    text: expandContent.confirming ? BtUi.I18n.tr("Forget %1?", devItem.title)
                        : devItem.group === "nearby" ? BtUi.I18n.tr("Pairing failed. Please try again.")
                        : BtUi.I18n.tr("Failed to connect. The device may be out of range.")
                }
                Flow {
                    width: parent.width
                    visible: devItem.group !== "nearby" && !expandContent.confirming && !devItem.renaming
                    spacing: 14
                    BtCheckOption {
                        label: BtUi.I18n.tr("Auto-reconnect")
                        checked: devItem.modelData.trusted
                        onToggled: devItem.modelData.trusted = !checked
                    }
                    BtCheckOption {
                        visible: devItem.isConnected
                        label: BtUi.I18n.tr("Allow wake")
                        checked: devItem.modelData.wakeAllowed
                        onToggled: devItem.modelData.wakeAllowed = !checked
                    }
                    BtCheckOption {
                        label: BtUi.I18n.tr("Block")
                        checked: devItem.modelData.blocked
                        tintColor: Matus.Theming.errorContainer
                        onTintColor: Matus.Theming.errorContainerOn
                        onToggled: devItem.modelData.blocked = !checked
                    }
                }
                Radio.MatusWifiInput {
                    id: editName
                    visible: devItem.renaming
                    width: parent.width
                    label: BtUi.I18n.tr("Device name")
                    accentColor: root.connTone.accent
                    function save() {
                        if (!text.trim()) return;
                        devItem.modelData.name = text.trim();
                        devItem.renaming = false;
                    }
                    onAccepted: save()
                    Keys.onEscapePressed: devItem.renaming = false
                }
                RowLayout {
                    width: parent.width
                    spacing: 8
                    visible: devItem.group !== "nearby" && !devItem.renaming && !expandContent.confirming
                    Radio.MatusRadioButton {
                        Layout.fillWidth: true
                        visible: BtUi.Bt.canReceiveFiles(devItem.modelData.address)
                        fillColor: Qt.alpha(devItem.ink, 0.10)
                        textColor: devItem.ink
                        text: BtUi.I18n.tr("Send files")
                        onClicked: {
                            BtUi.Bt.sendFiles(devItem.modelData.address, devItem.modelData.name, []);
                            root.closeRequested();
                        }
                    }
                    Radio.MatusRadioButton {
                        Layout.fillWidth: true
                        fillColor: Qt.alpha(devItem.ink, 0.10)
                        textColor: devItem.ink
                        text: BtUi.I18n.tr("Rename")
                        onClicked: {
                            editName.text = devItem.modelData.name;
                            devItem.renaming = true;
                            editName.focusInput();
                        }
                    }
                }
                RowLayout {
                    width: parent.width
                    spacing: 8
                    Radio.MatusRadioButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        enabled: devItem.renaming ? !!editName.text.trim() : !devItem.isConnecting
                        fillColor: root.connTone.accent
                        textColor: root.connTone.onAccent
                        text: expandContent.confirming ? BtUi.I18n.tr("Cancel")
                            : devItem.renaming ? BtUi.I18n.tr("Save")
                            : devItem.isPairing ? BtUi.I18n.tr("Cancel pairing")
                            : devItem.isConnecting ? BtUi.I18n.tr("Connecting…")
                            : devItem.group === "nearby" ? BtUi.I18n.tr("Pair")
                            : devItem.isConnected ? BtUi.I18n.tr("Disconnect") : BtUi.I18n.tr("Connect")
                        onClicked: {
                            devItem.actionFailed = false;
                            if (expandContent.confirming) root.forgetKey = "";
                            else if (devItem.renaming) editName.save();
                            else if (devItem.isPairing) devItem.modelData.cancelPair();
                            else if (devItem.group === "nearby") BtUi.Bt.pair(devItem.modelData);
                            else if (devItem.isConnected) devItem.modelData.disconnect();
                            else devItem.modelData.connect();
                        }
                    }
                    Radio.MatusRadioButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        visible: devItem.group !== "nearby"
                        enabled: !devItem.busy
                        fillColor: devItem.renaming ? Qt.alpha(devItem.ink, 0.10) : Matus.Theming.errorContainer
                        textColor: devItem.renaming ? devItem.ink : Matus.Theming.errorContainerOn
                        text: devItem.renaming ? BtUi.I18n.tr("Cancel") : BtUi.I18n.tr("Forget")
                        onClicked: {
                            if (devItem.renaming) devItem.renaming = false;
                            else if (!expandContent.confirming) root.forgetKey = devItem.modelData.address;
                            else {
                                root.expandedKey = "";
                                devItem.modelData.forget();
                            }
                        }
                    }
                }
            }
        }
    }
}
