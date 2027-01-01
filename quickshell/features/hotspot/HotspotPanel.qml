pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl
import "../../modules/lucidwifi" as Radio

Column {
    id: panel
    required property var hotspot
    readonly property var tone: Theme.toneFor("connectivity")
    property int resizingRows: 0
    property string drawer: ""
    property bool closingEditor: false
    readonly property bool editing: drawer === "edit"
    readonly property bool editable: hotspot.ready && !hotspot.busy
    readonly property string networkName: nameField.text.trim()
    readonly property bool edited: networkName !== hotspot.ssid || passwordField.text !== hotspot.password
    readonly property string validation: {
        if (!editing) return "";
        if (!networkName || /[\x00-\x1f]/.test(networkName)
                || encodeURIComponent(networkName).replace(/%../g, "_").length > 32)
            return "Use a network name of 1–32 bytes.";
        if (!/^[ -~]{8,63}$/.test(passwordField.text) && !/^[0-9a-fA-F]{64}$/.test(passwordField.text))
            return "Use 8–63 printable ASCII characters or a 64-digit hexadecimal key.";
        return "";
    }
    readonly property bool canPower: editable && (hotspot.active || (hotspot.sharingAvailable && !validation))
    spacing: 12

    function credentials(): var {
        return { ssid: networkName, password: passwordField.text, compatible: hotspot.compatible };
    }

    function power(): void {
        if (!canPower) return;
        if (hotspot.active) hotspot.request("stop");
        else hotspot.request("start", editing ? credentials() : null);
    }

    function showDrawer(next: string): void {
        closingEditor = editing && next === "";
        passwordField.revealed = false;
        if (next === "edit") {
            if (!hotspot.restartNeeded) hotspot.feedback = "";
            nameField.text = hotspot.ssid;
            passwordField.text = hotspot.password;
        }
        drawer = next;
        if (editing) {
            nameField.focusInput();
        } else {
            nameField.blurInput();
            passwordField.blurInput();
        }
    }

    Connections {
        target: panel.hotspot
        function onSaved() { panel.showDrawer(""); }
        function onActiveChanged() {
            if (panel.hotspot.active && panel.editing && panel.hotspot.action === "start") panel.showDrawer("");
        }
        function onSsidChanged() { if (panel.drawer === "qr") panel.showDrawer(""); }
        function onPasswordChanged() { if (panel.drawer === "qr") panel.showDrawer(""); }
    }

    Radio.MatusDeviceRow {
        id: network
        width: parent.width
        tone: panel.tone
        rowIndex: 0
        rowCount: 1
        pressedIndex: -1
        connected: panel.hotspot.active && !expanded
        expanded: panel.drawer !== ""
        enabled: panel.editable
        title: panel.hotspot.ssid || "Wi-Fi hotspot"
        subtitle: {
            if (!panel.hotspot.ready) return panel.hotspot.statusError ? "Unavailable" : "Checking…";
            if (panel.hotspot.busy) return "Updating…";
            if (panel.hotspot.restartNeeded) return "Restart to apply changes";
            if (!panel.hotspot.active) return "Off";
            const count = panel.hotspot.clients;
            return !count ? "Sharing" : count === 1 ? "1 device connected" : count + " devices connected";
        }
        icon: "wifi_tethering"
        onActivated: panel.showDrawer(expanded ? "" : "edit")

        actions: [
            Radio.MatusActionIcon {
                visible: !panel.editing && !panel.hotspot.restartNeeded
                text: panel.drawer === "qr" ? "close" : "qr_code_2"
                restColor: network.ink
                hoverColor: network.muted
                Accessible.name: panel.drawer === "qr" ? "Hide QR code" : "Show QR code"
                onClicked: panel.showDrawer(panel.drawer === "qr" ? "" : "qr")
            },
            Radio.MatusActionIcon {
                text: panel.editing ? "expand_less" : "edit"
                restColor: network.ink
                hoverColor: network.muted
                Accessible.name: panel.editing ? "Close settings" : "Edit hotspot"
                onClicked: panel.showDrawer(panel.editing ? "" : "edit")
            }
        ]

        details: Radio.MatusDisclosure {
            id: reveal
            panel: panel
            width: parent.width
            expanded: network.expanded
            contentHeight: contents.implicitHeight + 14
            onSettledClosed: {
                panel.closingEditor = false;
                nameField.text = "";
                passwordField.text = "";
            }
            Column {
                id: contents
                x: 14
                width: parent.width - 2 * x
                opacity: reveal.contentOpacity
                enabled: panel.editing || panel.drawer === "qr"
                spacing: 14
                Rectangle { width: parent.width; height: 1; color: Qt.alpha(network.ink, 0.12) }
                Loader {
                    width: parent.width
                    active: panel.drawer === "qr"
                    visible: active
                    sourceComponent: HotspotShare {
                        ssid: panel.hotspot.ssid
                        password: panel.hotspot.password
                        sharing: panel.hotspot.active
                    }
                }
                Column {
                    width: parent.width
                    visible: panel.editing || panel.closingEditor
                    spacing: 14
                    Radio.MatusWifiInput {
                        id: nameField
                        width: parent.width
                        label: "Network name"
                        accentColor: panel.tone.accent
                        onAccepted: passwordField.focusInput()
                    }
                    Radio.MatusWifiInput {
                        id: passwordField
                        width: parent.width
                        label: "Password"
                        isPassword: true
                        accentColor: panel.tone.accent
                        onAccepted: if (save.enabled) save.clicked()
                    }
                    Matus.MatusText {
                        width: parent.width
                        visible: text !== ""
                        text: panel.validation
                        size: 12
                        wrapMode: Text.WordWrap
                    }
                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Action {
                            text: "Cancel"
                            onClicked: panel.showDrawer("")
                        }
                        Action {
                            id: save
                            text: "Save"
                            active: true
                            enabled: panel.editable && panel.edited && !panel.validation
                            onClicked: panel.hotspot.request("set-config", panel.credentials())
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        width: parent.width
        spacing: 10
        Matus.MatusIcon {
            Layout.leftMargin: 4
            text: "router"
            font.pixelSize: 18
            color: Matus.Theming.surfaceVariantOn
        }
        Column {
            Layout.fillWidth: true
            spacing: 2
            Matus.MatusText { text: "Use 2.4 GHz"; size: 14 }
            Matus.MatusText {
                width: parent.width
                text: panel.hotspot.active ? "Stop sharing to change this setting." : "For devices that can’t connect on 5 GHz"
                size: 12
                color: Matus.Theming.surfaceVariantOn
                wrapMode: Text.WordWrap
            }
        }
        Radio.MatusWifiToggle {
            checked: panel.hotspot.compatible
            enabled: panel.editable && !panel.hotspot.active
            Accessible.name: "Use 2.4 GHz"
            accentColor: panel.tone.accent
            accentFg: panel.tone.onAccent
            onToggled: panel.hotspot.request("set-band")
        }
    }

    Matus.MatusText {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: panel.hotspot.statusError || panel.hotspot.feedback
            || (!panel.hotspot.sharingAvailable ? "Install dnsmasq to share your connection." : "")
        size: 12
        color: Matus.Theming.surfaceVariantOn
    }

    Column {
        visible: panel.hotspot.active && panel.hotspot.ready
        width: parent.width
        spacing: 4
        Radio.MatusSectionHeader { label: "Connected devices" }
        Matus.MatusText {
            width: parent.width
            leftPadding: 4
            visible: !panel.hotspot.clients
            text: panel.hotspot.clients === null ? "Device details unavailable" : "No devices connected yet"
            size: 12
            color: Matus.Theming.surfaceVariantOn
        }
        Repeater {
            model: panel.hotspot.devices.length
            delegate: Rectangle {
                id: client
                required property int index
                readonly property var peer: panel.hotspot.devices[index] ?? ({})
                width: parent.width
                height: 50
                color: Matus.Theming.surfaceContainerHigh
                topLeftRadius: index === 0 ? 16 : 6
                bottomLeftRadius: index === panel.hotspot.devices.length - 1 ? 16 : 6
                topRightRadius: topLeftRadius
                bottomRightRadius: bottomLeftRadius
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10
                    Matus.MatusIcon { text: "devices"; font.pixelSize: 18; color: Matus.Theming.surfaceOn }
                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Matus.MatusText { text: client.peer.ip || "Connected device"; size: 14 }
                        Matus.MatusText { text: client.peer.address ?? ""; size: 12; color: Matus.Theming.surfaceVariantOn }
                    }
                    Matus.MatusText { text: client.peer.signal != null ? client.peer.signal + " dBm" : ""; size: 12 }
                }
            }
        }
    }

    component Action: MatusCtrl.MatusExpressiveButton {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        buttonHeight: 32
        chipIcon: false
        fontWeightAxis: 400
        motionEnabled: false
        accentColor: panel.tone.accent
        onAccentColor: panel.tone.onAccent
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Keys.onPressed: event => {
            if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return;
            event.accepted = true;
            if (!event.isAutoRepeat) clicked();
        }
        border.width: activeFocus ? 1 : 0
        border.color: Matus.Theming.surfaceOn
    }
}
