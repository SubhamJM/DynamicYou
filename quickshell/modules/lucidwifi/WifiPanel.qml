pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs
import "." as WifiUi
import "../matusnip" as Matus

// 1:1 Matus sidebar NetworkDetail layout & motion backed by Dynamic You's Quickshell.Networking stack.
Item {
    id: root

    property var tone: Theme.toneFor("connectivity")
    readonly property var connTone: root.tone || Theme.toneFor("connectivity")
    readonly property color accentColor: root.connTone.accent
    readonly property color accentFg: root.connTone.onAccent
    readonly property color containerColor: root.connTone.container
    readonly property color containerFg: root.connTone.onContainer

    property bool active: false
    property string expandedKey: ""
    property string confirmForgetKey: ""
    property int resizingRows: 0
    property var scanDevice: null
    property bool showWifiWhileEthernet: false

    // Scan progress rail visibility (700ms delay + 7s cap for auto-scan; immediate for manual scan)
    property bool progressVisible: false
    property bool manualScan: false

    // Bottom ConnectionStateBar toast (consumed by WifiModule.qml)
    property string statusToastText: ""
    property bool statusToastIsError: false

    function showToast(text, isError) {
        root.statusToastText = text;
        root.statusToastIsError = !!isError;
        toastClearTimer.restart();
    }

    function setScanning(enabled) {
        if (!enabled) {
            const owned = root.scanDevice;
            root.scanDevice = null;
            if (owned) owned.scannerEnabled = false;
        } else if (root.wifiDevice && !root.wifiDevice.scannerEnabled) {
            root.scanDevice = root.wifiDevice;
            root.scanDevice.scannerEnabled = true;
        }
    }

    function triggerManualScan() {
        if (!root.wifiDevice || !Networking.wifiEnabled || !Networking.wifiHardwareEnabled)
            return;
        if (root.wifiDevice.scannerEnabled && root.wifiDevice !== root.scanDevice)
            return;
        root.setScanning(false);
        Qt.callLater(() => {
            if (root.active && Networking.wifiEnabled && root.wifiDevice && !root.wifiDevice.scannerEnabled) {
                root.manualScan = true;
                root.setScanning(true);
            }
        });
    }

    function openLifecycle() {
        root.refreshActiveNetwork();
        root.statusToastText = "";
        root.statusToastIsError = false;
        if (root.showEthernet)
            return;
        if (!Networking.wifiEnabled || !Networking.wifiHardwareEnabled || !root.wifiDevice) {
            offCookie.triggerLeap();
            return;
        }
        if (root.wifiDevice.scannerEnabled) {
            progressShowDelay.restart();
        } else {
            root.manualScan = false;
            root.setScanning(true);
        }
    }

    // Start auto-scan immediately if mounted already active (e.g. direct shell Loader mount)
    Component.onCompleted: {
        Qt.callLater(() => {
            if (root.active)
                root.openLifecycle();
        });
    }

    // Dynamic You unloads this panel, cutting its scan timer short.
    Component.onDestruction: {
        if (root.scanDevice)
            root.scanDevice.scannerEnabled = false;
    }

    component WifiPillButton: WifiUi.MatusRadioButton {
        fillColor: root.accentColor
        textColor: root.accentFg
    }

    component NetRow: Item {
        id: netItem

        required property var modelData
        required property int index
        property int sectionCount: 1
        property int sectionPressedIndex: -1

        signal pressChanged(int rowIndex, bool pressed)

        readonly property bool isExpanded: root.expandedKey === modelData.name
        readonly property bool isConfirmingForget: netItem.isExpanded && root.confirmForgetKey === modelData.name
        readonly property bool isConnected: modelData.connected
        readonly property bool isSecured: modelData.security !== undefined
            && modelData.security !== WifiSecurityType.Open
            && modelData.security !== WifiSecurityType.Owe
        readonly property var uiState: root.uiStateFor(modelData.name)
        readonly property bool isTrusted: modelData.known === true && !uiState.isUntrustedAttempt
        readonly property bool connectFailed: uiState.connectFailed
        readonly property bool attemptedWithNewPassword: uiState.attemptedWithNewPassword
        readonly property bool showPasswordInput: uiState.showPasswordInput
        readonly property string failReason: uiState.failReason
        readonly property bool isConnecting: modelData.state === ConnectionState.Connecting
            || (root.pendingNetworkName === modelData.name)
        readonly property bool canShare: netItem.isTrusted && !netItem.showPasswordInput
        readonly property bool rowInteractive: !netItem.isConnecting
        readonly property int signalPct: Math.round(root.pct(modelData.signalStrength || 0))
        readonly property string signalIcon: {
            if (netItem.signalPct >= 66)
                return "network_wifi";
            if (netItem.signalPct >= 33)
                return "network_wifi_2_bar";
            return "network_wifi_1_bar";
        }

        readonly property bool isPressed: rowShell.pressed
        readonly property color activeFg: root.containerFg
        readonly property color inactiveFg: Matus.Theming.surfaceOn
        readonly property color mutedFg: Matus.Theming.surfaceVariantOn
        readonly property color rowBg: netItem.isConnected
            ? root.containerColor
            : Matus.Theming.surfaceContainerHigh
        readonly property color neutralPillBg: Matus.Theming.withAlpha(
            netItem.isConnected ? netItem.activeFg : Matus.Theming.surfaceOn,
            netItem.isConnected ? 0.14 : 0.12
        )
        readonly property color neutralPillFg: netItem.isConnected
            ? netItem.activeFg
            : Matus.Theming.surfaceOn

        property bool sharing: false
        property int drawerMode: 0 // 0=Details(C), 1=Password(B), 2=Forget(A) — latched across close

        function computeDrawerMode() {
            if (root.confirmForgetKey === netItem.modelData.name)
                return 2;
            if (netItem.showPasswordInput && !netItem.isConnected)
                return 1;
            return 0;
        }

        width: parent ? parent.width : 0
        height: rowShell.height
        implicitHeight: rowShell.height
        z: (netItem.rowInteractive && (rowShell.hovered || netItem.isPressed)) ? 1 : 0

        Component.onCompleted: {
            if (netItem.isExpanded)
                netItem.drawerMode = netItem.computeDrawerMode();
        }

        onIsPressedChanged: netItem.pressChanged(netItem.index, netItem.isPressed)

        onIsExpandedChanged: {
            if (isExpanded) {
                netItem.drawerMode = netItem.computeDrawerMode();
                if (netItem.isTrusted)
                    root.fetchAutoConnect(modelData.name);
            }
            // Keep drawerMode, sharing, confirmForgetKey, uiState, and input focus frozen
            // during collapse; cleanup runs in expandArea.onSettledClosed.
        }

        onIsConfirmingForgetChanged: {
            if (netItem.isExpanded)
                netItem.drawerMode = netItem.computeDrawerMode();
        }

        onShowPasswordInputChanged: {
            if (netItem.isExpanded) {
                netItem.drawerMode = netItem.computeDrawerMode();
                if (netItem.drawerMode === 1 && expandArea.openProgress >= 0.99 && !netItem.isConnected)
                    Qt.callLater(() => passwordInput.focusInput());
            }
        }

        Component.onDestruction: {
            if (netItem.isPressed)
                netItem.pressChanged(netItem.index, false);
        }

        Connections {
            target: netItem.modelData

            function onConnectionFailed(reason) {
                if (connectTimeoutTimer.targetNetwork === netItem.modelData)
                    connectTimeoutTimer.stop();

                root.pendingNetworkName = "";
                const msg = root.failReasonText(reason);
                root.setUiState(netItem.modelData.name, {
                    "connectFailed": true,
                    "failReason": msg,
                    "showPasswordInput": netItem.isSecured,
                    "isUntrustedAttempt": netItem.isSecured
                });
                if (netItem.isSecured)
                    root.expandedKey = netItem.modelData.name;
                root.showToast(
                    reason === ConnectionFailReason.WifiAuthTimeout || reason === ConnectionFailReason.NoSecrets
                        ? WifiUi.I18n.tr("Wrong password")
                        : WifiUi.I18n.tr("Connection failed"),
                    true
                );
            }

            function onConnectedChanged() {
                if (!netItem.modelData.connected || root.pendingNetworkName !== netItem.modelData.name)
                    return;

                if (connectTimeoutTimer.targetNetwork === netItem.modelData)
                    connectTimeoutTimer.stop();

                root.pendingNetworkName = "";
                if (root.expandedKey === netItem.modelData.name && !netItem.sharing)
                    root.expandedKey = "";
                root.setUiState(netItem.modelData.name, {
                    "connectFailed": false,
                    "showPasswordInput": false,
                    "attemptedWithNewPassword": false,
                    "isUntrustedAttempt": false,
                    "passwordText": "",
                    "failReason": ""
                });
                root.fetchAutoConnect(netItem.modelData.name);
                root.showToast(WifiUi.I18n.tr("Connected"), false);
            }
        }

        WifiUi.MatusDeviceRow {
            id: rowShell
            width: parent.width
            rowIndex: netItem.index
            rowCount: netItem.sectionCount
            pressedIndex: netItem.sectionPressedIndex
            tone: root.connTone
            connected: netItem.isConnected
            expanded: netItem.isExpanded
            busy: netItem.isConnecting
            icon: netItem.signalIcon
            title: netItem.modelData.name || WifiUi.I18n.tr("Hidden Network")
            subtitle: {
                const state = busy ? WifiUi.I18n.tr("Connecting…")
                    : connected ? WifiUi.I18n.tr("Connected")
                    : netItem.isSecured ? WifiUi.I18n.tr("Secured") : WifiUi.I18n.tr("Open");
                return state + "  ·  " + netItem.signalPct + "%";
            }
            expandable: !busy && (connected || (!netItem.isTrusted && netItem.isSecured) || expanded)
            actions: [
                Matus.MatusIcon {
                    visible: netItem.isTrusted && !netItem.isConnected && !netItem.isConnecting
                    text: "bookmark"
                    font.pixelSize: 16
                    fill: 0
                    color: root.accentColor
                    Layout.alignment: Qt.AlignVCenter
                },
                Matus.MatusIcon {
                    visible: netItem.isSecured && !netItem.isConnected && !netItem.isConnecting
                    text: "lock"
                    font.pixelSize: 16
                    color: netItem.mutedFg
                    Layout.alignment: Qt.AlignVCenter
                },
                WifiUi.MatusActionIcon {
                    visible: netItem.isConnected && !netItem.isConnecting
                    text: "link_off"
                    Accessible.name: WifiUi.I18n.tr("Disconnect")
                    restColor: netItem.activeFg
                    hoverColor: Matus.Theming.error
                    onClicked: netItem.modelData.disconnect()
                },
                WifiUi.MatusActionIcon {
                    visible: !netItem.isConnected && netItem.isTrusted && !netItem.isConnecting
                    text: "delete"
                    Accessible.name: WifiUi.I18n.tr("Forget")
                    restColor: netItem.mutedFg
                    hoverColor: Matus.Theming.error
                    onClicked: {
                        if (root.confirmForgetKey === netItem.modelData.name && netItem.isExpanded) {
                            root.expandedKey = "";
                        } else {
                            root.confirmForgetKey = netItem.modelData.name;
                            root.expandedKey = netItem.modelData.name;
                        }
                    }
                }
            ]
            onActivated: button => {
                if (button === Qt.RightButton || netItem.isConnected) {
                    root.confirmForgetKey = "";
                    root.expandedKey = netItem.isExpanded ? "" : netItem.modelData.name;
                } else if (!netItem.isTrusted && netItem.isSecured) {
                    if (netItem.isExpanded && netItem.drawerMode === 1) {
                        root.expandedKey = "";
                    } else {
                        root.confirmForgetKey = "";
                        root.setUiState(netItem.modelData.name, {
                            "showPasswordInput": true,
                            "connectFailed": false
                        });
                        root.expandedKey = netItem.modelData.name;
                    }
                } else {
                    root.confirmForgetKey = "";
                    root.attemptConnect(netItem.modelData);
                }
            }

            details: WifiUi.MatusDisclosure {
                id: expandArea
                width: parent.width
                panel: root
                expanded: netItem.isExpanded
                // Reserve the final size once. Never animate a drawer inside another
                // drawer that tries to follow every intermediate height.
                readonly property bool showCode: netItem.sharing && netItem.drawerMode === 0 && netItem.canShare
                readonly property real codeHeight: 144
                contentHeight: expandContent.implicitHeight + (showCode ? codeHeight + 14 : 0)

                onSettledOpen: {
                    if (netItem.isExpanded && netItem.drawerMode === 1 && !netItem.isConnected)
                        passwordInput.focusInput();
                }

                onSettledClosed: {
                    if (netItem.isExpanded)
                        return;
                    if (typeof passwordInput.blurInput === "function")
                        passwordInput.blurInput();
                    netItem.sharing = false;
                    if (root.confirmForgetKey === netItem.modelData.name)
                        root.confirmForgetKey = "";
                    if (!netItem.isConnected && !netItem.isConnecting) {
                        root.setUiState(netItem.modelData.name, {
                            "showPasswordInput": false,
                            "connectFailed": false,
                            "attemptedWithNewPassword": false,
                            "passwordText": "",
                            "failReason": ""
                        });
                    }
                    netItem.drawerMode = 0;
                }

                Item {
                    width: parent.width
                    height: expandContent.implicitHeight

                    // Soft aligned hairline on Modes A/C; omitted on Mode B so floating Password label sits clean
                    Rectangle {
                        visible: netItem.drawerMode !== 1
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        height: 1
                        color: Matus.Theming.withAlpha(
                            netItem.isConnected ? netItem.activeFg : Matus.Theming.outlineVariant,
                            netItem.isConnected ? 0.12 : 0.22
                        )
                    }

                    Column {
                        id: expandContent
                        width: parent.width
                        y: expandArea.contentY
                        leftPadding: 14
                        rightPadding: 14
                        topPadding: netItem.drawerMode === 1 ? 16 : 12
                        bottomPadding: 14
                        spacing: 10
                        opacity: expandArea.contentOpacity
                        enabled: netItem.isExpanded

                        // Mode A: Matus-style Forget confirmation
                        Column {
                            visible: netItem.drawerMode === 2
                            width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                            spacing: 10

                            Column {
                                width: parent.width
                                spacing: 2

                                Matus.MatusText {
                                    width: parent.width
                                    text: WifiUi.I18n.tr("Forget Network?")
                                    size: 15
                                    axes: ({ "wght": 400, "opsz": 18 })
                                    color: netItem.isConnected ? netItem.activeFg : netItem.inactiveFg
                                }

                                Matus.MatusText {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    text: WifiUi.I18n.tr("This device will not connect to this network automatically.")
                                    size: 13
                                    axes: ({ "wght": 400, "opsz": 13 })
                                    color: netItem.isConnected
                                        ? Matus.Theming.withAlpha(netItem.activeFg, 0.8)
                                        : netItem.mutedFg
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 8

                                WifiPillButton {
                                    width: (parent.width - 8) / 2
                                    text: WifiUi.I18n.tr("Cancel")
                                    fillColor: netItem.neutralPillBg
                                    textColor: netItem.neutralPillFg
                                    onClicked: root.expandedKey = ""
                                }

                                WifiPillButton {
                                    width: (parent.width - 8) / 2
                                    text: WifiUi.I18n.tr("Forget")
                                    fillColor: Matus.Theming.error
                                    textColor: Matus.Theming.errorOn
                                    onClicked: {
                                        if (netItem.isConnected)
                                            netItem.modelData.disconnect();
                                        netItem.modelData.forget();
                                        root.confirmForgetKey = "";
                                        root.expandedKey = "";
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
                            }
                        }

                        // Mode B: Matus-style password prompt
                        Column {
                            visible: netItem.drawerMode === 1
                            width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                            spacing: 10

                            WifiUi.MatusWifiInput {
                                id: passwordInput
                                width: parent.width
                                label: WifiUi.I18n.tr("Password")
                                isPassword: true
                                isError: netItem.connectFailed
                                accentColor: root.accentColor
                                surfaceBg: netItem.rowBg
                                onAccepted: {
                                    if (text.length > 0)
                                        root.submitPassword(netItem.modelData, text);
                                }
                            }

                            Matus.MatusText {
                                visible: netItem.connectFailed && !netItem.isConnected && !netItem.isConnecting
                                width: parent.width
                                text: netItem.failReason || (netItem.attemptedWithNewPassword
                                    ? WifiUi.I18n.tr("Incorrect password.")
                                    : WifiUi.I18n.tr("Connection failed."))
                                color: Matus.Theming.error
                                size: 12
                                axes: ({ "wght": 400, "opsz": 13 })
                                wrapMode: Text.WordWrap
                            }

                            Row {
                                width: parent.width
                                spacing: 8

                                WifiPillButton {
                                    width: (parent.width - 8) / 2
                                    text: WifiUi.I18n.tr("Cancel")
                                    fillColor: netItem.neutralPillBg
                                    textColor: netItem.neutralPillFg
                                    onClicked: root.expandedKey = ""
                                }

                                WifiPillButton {
                                    width: (parent.width - 8) / 2
                                    enabled: passwordInput.text.length > 0 && !netItem.isConnecting
                                    text: netItem.isConnecting ? WifiUi.I18n.tr("Connecting...") : WifiUi.I18n.tr("Connect")
                                    fillColor: root.accentColor
                                    textColor: root.accentFg
                                    onClicked: {
                                        if (passwordInput.text.length > 0)
                                            root.submitPassword(netItem.modelData, passwordInput.text);
                                    }
                                }
                            }
                        }

                        // Mode C: Connected / Saved details (Auto-connect, Connect/Disconnect, Forget, Share QR)
                        Column {
                            visible: netItem.drawerMode === 0
                            width: parent.width - expandContent.leftPadding - expandContent.rightPadding
                            spacing: 10

                            // Connect automatically row
                            Rectangle {
                                id: autoConnectRow
                                visible: netItem.isTrusted
                                readonly property bool autoEnabled: root.isAutoConnectEnabled(netItem.modelData.name)
                                width: parent.width
                                height: 32
                                radius: 10
                                color: Matus.Theming.withAlpha(
                                    netItem.isConnected ? netItem.activeFg : Matus.Theming.surfaceOn,
                                    autoConnectMouse.containsPress ? 0.10 : (autoConnectMouse.containsMouse ? 0.06 : 0)
                                )
                                Behavior on color {
                                    Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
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
                                        color: netItem.isConnected
                                            ? netItem.activeFg
                                            : (autoConnectRow.autoEnabled ? root.accentColor : netItem.mutedFg)
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    Matus.MatusText {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        text: WifiUi.I18n.tr("Connect automatically")
                                        size: 13
                                        axes: ({ "wght": 400, "opsz": 13 })
                                        color: netItem.isConnected ? netItem.activeFg : netItem.mutedFg
                                        elide: Text.ElideRight
                                    }

                                    WifiUi.MatusWifiToggle {
                                        Layout.alignment: Qt.AlignVCenter
                                        scale: 0.78
                                        transformOrigin: Item.Right
                                        checked: autoConnectRow.autoEnabled
                                        accentColor: root.accentColor
                                        accentFg: root.accentFg
                                        onToggled: root.toggleAutoConnect(netItem.modelData.name, !autoConnectRow.autoEnabled)
                                    }
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 8

                                WifiPillButton {
                                    width: netItem.canShare ? (parent.width - shareBtn.width - 16) / 2 : parent.width
                                    enabled: !netItem.isConnecting
                                    text: netItem.isConnecting
                                        ? WifiUi.I18n.tr("Connecting...")
                                        : (netItem.isConnected ? WifiUi.I18n.tr("Disconnect") : WifiUi.I18n.tr("Connect"))
                                    fillColor: root.accentColor
                                    textColor: root.accentFg
                                    onClicked: {
                                        if (netItem.isConnected)
                                            netItem.modelData.disconnect();
                                        else
                                            root.attemptConnect(netItem.modelData);
                                    }
                                }

                                WifiPillButton {
                                    visible: netItem.canShare
                                    width: (parent.width - shareBtn.width - 16) / 2
                                    text: WifiUi.I18n.tr("Forget")
                                    fillColor: Matus.Theming.errorContainer
                                    textColor: Matus.Theming.errorContainerOn
                                    onClicked: root.confirmForgetKey = netItem.modelData.name
                                }

                                // 32x32 QR icon button (Shared Motion Contract: y: 0, press scale 0.94, Circle->Cookie9Sided)
                                Item {
                                    id: shareBtn
                                Accessible.name: WifiUi.I18n.tr("Share Wi-Fi")
                                Accessible.role: Accessible.Button
                                Accessible.onPressAction: netItem.sharing = !netItem.sharing
                                    visible: netItem.canShare
                                    width: 32
                                    height: 32
                                    scale: shareArea.containsPress ? 0.94 : 1.0
                                    transformOrigin: Item.Center

                                    readonly property color fg: netItem.sharing ? root.accentFg : netItem.neutralPillFg
                                    readonly property color bg: netItem.sharing ? root.accentColor : netItem.neutralPillBg

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: 140
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    Matus.MaterialShape {
                                        anchors.fill: parent
                                        shape: (shareArea.containsMouse || netItem.sharing)
                                            ? Matus.MaterialShape.Shape.Cookie9Sided
                                            : Matus.MaterialShape.Shape.Circle
                                        color: shareBtn.bg

                                        Behavior on color {
                                            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                                        }
                                    }

                                    Matus.MatusRipple {
                                        id: shareRipple
                                        anchors.fill: parent
                                        cornerRadius: 18
                                        rippleColor: shareBtn.fg
                                    }

                                    Matus.MatusIcon {
                                        anchors.centerIn: parent
                                        text: "qr_code"
                                        font.pixelSize: 18
                                        fill: netItem.sharing ? 1 : 0
                                        color: shareBtn.fg
                                        z: 1

                                        Behavior on color {
                                            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                                        }
                                    }

                                    MouseArea {
                                        id: shareArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: function (mouse) {
                                            shareRipple.triggerRipple(mouse.x, mouse.y);
                                        }
                                        onClicked: netItem.sharing = !netItem.sharing
                                    }
                                }
                            }

                            Matus.MatusText {
                                visible: netItem.connectFailed && !netItem.isConnected && !netItem.isConnecting
                                width: parent.width
                                text: netItem.failReason || WifiUi.I18n.tr("Connection failed.")
                                color: Matus.Theming.error
                                size: 12
                                axes: ({ "wght": 400, "opsz": 13 })
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }

                Loader {
                    id: shareLoader
                    x: 14
                    y: expandContent.implicitHeight
                    width: parent.width - 28
                    height: expandArea.codeHeight
                    readonly property real revealed: Math.max(0, Math.min(1, (expandArea.height - y) / height))
                    property bool keepLoaded: false
                    onLoaded: keepLoaded = true
                    onRevealedChanged: if (revealed === 0) keepLoaded = false
                    active: root.active && (expandArea.showCode || (keepLoaded && revealed > 0))
                    enabled: expandArea.showCode && netItem.isExpanded
                    opacity: revealed * revealed
                    sourceComponent: WifiUi.WifiShare {
                        ssid: netItem.modelData.name
                        compact: true
                        qrSize: expandArea.codeHeight
                        accentColor: root.accentColor
                        accentFg: root.accentFg
                        textColor: netItem.isConnected ? netItem.activeFg : Matus.Theming.surfaceOn
                        subtextColor: netItem.isConnected ? Matus.Theming.withAlpha(netItem.activeFg, 0.85) : Matus.Theming.surfaceVariantOn
                        fieldBg: Matus.Theming.withAlpha(textColor, 0.08)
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
    property var netUiState: ({})
    property var netAutoConnectState: ({})
    property bool hiddenFormOpen: false
    property string hiddenSsid: ""
    property string hiddenPsk: ""
    property bool hiddenFailed: false
    readonly property string hiddenErrorDetail: root.hiddenFailed
        ? (hiddenStderr.text.trim().length > 0
            ? hiddenStderr.text.trim()
            : WifiUi.I18n.tr("nmcli failed to connect (no further detail available)."))
        : ""
    readonly property bool ethernetConnected: !!(root.wiredDevice && root.wiredDevice.connected)
    readonly property bool showEthernet: root.ethernetConnected && !root.showWifiWhileEthernet
    readonly property bool showWifiList: !root.showEthernet
        && Networking.wifiHardwareEnabled
        && Networking.wifiEnabled
        && !!root.wifiDevice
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
    // Exact Matus grouping: connected networks lead SAVED NETWORKS, followed by saved unconnected networks
    readonly property var savedSectionNetworks: root.connectedNetworks.concat(root.savedNetworks)
    readonly property var nearbyNetworks: root.networkGroups.nearby

    implicitHeight: col.implicitHeight

    onActiveChanged: {
        if (root.active) {
            root.openLifecycle();
        } else {
            root.expandedKey = "";
            root.confirmForgetKey = "";
            root.hiddenFormOpen = false;
            root.hiddenFailed = false;
            root.progressVisible = false;
            root.manualScan = false;
            progressShowDelay.stop();
            progressHideTimer.stop();
            autoconnectTriggerTimer.stop();
            toastClearTimer.stop();
            root.statusToastText = "";
            if (root.scanDevice)
                root.setScanning(false);
        }
    }

    // Focus moves to hiddenSsidInput via hiddenDisclosure.onSettledOpen; cleanup runs onSettledClosed.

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
        const next = Object.assign({}, root.netUiState);
        next[name] = Object.assign({}, root.uiStateFor(name), patch);
        root.netUiState = next;
    }

    function isAutoConnectEnabled(name) {
        if (root.netAutoConnectState[name] !== undefined)
            return root.netAutoConnectState[name];
        return true;
    }

    function setAutoConnectState(name, enabled) {
        const next = Object.assign({}, root.netAutoConnectState);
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
        return network.security !== undefined
            && network.security !== WifiSecurityType.Open
            && network.security !== WifiSecurityType.Owe;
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
            return;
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
            return { "connected": [], "saved": [], "nearby": [] };

        const byName = new Map();
        for (const n of root.wifiDevice.networks.values) {
            if (!n.name || n.name.length === 0)
                continue;
            const existing = byName.get(n.name);
            // Multiple APs can share an SSID. A stronger idle AP must never
            // replace the active row and destroy its open share drawer.
            if (!existing || (n.connected && !existing.connected)
                    || (n.connected === existing.connected && (n.signalStrength || 0) > (existing.signalStrength || 0)))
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
            return;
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

    // Matus scan visual timers (auto-scan delays 700ms and caps at 7000ms)
    Timer {
        id: progressShowDelay
        interval: 700
        repeat: false
        onTriggered: {
            if (root.wifiDevice && root.wifiDevice.scannerEnabled) {
                root.progressVisible = true;
                progressHideTimer.restart();
            }
        }
    }

    Timer {
        id: progressHideTimer
        interval: 7000
        repeat: false
        onTriggered: root.progressVisible = false
    }

    // Stop scanner after 20s unless a disclosure/password form is open
    Timer {
        interval: 20000
        running: !!(root.scanDevice && root.scanDevice.scannerEnabled) && root.expandedKey === ""
        onTriggered: root.setScanning(false)
    }

    Timer {
        id: toastClearTimer
        interval: 3000
        repeat: false
        onTriggered: root.statusToastText = ""
    }

    Timer {
        id: connectTimeoutTimer
        property var targetNetwork: null
        interval: 15000
        repeat: false
        onTriggered: {
            if (!targetNetwork || root.pendingNetworkName !== targetNetwork.name)
                return;
            const secured = root.isNetworkSecured(targetNetwork);
            root.pendingNetworkName = "";
            root.setUiState(targetNetwork.name, {
                "connectFailed": true,
                "failReason": WifiUi.I18n.tr("Timed out waiting for a response from the network."),
                "showPasswordInput": secured,
                "isUntrustedAttempt": secured
            });
            if (secured)
                root.expandedKey = targetNetwork.name;
            root.showToast(WifiUi.I18n.tr("Connection timed out"), true);
        }
    }

    Connections {
        target: root.wifiDevice
        function onScannerEnabledChanged() {
            if (root.wifiDevice && root.wifiDevice.scannerEnabled) {
                if (root.manualScan) {
                    root.manualScan = false;
                    root.progressVisible = true;
                    progressHideTimer.restart();
                } else {
                    progressShowDelay.restart();
                }
            } else {
                root.scanDevice = null;
                root.progressVisible = false;
                root.manualScan = false;
                progressShowDelay.stop();
                progressHideTimer.stop();
            }
        }
    }

    // NetworkManager also reports "enabled" on initial enumeration. Only
    // schedule the fallback for a deliberate toggle, never on panel load.
    function requestPower(enabled) {
        autoconnectTriggerTimer.stop();
        Networking.wifiEnabled = enabled;
        if (enabled) autoconnectTriggerTimer.restart();
    }

    Process {
        id: triggerDeviceAutoconnectProc
        command: root.wifiDevice ? ["nmcli", "device", "connect", root.wifiDevice.name] : []
    }

    Timer {
        id: autoconnectTriggerTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.active && Networking.wifiEnabled && root.wifiDevice
                    && !root.wifiConnected && !root.connecting && !root.pendingNetworkName
                    && !root.expandedKey && !root.hiddenFormOpen)
                triggerDeviceAutoconnectProc.running = true;
        }
    }

    Connections {
        target: Networking
        function onWifiEnabledChanged() {
            if (Networking.wifiEnabled) {
                if (root.active && !root.showEthernet && root.wifiDevice) {
                    root.setScanning(true);
                }
            } else {
                if (root.scanDevice)
                    root.setScanning(false);
                if (root.active)
                    offCookie.triggerLeap();
            }
        }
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
                root.showToast(WifiUi.I18n.tr("Connected"), false);
            }
        }
    }

    Connections {
        target: root.wifiDevice ? root.wifiDevice.networks : null
        function onValuesChanged() {
            root.refreshActiveNetwork();
        }
    }

    Process {
        id: statsProc
        command: root.primaryDevice
            ? ["cat", "/sys/class/net/" + root.primaryDevice.name + "/statistics/rx_bytes", "/sys/class/net/" + root.primaryDevice.name + "/statistics/tx_bytes"]
            : []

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
        leftPadding: 0
        rightPadding: 0
        bottomPadding: 4
        spacing: 4

        // Connectivity status banner (None / Portal / Limited)
        Rectangle {
            visible: Networking.connectivity === NetworkConnectivity.None
                || Networking.connectivity === NetworkConnectivity.Portal
                || Networking.connectivity === NetworkConnectivity.Limited
            width: parent.width - col.leftPadding - col.rightPadding
            height: 40
            radius: 16
            color: Matus.Theming.surfaceContainerHighest

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Matus.MatusIcon {
                    text: Networking.connectivity === NetworkConnectivity.None ? "wifi_off" : "warning"
                    font.pixelSize: 18
                    color: Networking.connectivity === NetworkConnectivity.None
                        ? Matus.Theming.error
                        : root.accentColor
                    Layout.alignment: Qt.AlignVCenter
                }

                Matus.MatusText {
                    Layout.fillWidth: true
                    text: root.connectivityLabel()
                    color: Networking.connectivity === NetworkConnectivity.None
                        ? Matus.Theming.error
                        : Matus.Theming.surfaceOn
                    size: 14
                    axes: ({ "wght": 400, "opsz": 18 })
                    elide: Text.ElideRight
                }

                Matus.MatusText {
                    visible: Networking.canCheckConnectivity
                    text: WifiUi.I18n.tr("Recheck")
                    color: Matus.Theming.surfaceOn
                    size: 13
                    axes: ({ "wght": 400, "opsz": 13 })
                    font.underline: recheckArea.containsMouse

                    MouseArea {
                        id: recheckArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Networking.checkConnectivity()
                    }
                }
            }
        }

        // Unconfigured wired cable indicator (visible when cable plugged in without active Ethernet session)
        Rectangle {
            visible: root.wiredDevice !== null && !root.ethernetConnected && root.wiredDevice.hasLink
            width: parent.width - col.leftPadding - col.rightPadding
            height: 50
            radius: 16
            color: Matus.Theming.surfaceContainerHigh

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Matus.MatusIcon {
                    text: "settings_ethernet"
                    font.pixelSize: 18
                    color: Matus.Theming.surfaceVariantOn
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Matus.MatusText {
                        text: WifiUi.I18n.tr("Ethernet")
                        color: Matus.Theming.surfaceOn
                        size: 16
                        axes: ({ "wght": 400, "opsz": 18 })
                    }

                    Matus.MatusText {
                        text: WifiUi.I18n.tr("Cable connected · not configured")
                        color: Matus.Theming.surfaceVariantOn
                        size: 14
                        axes: ({ "wght": 400, "opsz": 13 })
                    }
                }
            }
        }

        // Exact Matus Ethernet connected placeholder view
        Item {
            visible: root.showEthernet
            width: parent.width - col.leftPadding - col.rightPadding
            height: 240

            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12

                Matus.MatusIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "settings_ethernet"
                    color: root.accentColor
                    font.pixelSize: 28
                }

                Matus.MatusText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: WifiUi.I18n.tr("Ethernet Connected")
                    color: Matus.Theming.surfaceOn
                    size: 16
                    axes: ({ "wght": 400, "opsz": 18 })
                }

                Matus.MatusText {
                    visible: !!(root.wiredDevice && root.wiredDevice.linkSpeed > 0)
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.wiredDevice ? WifiUi.I18n.tr("%1 Mbps", root.wiredDevice.linkSpeed) : ""
                    color: Matus.Theming.surfaceOn
                    size: 13
                    features: ({ "tnum": 1 })
                    opacity: 0.78
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8

                    WifiPillButton {
                        text: WifiUi.I18n.tr("Disconnect")
                        fillColor: Matus.Theming.errorContainer
                        textColor: Matus.Theming.errorContainerOn
                        onClicked: {
                            if (root.wiredDevice && root.wiredDevice.network)
                                root.wiredDevice.network.disconnect();
                        }
                    }

                    WifiPillButton {
                        visible: !!root.wifiDevice && Networking.wifiHardwareEnabled
                        text: WifiUi.I18n.tr("Wi-Fi")
                        fillColor: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12)
                        textColor: Matus.Theming.surfaceOn
                        onClicked: {
                            root.showWifiWhileEthernet = true;
                            root.openLifecycle();
                        }
                    }
                }
            }
        }

        // Exact Matus Wi-Fi off / hardware disabled / no adapter state cookie
        Item {
            visible: !root.showEthernet && (!Networking.wifiHardwareEnabled || !Networking.wifiEnabled || !root.wifiDevice)
            width: parent.width - col.leftPadding - col.rightPadding
            height: 240

            WifiUi.MatusWifiCookie {
                id: offCookie
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -4
                opacity: visible ? 1 : 0
                size: 190
                containerColor: root.containerColor
                iconColor: root.containerFg
                textColor: root.containerFg
                iconName: "signal_wifi_off"
                labelText: !Networking.wifiHardwareEnabled
                    ? WifiUi.I18n.tr("Hardware disabled")
                    : (!Networking.wifiEnabled ? WifiUi.I18n.tr("Wi-Fi off") : WifiUi.I18n.tr("No Wi-Fi adapter"))

                Behavior on opacity {
                    Matus.MatusAnim { type: Matus.MatusAnim.SlowEffects }
                }
            }
        }

        // Main Wi-Fi list (SAVED NETWORKS + AVAILABLE NETWORKS + quiet Add hidden network)
        Column {
            id: listCol
            visible: root.showWifiList
            width: parent.width - col.leftPadding - col.rightPadding
            spacing: 4

            // Section 1: SAVED NETWORKS (connected first, then saved sorted by signal)
            Column {
                id: savedSection
                property int pressedIndex: -1

                visible: root.savedSectionNetworks.length > 0
                width: parent.width
                spacing: 4

                WifiUi.MatusSectionHeader {
                    label: WifiUi.I18n.tr("Saved networks")
                    interactive: false
                    accentColor: root.accentColor
                }

                Repeater {
                    model: ScriptModel {
                        values: root.savedSectionNetworks
                    }

                    NetRow {
                        sectionCount: root.savedSectionNetworks.length
                        sectionPressedIndex: savedSection.pressedIndex
                        onPressChanged: (rowIdx, pressed) => {
                            if (pressed)
                                savedSection.pressedIndex = rowIdx;
                            else if (savedSection.pressedIndex === rowIdx)
                                savedSection.pressedIndex = -1;
                        }
                    }
                }
            }

            // 12px visual section gap matching Matus NetworkDetail (12 - 4 spacing = 8px spacer)
            Item {
                visible: root.savedSectionNetworks.length > 0
                width: parent.width
                height: 8
            }

            // Section 2: AVAILABLE NETWORKS (always visible with refresh icon when not scanning)
            Column {
                id: nearbySection
                property int pressedIndex: -1

                width: parent.width
                spacing: 4

                WifiUi.MatusSectionHeader {
                    id: availableHeader
                    label: WifiUi.I18n.tr("Available networks")
                    actionName: WifiUi.I18n.tr("Rescan available networks")
                    interactive: !!root.wifiDevice && !root.progressVisible && !progressShowDelay.running
                        && (!root.wifiDevice.scannerEnabled || root.scanDevice === root.wifiDevice)
                    accentColor: root.accentColor
                    onClicked: root.triggerManualScan()
                }

                Repeater {
                    model: ScriptModel {
                        values: root.nearbyNetworks
                    }

                    NetRow {
                        sectionCount: root.nearbyNetworks.length
                        sectionPressedIndex: nearbySection.pressedIndex
                        onPressChanged: (rowIdx, pressed) => {
                            if (pressed)
                                nearbySection.pressedIndex = rowIdx;
                            else if (nearbySection.pressedIndex === rowIdx)
                                nearbySection.pressedIndex = -1;
                        }
                    }
                }

                // NetworkDetail's empty result and reset action, after discovery settles.
                Column {
                    width: parent.width
                    visible: root.active && root.showWifiList && !root.nearbyNetworks.length
                        && availableHeader.interactive && !root.hiddenFormOpen
                    Matus.MatusText {
                        width: parent.width
                        leftPadding: 4
                        bottomPadding: 4
                        size: 12
                        opacity: Matus.Theming.opacityHint
                        color: Matus.Theming.surfaceOn
                        text: WifiUi.I18n.tr("No networks found")
                    }
                    Matus.MatusIconButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        iconName: "refresh"
                        flat: true
                        buttonSize: 32
                        iconSize: 18
                        active: hovered || activeFocus
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: WifiUi.I18n.tr("Rescan")
                        Accessible.onPressAction: clicked()
                        Keys.onSpacePressed: clicked()
                        Keys.onReturnPressed: clicked()
                        Keys.onEnterPressed: clicked()
                        onClicked: root.triggerManualScan()
                    }
                }
            }

            // Quiet hidden-network trigger / inline Matus form (preserves 100% DY feature parity)
            Item {
                width: parent.width
                height: 6
            }

            Rectangle {
                id: hiddenTogglePill
                visible: !root.hiddenFormOpen && hiddenDisclosure.height <= 1
                width: parent.width
                height: 32
                radius: 16
                opacity: root.hiddenFormOpen ? 0 : 1
                color: Matus.Theming.withAlpha(
                    Matus.Theming.surfaceOn,
                    hiddenPillArea.containsPress ? 0.12 : (hiddenPillArea.containsMouse ? 0.08 : 0)
                )
                Behavior on opacity {
                    Matus.MatusAnim { type: Matus.MatusAnim.FastEffects }
                }
                Behavior on color {
                    Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                }

                Matus.MatusRipple {
                    id: hiddenPillRipple
                    anchors.fill: parent
                    cornerRadius: 18
                    rippleColor: Matus.Theming.surfaceOn
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    z: 1

                    Matus.MatusIcon {
                        text: "add"
                        font.pixelSize: 16
                        color: hiddenPillArea.containsMouse
                            ? root.accentColor
                            : Matus.Theming.surfaceVariantOn
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Matus.MatusText {
                        text: WifiUi.I18n.tr("Add hidden network")
                        size: 13
                        axes: ({ "wght": 400, "opsz": 13 })
                        color: hiddenPillArea.containsMouse
                            ? Matus.Theming.surfaceOn
                            : Matus.Theming.surfaceVariantOn
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: hiddenPillArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: function (mouse) {
                        hiddenPillRipple.triggerRipple(mouse.x, mouse.y);
                    }
                    onClicked: root.hiddenFormOpen = true
                }
            }

            WifiUi.MatusDisclosure {
                id: hiddenDisclosure
                width: parent.width
                panel: root
                expanded: root.hiddenFormOpen
                contentHeight: hiddenCol.implicitHeight

                onSettledOpen: {
                    if (root.hiddenFormOpen)
                        hiddenSsidInput.focusInput();
                }

                onSettledClosed: {
                    if (root.hiddenFormOpen)
                        return;
                    if (typeof hiddenSsidInput.blurInput === "function")
                        hiddenSsidInput.blurInput();
                    if (typeof hiddenPskInput.blurInput === "function")
                        hiddenPskInput.blurInput();
                    root.hiddenFailed = false;
                    hiddenSsidInput.clear();
                    hiddenPskInput.clear();
                }

                Rectangle {
                    width: parent.width
                    height: hiddenCol.implicitHeight
                    y: hiddenDisclosure.contentY
                    opacity: hiddenDisclosure.contentOpacity
                    radius: 16
                    color: Matus.Theming.surfaceContainerHigh
                    enabled: root.hiddenFormOpen

                    Column {
                        id: hiddenCol
                        width: parent.width
                        leftPadding: 14
                        rightPadding: 14
                        topPadding: 18
                        bottomPadding: 14
                        spacing: 12

                        WifiUi.MatusWifiInput {
                            id: hiddenSsidInput
                            width: parent.width - hiddenCol.leftPadding - hiddenCol.rightPadding
                            label: WifiUi.I18n.tr("Network name (SSID)")
                            accentColor: root.accentColor
                            surfaceBg: Matus.Theming.surfaceContainerHigh
                            onTextChanged: root.hiddenSsid = text
                            onAccepted: hiddenPskInput.focusInput()
                        }

                        WifiUi.MatusWifiInput {
                            id: hiddenPskInput
                            width: parent.width - hiddenCol.leftPadding - hiddenCol.rightPadding
                            label: WifiUi.I18n.tr("Password (leave blank if open)")
                            isPassword: true
                            isError: root.hiddenFailed
                            accentColor: root.accentColor
                            surfaceBg: Matus.Theming.surfaceContainerHigh
                            onTextChanged: root.hiddenPsk = text
                            onAccepted: root.connectHidden()
                        }

                        Matus.MatusText {
                            visible: root.hiddenFailed
                            width: parent.width - hiddenCol.leftPadding - hiddenCol.rightPadding
                            text: root.hiddenErrorDetail
                            color: Matus.Theming.error
                            size: 12
                            axes: ({ "wght": 400, "opsz": 13 })
                            wrapMode: Text.WordWrap
                        }

                        Row {
                            width: parent.width - hiddenCol.leftPadding - hiddenCol.rightPadding
                            spacing: 8

                            WifiPillButton {
                                width: (parent.width - 8) / 2
                                text: WifiUi.I18n.tr("Cancel")
                                fillColor: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12)
                                textColor: Matus.Theming.surfaceOn
                                onClicked: root.hiddenFormOpen = false
                            }

                            WifiPillButton {
                                width: (parent.width - 8) / 2
                                enabled: hiddenSsidInput.text.trim().length > 0
                                text: WifiUi.I18n.tr("Connect")
                                fillColor: root.accentColor
                                textColor: root.accentFg
                                onClicked: root.connectHidden()
                            }
                        }
                    }
                }
            }
        }
    }
}
