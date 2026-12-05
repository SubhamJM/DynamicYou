import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs
import ".." as Connectivity
import "." as WifiUi
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: root

    property var tone: Theme.toneFor("connectivity")
    readonly property var connTone: root.tone || Theme.toneFor("connectivity")
    property bool active: false
    property string expandedKey: ""
    property int resizingRows: 0
    property var scanDevice: null

    function setScanning(enabled) {
        if (!root.wifiDevice)
            return;
        root.scanDevice = enabled ? root.wifiDevice : null;
        root.wifiDevice.scannerEnabled = enabled;
    }

    // Dynamic You unloads this panel, cutting its scan timer short.
    Component.onDestruction: {
        if (root.scanDevice)
            root.scanDevice.scannerEnabled = false;
    }

    component EthernetGlyph: Item {
        id: glyph

        property color glyphColor: WifiUi.Theme.subtext

        Icon {
            anchors.centerIn: parent
            name: "lan"
            size: WifiUi.Theme.dp(18)
            fill: 1
            color: glyph.glyphColor
        }

    }

    // Crisp native-rendered Material Symbols strength glyph
    component WifiStrengthGlyph: Matus.MatusIcon {
        id: wsg

        property real strength: 0
        property bool showOff: false
        readonly property real normalizedStrength: wsg.strength <= 1 ? wsg.strength * 100 : wsg.strength
        readonly property int level: wsg.normalizedStrength >= 80 ? 4 : (wsg.normalizedStrength >= 60 ? 3 : (wsg.normalizedStrength >= 40 ? 2 : (wsg.normalizedStrength >= 20 ? 1 : 0)))

        text: wsg.showOff ? "signal_wifi_off" : ["signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "signal_wifi_4_bar"][wsg.level]
        font.pixelSize: 19
        fill: 1
    }

    component NetRow: Column {
        id: netItem

        required property var modelData
        readonly property bool isExpanded: root.expandedKey === modelData.name
        readonly property bool isConnected: modelData.connected
        readonly property bool isSecured: modelData.security !== undefined && modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe
        readonly property var uiState: root.uiStateFor(modelData.name)
        readonly property bool isTrusted: modelData.known === true && !uiState.isUntrustedAttempt
        readonly property bool connectFailed: uiState.connectFailed
        readonly property bool attemptedWithNewPassword: uiState.attemptedWithNewPassword
        readonly property bool showPasswordInput: uiState.showPasswordInput
        readonly property string failReason: uiState.failReason
        readonly property bool isConnecting: modelData.state === ConnectionState.Connecting || (root.pendingNetworkName === modelData.name)
        readonly property bool canShare: netItem.isTrusted && !netItem.showPasswordInput
        property bool sharing: false

        width: parent.width
        onIsExpandedChanged: {
            if (!isExpanded)
                netItem.sharing = false;

            if (isExpanded && netItem.isTrusted)
                root.fetchAutoConnect(modelData.name);
            else if (!isExpanded && !netItem.isConnected && !netItem.isConnecting)
                root.setUiState(modelData.name, {
                    "showPasswordInput": false,
                    "connectFailed": false,
                    "attemptedWithNewPassword": false,
                    "passwordText": "",
                    "failReason": ""
                });

        }

        Connections {
            function onConnectionFailed(reason) {
                if (connectTimeoutTimer.targetNetwork === netItem.modelData)
                    connectTimeoutTimer.stop();

                root.pendingNetworkName = "";
                root.setUiState(netItem.modelData.name, {
                    "connectFailed": true,
                    "failReason": root.failReasonText(reason),
                    "showPasswordInput": netItem.isSecured,
                    "isUntrustedAttempt": netItem.isSecured
                });
            }

            function onConnectedChanged() {
                if (!netItem.modelData.connected)
                    return ;

                if (connectTimeoutTimer.targetNetwork === netItem.modelData)
                    connectTimeoutTimer.stop();

                root.pendingNetworkName = "";
                root.setUiState(netItem.modelData.name, {
                    "connectFailed": false,
                    "showPasswordInput": false,
                    "attemptedWithNewPassword": false,
                    "isUntrustedAttempt": false,
                    "passwordText": "",
                    "failReason": ""
                });
                root.fetchAutoConnect(netItem.modelData.name);
            }

            target: netItem.modelData
        }

        Rectangle {
            id: rowCard
            readonly property bool isPressed: rowArea.containsPress
            readonly property bool isHovered: rowArea.containsMouse
            readonly property color elevatedBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

            width: parent.width
            height: 54
            radius: 16
            color: netItem.isConnected ? root.connTone.accent : rowCard.elevatedBg
            scale: rowCard.isPressed ? 0.985 : 1.0
            transformOrigin: Item.Center

            Behavior on scale {
                Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
            }
            Behavior on color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }

            Rectangle {
                anchors.fill: parent
                radius: rowCard.radius
                color: Matus.Theming.withAlpha(
                    netItem.isConnected ? root.connTone.onAccent : Matus.Theming.surfaceOn,
                    rowCard.isPressed ? Matus.Theming.opacityPress : (rowCard.isHovered ? Matus.Theming.opacityHover : 0)
                )
                Behavior on color {
                    Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                }
            }

            Matus.MatusRipple {
                id: rowRipple
                anchors.fill: parent
                cornerRadius: rowCard.radius
                rippleColor: netItem.isConnected ? root.connTone.onAccent : root.connTone.accent
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 14
                spacing: 12
                z: 2

                Rectangle {
                    width: 34
                    height: 34
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: netItem.isConnected
                        ? Theme.alpha(root.connTone.onAccent, 0.16)
                        : (netItem.isTrusted
                            ? root.connTone.accent
                            : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08))

                    WifiStrengthGlyph {
                        anchors.centerIn: parent
                        strength: netItem.modelData.signalStrength || 0
                        color: (netItem.isConnected || netItem.isTrusted) ? root.connTone.onAccent : Matus.Theming.surfaceVariantOn
                    }
                }

                Column {
                    width: parent.width - 34 - 24 - 30
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Matus.MatusText {
                        width: parent.width
                        text: netItem.modelData.name
                        color: netItem.isConnected ? root.connTone.onAccent : Matus.Theming.surfaceOn
                        size: 14
                        weight: Matus.MatusText.Weight.Medium
                        axes: ({ "wght": 480, "wdth": 100 })
                        elide: Text.ElideRight
                    }

                    Matus.MatusText {
                        width: parent.width
                        text: netItem.isConnected ? WifiUi.I18n.tr("Connected · %1", root.strengthLabel(root.pct(netItem.modelData.signalStrength || 0))) : root.strengthLabel(root.pct(netItem.modelData.signalStrength || 0)) + (netItem.isSecured ? "" : WifiUi.I18n.tr(" · Open"))
                        color: netItem.isConnected ? Theme.alpha(root.connTone.onAccent, 0.85) : Matus.Theming.surfaceVariantOn
                        size: 12
                        weight: Matus.MatusText.Weight.Regular
                        axes: ({ "wght": 420, "wdth": 100 })
                        elide: Text.ElideRight
                    }
                }

                Matus.MatusIcon {
                    text: "expand_more"
                    font.pixelSize: 20
                    color: netItem.isConnected ? Theme.alpha(root.connTone.onAccent, 0.85) : Matus.Theming.surfaceVariantOn
                    anchors.verticalCenter: parent.verticalCenter
                    rotation: netItem.isExpanded ? 180 : 0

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
                onPressed: (mouse) => rowRipple.triggerRipple(mouse.x, mouse.y)
                onClicked: root.expandedKey = netItem.isExpanded ? "" : netItem.modelData.name
            }
        }

        Connectivity.ConnectivityDisclosure {
            id: expandArea

            width: parent.width
            panel: root
            expanded: netItem.isExpanded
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
                enabled: netItem.isExpanded

                Rectangle {
                    id: passwordBox

                    visible: netItem.showPasswordInput && !netItem.isConnected
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    height: WifiUi.Theme.dp(32)
                    radius: WifiUi.Theme.rad(8)
                    color: netItem.connectFailed
                        ? WifiUi.Theme.alpha(WifiUi.Theme.error, 0.18)
                        : (passwordInput.activeFocus ? WifiUi.Theme.alpha(WifiUi.Theme.text, 0.10) : WifiUi.Theme.alpha(WifiUi.Theme.text, 0.055))
                    Behavior on color {
                        ColorAnimation {
                            duration: WifiUi.Theme.barMs(120)
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: WifiUi.Theme.dp(10)
                        anchors.verticalCenter: parent.verticalCenter
                        text: WifiUi.I18n.tr("Enter password...")
                        color: WifiUi.Theme.alpha(WifiUi.Theme.text, 0.50)
                        font.family: WifiUi.Theme.fontFamily
                        font.pixelSize: WifiUi.Theme.fs(11)
                        font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(11), 420, 0)
                        visible: !passwordInput.text && !passwordInput.activeFocus
                    }

                    TextInput {
                        id: passwordInput

                        anchors.fill: parent
                        anchors.leftMargin: WifiUi.Theme.dp(10)
                        anchors.rightMargin: WifiUi.Theme.dp(10)
                        verticalAlignment: Text.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        color: WifiUi.Theme.text
                        font.family: WifiUi.Theme.fontFamily
                        font.pixelSize: WifiUi.Theme.fs(12)
                        font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(12), 420, 0)
                        selectByMouse: true
                        onAccepted: {
                            if (text.length > 0)
                                root.submitPassword(netItem.modelData, text);

                        }
                    }
                }

                Row {
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    height: 36
                    spacing: 8

                    MatusCtrl.MatusExpressiveButton {
                        id: connectBtn
                        width: netItem.canShare ? (parent.width - shareBtn.width - 16) / 2 : parent.width
                        height: parent.height
                        buttonHeight: 36
                        fixedRounding: true
                        fixedRadius: 12
                        horizontalPadding: 14
                        fontSize: 13
                        fontWeightAxis: 480
                        active: !netItem.isConnecting && !netItem.isConnected
                        enabled: !netItem.isConnecting
                        accentColor: root.connTone.accent
                        onAccentColor: root.connTone.onAccent
                        inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                        text: netItem.isConnecting ? WifiUi.I18n.tr("Connecting...") : (netItem.isConnected ? WifiUi.I18n.tr("Disconnect") : WifiUi.I18n.tr("Connect"))
                        onClicked: {
                            if (netItem.isConnected) {
                                netItem.modelData.disconnect();
                            } else if (netItem.showPasswordInput) {
                                if (passwordInput.text.length > 0)
                                    root.submitPassword(netItem.modelData, passwordInput.text);
                            } else if (!netItem.isTrusted && netItem.isSecured) {
                                root.setUiState(netItem.modelData.name, {
                                    "showPasswordInput": true,
                                    "connectFailed": false
                                });
                            } else {
                                root.attemptConnect(netItem.modelData);
                            }
                        }
                    }

                    MatusCtrl.MatusExpressiveButton {
                        id: forgetBtn
                        visible: netItem.canShare
                        width: (parent.width - shareBtn.width - 16) / 2
                        height: parent.height
                        buttonHeight: 36
                        fixedRounding: true
                        fixedRadius: 12
                        horizontalPadding: 14
                        fontSize: 13
                        fontWeightAxis: 460
                        active: false
                        accentColor: root.connTone.accent
                        onAccentColor: root.connTone.onAccent
                        inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                        text: WifiUi.I18n.tr("Forget Network")
                        onClicked: {
                            if (netItem.isConnected)
                                netItem.modelData.disconnect();

                            netItem.modelData.forget();
                            root.setUiState(netItem.modelData.name, {
                                "showPasswordInput": false,
                                "connectFailed": false,
                                "attemptedWithNewPassword": false,
                                "isUntrustedAttempt": false,
                                "passwordText": "",
                                "failReason": ""
                            });
                        }
                    }

                    Matus.MatusIconButton {
                        id: shareBtn
                        visible: netItem.canShare
                        buttonSize: 36
                        iconSize: 18
                        iconName: "qr_code"
                        iconFill: netItem.sharing ? 1 : 0
                        active: netItem.sharing
                        restShape: Matus.MaterialShape.Shape.Circle
                        morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                        engage: Matus.MatusIconButton.Engage.Leap
                        nudgeOnHover: false
                        hoverScale: 1.0
                        tone: ({
                            acc: root.connTone.accent,
                            accOn: root.connTone.onAccent,
                            bg: root.connTone.container,
                            well: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                        })
                        bgColor: netItem.sharing
                            ? root.connTone.accent
                            : Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                        iconColor: netItem.sharing
                            ? root.connTone.onAccent
                            : Matus.Theming.surfaceOn
                        onClicked: netItem.sharing = !netItem.sharing
                    }
                }

                Loader {
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    active: netItem.sharing && netItem.isExpanded && root.active
                    visible: active

                    sourceComponent: WifiShare {
                        ssid: netItem.modelData.name
                        compact: true
                    }

                }

                Text {
                    id: errorText

                    visible: netItem.connectFailed && !netItem.isConnected && !netItem.isConnecting
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    text: netItem.failReason || (netItem.attemptedWithNewPassword ? WifiUi.I18n.tr("Incorrect password.") : WifiUi.I18n.tr("Connection failed."))
                    color: WifiUi.Theme.error
                    font.family: WifiUi.Theme.fontFamily
                    font.pixelSize: WifiUi.Theme.fs(10)
                    font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(10), 420, 0)
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    id: autoConnectRow
                    visible: netItem.isTrusted
                    readonly property bool autoEnabled: root.isAutoConnectEnabled(netItem.modelData.name)
                    width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                    height: 32
                    radius: 10
                    color: autoConnectMouse.containsMouse
                        ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.06)
                        : "transparent"

                    Behavior on color {
                        Matus.MatusColorAnim {
                            type: Matus.MatusAnim.FastEffects
                        }
                    }

                    MouseArea {
                        id: autoConnectMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleAutoConnect(netItem.modelData.name, !autoConnectRow.autoEnabled)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 2
                        spacing: 8

                        Matus.MatusIcon {
                            text: "sync"
                            font.pixelSize: 16
                            color: autoConnectRow.autoEnabled
                                ? root.connTone.accent
                                : Matus.Theming.surfaceVariantOn
                            Layout.alignment: Qt.AlignVCenter

                            Behavior on color {
                                Matus.MatusColorAnim {
                                    type: Matus.MatusAnim.FastEffects
                                }
                            }
                        }

                        Matus.MatusText {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: WifiUi.I18n.tr("Connect automatically")
                            size: 12
                            weight: Matus.MatusText.Weight.Regular
                            axes: ({ "wght": 450, "wdth": 100 })
                            color: Matus.Theming.surfaceVariantOn
                            elide: Text.ElideRight
                        }

                        // Compact preference switch proportional to expanded card row
                        Rectangle {
                            id: autoSwitchTrack
                            readonly property bool checked: autoConnectRow.autoEnabled
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 20
                            Layout.alignment: Qt.AlignVCenter
                            radius: height / 2
                            color: checked
                                ? root.connTone.accent
                                : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.16)

                            Behavior on color {
                                Matus.MatusColorAnim {
                                    type: Matus.MatusAnim.FastEffects
                                }
                            }

                            Rectangle {
                                readonly property real thumbSize: autoSwitchTrack.checked ? 14 : 10
                                width: thumbSize
                                height: thumbSize
                                radius: height / 2
                                anchors.verticalCenter: parent.verticalCenter
                                x: autoSwitchTrack.checked ? (parent.width - thumbSize - 3) : 5
                                color: autoSwitchTrack.checked
                                    ? root.connTone.onAccent
                                    : Matus.Theming.surfaceVariantOn

                                Behavior on x {
                                    Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
                                }
                                Behavior on width {
                                    Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
                                }
                                Behavior on height {
                                    Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
                                }
                                Behavior on color {
                                    Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                                }
                            }
                        }
                    }
                }

            }
        }

    }


    property var wifiDevice: {
        for (const device of Networking.devices.values) {
            if (device.type === DeviceType.Wifi)
                return device;

        }
        return null;
    }
    property var wiredDevice: {
        for (const device of Networking.devices.values) {
            if (device.type === DeviceType.Wired)
                return device;

        }
        return null;
    }
    property var activeNetwork: null
    property string pendingNetworkName: ""
    property var netUiState: ({
    })
    property var netAutoConnectState: ({
    })
    property bool hiddenFormOpen: false
    property string hiddenSsid: ""
    property string hiddenPsk: ""
    property bool hiddenFailed: false
    readonly property string hiddenErrorDetail: root.hiddenFailed ? (hiddenStderr.text.trim().length > 0 ? hiddenStderr.text.trim() : WifiUi.I18n.tr("nmcli failed to connect (no further detail available).")) : ""
    readonly property bool ethernetConnected: !!(root.wiredDevice && root.wiredDevice.connected)
    readonly property bool connecting: wifiDevice && wifiDevice.state === ConnectionState.Connecting
    readonly property bool wifiConnected: wifiDevice ? wifiDevice.connected : false
    readonly property bool primaryIsEthernet: root.ethernetConnected
    readonly property var primaryDevice: root.primaryIsEthernet ? root.wiredDevice : root.wifiDevice
    readonly property int tier: root.wifiConnected ? Math.min(2, Math.floor(root.signalStrength / 25)) : -1
    readonly property real signalStrength: {
        if (!activeNetwork || activeNetwork.signalStrength === undefined)
            return 0;

        const raw = activeNetwork.signalStrength;
        return raw <= 1 ? raw * 100 : raw;
    }
    readonly property string statusText: {
        if (root.primaryIsEthernet)
            return WifiUi.I18n.tr("Ethernet");

        if (root.connecting)
            return WifiUi.I18n.tr("Connecting...");

        if (root.wifiConnected && root.activeNetwork)
            return root.activeNetwork.name;

        return WifiUi.I18n.tr("Disconnected");
    }
    property real lastRx: -1
    property real lastTx: -1
    property real rxRate: 0
    property real txRate: 0
    readonly property var networkGroups: root.computeNetworkGroups()
    readonly property var connectedNetworks: root.networkGroups.connected
    readonly property var savedNetworks: root.networkGroups.saved
    readonly property var nearbyNetworks: root.networkGroups.nearby

    implicitHeight: col.implicitHeight

    onActiveChanged: {
        if (!root.active) {
            root.expandedKey = "";
            root.hiddenFormOpen = false;
            root.hiddenFailed = false;
        }
    }

    function uiStateFor(name) {
        return root.netUiState[name] || {
            "showPasswordInput": false,
            "connectFailed": false,
            "attemptedWithNewPassword": false,
            "isUntrustedAttempt": false,
            "passwordText": "",
            "failReason": ""
        };
    }

    function failReasonText(reason) {
        switch (reason) {
        case ConnectionFailReason.NoSecrets:
            return WifiUi.I18n.tr("No password saved for this network.");
        case ConnectionFailReason.WifiAuthTimeout:
            return WifiUi.I18n.tr("Authentication timed out.");
        case ConnectionFailReason.WifiClientFailed:
            return WifiUi.I18n.tr("The Wi-Fi client failed to connect.");
        case ConnectionFailReason.WifiClientDisconnected:
            return WifiUi.I18n.tr("Disconnected during the connection attempt.");
        case ConnectionFailReason.WifiNetworkLost:
            return WifiUi.I18n.tr("The network went out of range.");
        default:
            return ConnectionFailReason.toString(reason);
        }
    }

    function setUiState(name, patch) {
        const next = Object.assign({
        }, root.netUiState);
        next[name] = Object.assign({
        }, root.uiStateFor(name), patch);
        root.netUiState = next;
    }

    function isAutoConnectEnabled(name) {
        if (root.netAutoConnectState[name] !== undefined)
            return root.netAutoConnectState[name];

        return true;
    }

    function setAutoConnectState(name, enabled) {
        const next = Object.assign({
        }, root.netAutoConnectState);
        next[name] = enabled;
        root.netAutoConnectState = next;
    }

    function fetchAutoConnect(ssid) {
        getAutoconnectProc.running = false;
        getAutoconnectProc.targetSsid = ssid;
        getAutoconnectProc.command = ["nmcli", "-g", "connection.autoconnect", "connection", "show", ssid];
        getAutoconnectProc.running = true;
    }

    function toggleAutoConnect(ssid, enabled) {
        root.setAutoConnectState(ssid, enabled);
        modifyAutoconnectProc.running = false;
        modifyAutoconnectProc.targetSsid = ssid;
        modifyAutoconnectProc.command = ["nmcli", "connection", "modify", ssid, "connection.autoconnect", enabled ? "yes" : "no"];
        modifyAutoconnectProc.running = true;
    }

    function isNetworkSecured(network) {
        return network.security !== undefined && network.security !== WifiSecurityType.Open && network.security !== WifiSecurityType.Owe;
    }

    function attemptConnect(network) {
        root.pendingNetworkName = network.name;
        root.setUiState(network.name, {
            "connectFailed": false,
            "attemptedWithNewPassword": false,
            "failReason": ""
        });
        if (root.activeNetwork && root.activeNetwork.name !== network.name)
            root.activeNetwork.disconnect();

        connectTimeoutTimer.targetNetwork = network;
        connectTimeoutTimer.restart();
        network.connect();
    }

    function submitPassword(network, password) {
        root.pendingNetworkName = network.name;
        root.setUiState(network.name, {
            "connectFailed": false,
            "attemptedWithNewPassword": true,
            "isUntrustedAttempt": true,
            "passwordText": password,
            "failReason": ""
        });
        if (root.activeNetwork && root.activeNetwork.name !== network.name)
            root.activeNetwork.disconnect();

        connectTimeoutTimer.targetNetwork = network;
        connectTimeoutTimer.restart();
        network.connectWithPsk(password);
    }

    // networkmanager reports 0..1; some callers already hold a percentage
    function pct(s) {
        return s <= 1 ? s * 100 : s;
    }

    function strengthLabel(s) {
        if (s >= 66)
            return WifiUi.I18n.tr("Strong");

        if (s >= 33)
            return WifiUi.I18n.tr("Good");

        return WifiUi.I18n.tr("Weak");
    }

    function refreshActiveNetwork() {
        if (!root.wifiDevice)
            return ;

        let found = null;
        for (const net of root.wifiDevice.networks.values) {
            if (net.connected) {
                found = net;
                break;
            }
        }
        root.activeNetwork = found;
    }

    function computeNetworkGroups() {
        if (!root.wifiDevice || !root.wifiDevice.networks)
            return {
                "connected": [],
                "saved": [],
                "nearby": []
            };

        const byName = new Map();
        for (const n of root.wifiDevice.networks.values) {
            if (!n.name || n.name.length === 0)
                continue;

            const existing = byName.get(n.name);
            if (!existing || n.connected || (n.signalStrength || 0) > (existing.signalStrength || 0))
                byName.set(n.name, n);

        }
        const all = Array.from(byName.values());
        const bySignal = (arr) => arr.slice().sort((a, b) => (b.signalStrength || 0) - (a.signalStrength || 0));
        return {
            "connected": all.filter((n) => n.connected),
            "saved": bySignal(all.filter((n) => !n.connected && n.known)),
            "nearby": bySignal(all.filter((n) => !n.connected && !n.known))
        };
    }

    function connectivityLabel() {
        switch (Networking.connectivity) {
        case NetworkConnectivity.None:
            return WifiUi.I18n.tr("No internet access");
        case NetworkConnectivity.Portal:
            return WifiUi.I18n.tr("Sign-in required");
        case NetworkConnectivity.Limited:
            return WifiUi.I18n.tr("Limited connectivity");
        default:
            return "";
        }
    }

    function connectHidden() {
        const ssid = root.hiddenSsid.trim();
        if (ssid.length === 0)
            return ;

        root.hiddenFailed = false;
        let cmd = ["nmcli", "device", "wifi", "connect", ssid];
        if (root.hiddenPsk.length > 0)
            cmd = cmd.concat(["password", root.hiddenPsk]);

        cmd = cmd.concat(["hidden", "yes"]);
        hiddenConnectProc.running = false;
        hiddenConnectProc.command = cmd;
        hiddenConnectProc.running = true;
    }

    function formatRate(bytesPerSec) {
        const kb = bytesPerSec / 1024.0;
        return kb < 1000 ? kb.toFixed(0) + "K" : (kb / 1024).toFixed(1) + "M";
    }


    Timer {
        id: connectTimeoutTimer

        property var targetNetwork: null

        interval: 15000
        repeat: false
        onTriggered: {
            if (!targetNetwork || root.pendingNetworkName !== targetNetwork.name)
                return ;

            const secured = root.isNetworkSecured(targetNetwork);
            root.pendingNetworkName = "";
            root.setUiState(targetNetwork.name, {
                "connectFailed": true,
                "failReason": WifiUi.I18n.tr("Timed out waiting for a response from the network."),
                "showPasswordInput": secured,
                "isUntrustedAttempt": secured
            });
        }
    }

    // auto-connect when wi-fi is re-enabled
    Process {
        id: triggerDeviceAutoconnectProc

        command: root.wifiDevice ? ["nmcli", "device", "connect", root.wifiDevice.name] : []
    }

    Timer {
        id: autoconnectTriggerTimer

        interval: 1200
        repeat: false
        onTriggered: {
            if (Networking.wifiEnabled && root.wifiDevice)
                triggerDeviceAutoconnectProc.running = true;

        }
    }

    Connections {
        function onWifiEnabledChanged() {
            if (Networking.wifiEnabled)
                autoconnectTriggerTimer.restart();

        }

        target: Networking
    }

    Process {
        id: modifyAutoconnectProc

        property string targetSsid: ""
    }

    Process {
        id: getAutoconnectProc

        property string targetSsid: ""

        stdout: StdioCollector {
            onStreamFinished: {
                const val = this.text.trim();
                root.setAutoConnectState(getAutoconnectProc.targetSsid, val === "yes");
            }
        }

    }

    Process {
        id: hiddenConnectProc

        stderr: StdioCollector {
            id: hiddenStderr
        }

        onExited: (code) => {
            root.hiddenFailed = code !== 0;
            if (code === 0) {
                root.hiddenFormOpen = false;
                root.hiddenSsid = "";
                root.hiddenPsk = "";
            }
        }
    }

    Connections {
        function onValuesChanged() {
            root.refreshActiveNetwork();
        }

        target: root.wifiDevice ? root.wifiDevice.networks : null
    }


    Process {
        id: statsProc

        command: root.primaryDevice ? ["cat", "/sys/class/net/" + root.primaryDevice.name + "/statistics/rx_bytes", "/sys/class/net/" + root.primaryDevice.name + "/statistics/tx_bytes"] : []

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n");
                const rx = parseInt(lines[0]);
                const tx = parseInt(lines[1]);
                if (root.lastRx >= 0) {
                    root.rxRate = rx - root.lastRx;
                    root.txRate = tx - root.lastTx;
                }
                root.lastRx = rx;
                root.lastTx = tx;
            }
        }

    }

    Timer {
        interval: 1000
        running: root.primaryDevice !== null
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.refreshActiveNetwork();
            if (root.wifiConnected || root.ethernetConnected)
                statsProc.running = true;

        }
    }


    Column {
        id: col

        width: root.width
        spacing: WifiUi.Theme.dp(10)

        Item {
            visible: Networking.connectivity === NetworkConnectivity.None || Networking.connectivity === NetworkConnectivity.Portal || Networking.connectivity === NetworkConnectivity.Limited
            width: parent.width
            height: WifiUi.Theme.dp(20)

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.connectivityLabel()
                color: Networking.connectivity === NetworkConnectivity.None ? WifiUi.Theme.error : WifiUi.Theme.subtext
                font.family: WifiUi.Theme.fontFamily
                font.pixelSize: WifiUi.Theme.fs(11)
                font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(11), 420, 0)
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: Networking.canCheckConnectivity
                text: WifiUi.I18n.tr("Recheck")
                color: Theme.alpha(root.connTone.accent, 0.78)
                font.family: WifiUi.Theme.fontFamily
                font.pixelSize: WifiUi.Theme.fs(10)
                font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(10), 420, 0)
                font.underline: recheckArea.containsMouse

                MouseArea {
                    id: recheckArea

                    anchors.fill: parent
                    anchors.margins: -WifiUi.Theme.dp(4)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Networking.checkConnectivity()
                }

            }

        }

        Item {
            visible: root.wiredDevice !== null
            width: parent.width
            height: WifiUi.Theme.dp(40)

            EthernetGlyph {
                id: ethIcon

                width: WifiUi.Theme.dp(16)
                height: WifiUi.Theme.dp(16)
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                glyphColor: root.ethernetConnected ? root.connTone.accent : WifiUi.Theme.subtext
            }

            Column {
                anchors.left: ethIcon.right
                anchors.leftMargin: WifiUi.Theme.dp(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                    text: WifiUi.I18n.tr("Ethernet")
                    color: WifiUi.Theme.text
                    font.family: WifiUi.Theme.fontFamily
                    font.bold: true
                    font.pixelSize: WifiUi.Theme.fs(12)
                    font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(12), 640, 0)
                }

                Text {
                    text: {
                        if (!root.wiredDevice)
                            return WifiUi.I18n.tr("No cable connected");

                        if (root.ethernetConnected)
                            return WifiUi.I18n.tr("Connected") + (root.wiredDevice.linkSpeed > 0 ? WifiUi.I18n.tr(" · %1 Mbps", root.wiredDevice.linkSpeed) : "");

                        if (root.wiredDevice.hasLink)
                            return WifiUi.I18n.tr("Cable connected · not configured");

                        return WifiUi.I18n.tr("No cable connected");
                    }
                    color: root.ethernetConnected ? root.connTone.accent : WifiUi.Theme.subtext
                    font.family: WifiUi.Theme.fontFamily
                    font.pixelSize: WifiUi.Theme.fs(10)
                    font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(10), 420, 0)
                }

            }

            MatusCtrl.MatusExpressiveButton {
                visible: root.ethernetConnected
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 96
                height: 32
                buttonHeight: 32
                fixedRounding: true
                fixedRadius: 12
                fontSize: 12
                fontWeightAxis: 460
                accentColor: root.connTone.accent
                onAccentColor: root.connTone.onAccent
                text: WifiUi.I18n.tr("Disconnect")
                onClicked: {
                    if (root.wiredDevice && root.wiredDevice.network)
                        root.wiredDevice.network.disconnect();
                }
            }

        }

        Rectangle {
            visible: !Networking.wifiHardwareEnabled || !Networking.wifiEnabled || !root.wifiDevice
            width: parent.width
            height: wifiHelp.implicitHeight + 24
            radius: WifiUi.Theme.dp(12)
            color: WifiUi.Theme.alpha(WifiUi.Theme.text, 0.055)

            Text {
                id: wifiHelp
                anchors.fill: parent
                anchors.margins: 12
                text: !Networking.wifiHardwareEnabled ? WifiUi.I18n.tr("Check the hardware switch or airplane mode.")
                    : !Networking.wifiEnabled ? WifiUi.I18n.tr("Turn on Wi-Fi to see nearby networks.")
                    : WifiUi.I18n.tr("No Wi-Fi adapter found.")
                color: WifiUi.Theme.subtext
                font.family: WifiUi.Theme.fontFamily
                font.pixelSize: WifiUi.Theme.fs(13)
                wrapMode: Text.WordWrap
            }
        }

        Connectivity.ConnectivityScanButton {
            id: scanButton

            scanning: !!(root.wifiDevice && root.wifiDevice.scannerEnabled)
            onScanningChanged: {
                if (!scanning)
                    root.scanDevice = null;
            }

            visible: Networking.wifiEnabled && Networking.wifiHardwareEnabled && root.wifiDevice !== null
            width: parent.width
            glyph: "wifi_find"
            accentColor: root.connTone.accent
            onAccentColor: root.connTone.onAccent
            text: scanning ? WifiUi.I18n.tr("Scanning for networks…") : WifiUi.I18n.tr("Scan for networks")
            actionLabel: scanning ? WifiUi.I18n.tr("Stop") : ""
            onClicked: root.setScanning(!scanning)

            Timer {
                interval: 20000
                // Keep the scan alive while a network is expanded so the password form stays in place.
                running: scanButton.scanning && root.expandedKey === ""
                onTriggered: root.setScanning(false)
            }
        }

        Column {
            id: listCol

            visible: Networking.wifiEnabled && Networking.wifiHardwareEnabled && !!root.wifiDevice
            width: parent.width
            spacing: WifiUi.Theme.dp(14)

            Column {
                width: parent.width
                spacing: 8
                visible: root.connectedNetworks.length > 0

                Matus.MatusText {
                    text: WifiUi.I18n.tr("Connected")
                    color: Matus.Theming.surfaceVariantOn
                    size: 12
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "wdth": 100 })
                    leftPadding: 4
                    bottomPadding: 2
                }

                Repeater {
                    // ScriptModel keeps rows alive across signal/scan updates; a plain array rebuilt them and ate a half-typed password
                    model: ScriptModel {
                        values: root.connectedNetworks
                    }

                    NetRow {
                    }

                }

            }

            Column {
                width: parent.width
                spacing: 8
                visible: root.savedNetworks.length > 0

                Matus.MatusText {
                    text: WifiUi.I18n.tr("Saved")
                    color: Matus.Theming.surfaceVariantOn
                    size: 12
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "wdth": 100 })
                    leftPadding: 4
                    bottomPadding: 2
                }

                Repeater {
                    model: ScriptModel {
                        values: root.savedNetworks
                    }

                    NetRow {
                    }

                }

            }

            Column {
                width: parent.width
                spacing: 8
                visible: root.nearbyNetworks.length > 0

                Matus.MatusText {
                    text: WifiUi.I18n.tr("Nearby")
                    color: Matus.Theming.surfaceVariantOn
                    size: 12
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "wdth": 100 })
                    leftPadding: 4
                    bottomPadding: 2
                }

                Repeater {
                    model: ScriptModel {
                        values: root.nearbyNetworks
                    }

                    NetRow {
                    }

                }

            }

            Column {
                width: parent.width
                visible: root.connectedNetworks.length === 0 && root.savedNetworks.length === 0 && root.nearbyNetworks.length === 0
                topPadding: WifiUi.Theme.dp(18)
                bottomPadding: WifiUi.Theme.dp(6)
                spacing: WifiUi.Theme.dp(4)

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: scanButton.scanning ? WifiUi.I18n.tr("Looking for networks…") : WifiUi.I18n.tr("No networks found")
                    color: WifiUi.Theme.subtext
                    font.family: WifiUi.Theme.fontFamily
                    font.pixelSize: WifiUi.Theme.fs(12)
                    font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(12), 420, 0)
                }

            }

            Column {
                width: parent.width
                spacing: WifiUi.Theme.dp(8)
                topPadding: WifiUi.Theme.dp(2)

                Text {
                    visible: !root.hiddenFormOpen
                    text: WifiUi.I18n.tr("Connect to hidden network")
                    color: WifiUi.Theme.subtext
                    font.family: WifiUi.Theme.fontFamily
                    font.pixelSize: WifiUi.Theme.fs(11)
                    font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(11), 420, 0)
                    font.underline: hiddenToggleArea.containsMouse
                    leftPadding: WifiUi.Theme.dp(4)

                    MouseArea {
                        id: hiddenToggleArea

                        anchors.fill: parent
                        anchors.margins: -WifiUi.Theme.dp(4)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.hiddenFormOpen = true
                    }

                }

                Column {
                    width: parent.width
                    visible: root.hiddenFormOpen
                    spacing: WifiUi.Theme.dp(6)
                    leftPadding: WifiUi.Theme.dp(4)
                    rightPadding: WifiUi.Theme.dp(4)

                    Rectangle {
                        width: parent.width - WifiUi.Theme.dp(8)
                        height: WifiUi.Theme.dp(30)
                        radius: WifiUi.Theme.rad(8)
                        color: hiddenSsidInput.activeFocus ? WifiUi.Theme.alpha(WifiUi.Theme.text, 0.10) : WifiUi.Theme.alpha(WifiUi.Theme.text, 0.055)
                        Behavior on color {
                            ColorAnimation {
                                duration: WifiUi.Theme.barMs(120)
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: WifiUi.Theme.dp(10)
                            anchors.verticalCenter: parent.verticalCenter
                            text: WifiUi.I18n.tr("Network name (SSID)")
                            color: WifiUi.Theme.alpha(WifiUi.Theme.text, 0.50)
                            font.family: WifiUi.Theme.fontFamily
                            font.pixelSize: WifiUi.Theme.fs(11)
                            font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(11), 420, 0)
                            visible: !hiddenSsidInput.text && !hiddenSsidInput.activeFocus
                        }

                        TextInput {
                            id: hiddenSsidInput

                            anchors.fill: parent
                            anchors.leftMargin: WifiUi.Theme.dp(10)
                            anchors.rightMargin: WifiUi.Theme.dp(10)
                            verticalAlignment: Text.AlignVCenter
                            color: WifiUi.Theme.text
                            font.family: WifiUi.Theme.fontFamily
                            font.pixelSize: WifiUi.Theme.fs(12)
                            font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(12), 420, 0)
                            selectByMouse: true
                            onTextChanged: root.hiddenSsid = text
                        }
                    }

                    Rectangle {
                        width: parent.width - WifiUi.Theme.dp(8)
                        height: WifiUi.Theme.dp(30)
                        radius: WifiUi.Theme.rad(8)
                        color: root.hiddenFailed ? WifiUi.Theme.alpha(WifiUi.Theme.error, 0.18) : (hiddenPskInput.activeFocus ? WifiUi.Theme.alpha(WifiUi.Theme.text, 0.10) : WifiUi.Theme.alpha(WifiUi.Theme.text, 0.055))
                        Behavior on color {
                            ColorAnimation {
                                duration: WifiUi.Theme.barMs(120)
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: WifiUi.Theme.dp(10)
                            anchors.verticalCenter: parent.verticalCenter
                            text: WifiUi.I18n.tr("Password (leave blank if open)")
                            color: WifiUi.Theme.alpha(WifiUi.Theme.text, 0.50)
                            font.family: WifiUi.Theme.fontFamily
                            font.pixelSize: WifiUi.Theme.fs(11)
                            font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(11), 420, 0)
                            visible: !hiddenPskInput.text && !hiddenPskInput.activeFocus
                        }

                        TextInput {
                            id: hiddenPskInput

                            anchors.fill: parent
                            anchors.leftMargin: WifiUi.Theme.dp(10)
                            anchors.rightMargin: WifiUi.Theme.dp(10)
                            verticalAlignment: Text.AlignVCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            color: WifiUi.Theme.text
                            font.family: WifiUi.Theme.fontFamily
                            font.pixelSize: WifiUi.Theme.fs(12)
                            font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(12), 420, 0)
                            selectByMouse: true
                            onTextChanged: root.hiddenPsk = text
                            onAccepted: root.connectHidden()
                        }
                    }

                    Text {
                        visible: root.hiddenFailed
                        width: parent.width - WifiUi.Theme.dp(8)
                        text: root.hiddenErrorDetail
                        color: WifiUi.Theme.error
                        font.family: WifiUi.Theme.fontFamily
                        font.pixelSize: WifiUi.Theme.fs(10)
                        font.variableAxes: WifiUi.Theme.axes(WifiUi.Theme.fs(10), 420, 0)
                        wrapMode: Text.WordWrap
                    }

                    Row {
                        spacing: 8
                        height: 34

                        MatusCtrl.MatusExpressiveButton {
                            width: 104
                            height: parent.height
                            buttonHeight: 34
                            fixedRounding: true
                            fixedRadius: 12
                            fontSize: 12
                            fontWeightAxis: 480
                            active: true
                            accentColor: root.connTone.accent
                            onAccentColor: root.connTone.onAccent
                            text: WifiUi.I18n.tr("Connect")
                            onClicked: root.connectHidden()
                        }

                        MatusCtrl.MatusExpressiveButton {
                            width: 88
                            height: parent.height
                            buttonHeight: 34
                            fixedRounding: true
                            fixedRadius: 12
                            fontSize: 12
                            fontWeightAxis: 460
                            active: false
                            text: WifiUi.I18n.tr("Cancel")
                            onClicked: {
                                root.hiddenFormOpen = false;
                                root.hiddenFailed = false;
                                hiddenSsidInput.text = "";
                                hiddenPskInput.text = "";
                            }
                        }
                    }

                }

            }

        }

    }

}
