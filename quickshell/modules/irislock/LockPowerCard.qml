pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import qs
import qs.services

LockCardFrame {
    id: card

    property string pendingAction: ""

    readonly property bool wifiUp: NetworkState.wifiConnected
    readonly property bool wiredUp: NetworkState.wiredConnected
    readonly property string netLabel: wiredUp ? "Ethernet" : (wifiUp ? (NetworkState.wifiNetworkName || "Wi-Fi") : "Offline")
    readonly property string netIcon: wiredUp ? "lan" : (wifiUp ? "wifi" : "wifi_off")

    readonly property bool btOn: BluetoothStatus.enabled
    readonly property bool btConnected: BluetoothStatus.connected
    readonly property string btLabel: btConnected
        ? (BluetoothStatus.firstActiveDevice?.name || (BluetoothStatus.activeDeviceCount + " connected"))
        : (btOn ? "On" : "Off")

    readonly property bool battAvail: Battery.available
    readonly property int battPct: Battery.percent
    readonly property bool battCharging: Battery.isCharging || Battery.isPluggedIn
    readonly property bool battLow: battAvail && battPct <= 20 && !battCharging

    function triggerPower(id: string): void {
        if (card.pendingAction === id) {
            card.pendingAction = "";
            confirmReset.stop();
            Power.run(id, true);
        } else {
            card.pendingAction = id;
            confirmReset.restart();
        }
    }

    Timer {
        id: confirmReset
        interval: 3200
        onTriggered: card.pendingAction = ""
    }

    implicitHeight: mainCol.implicitHeight + 32

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 10

        // Live Connectivity + Battery Status Pills (Sky · Lavender · Mint/Amber/Coral)
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            // Network Chip (Sky Blue)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 14
                color: "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Text {
                        text: card.netIcon
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        renderType: Text.CurveRendering
                        color: (card.wifiUp || card.wiredUp) ? LockPalette.sky : LockPalette.inkMuted
                    }

                    Text {
                        Layout.fillWidth: true
                        text: card.netLabel
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: LockPalette.ink
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                    }
                }
            }

            // Bluetooth Chip (Lavender)
            Rectangle {
                visible: BluetoothStatus.available
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 14
                color: "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Text {
                        text: card.btConnected ? "bluetooth_connected" : (card.btOn ? "bluetooth" : "bluetooth_disabled")
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        renderType: Text.CurveRendering
                        color: card.btConnected
                            ? LockPalette.lavender
                            : (card.btOn ? Qt.alpha(LockPalette.lavender, 0.8) : LockPalette.inkMuted)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: card.btLabel
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: LockPalette.ink
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                    }
                }
            }

            // Battery Chip (Mint / Amber / Coral)
            Rectangle {
                visible: card.battAvail
                Layout.preferredHeight: 34
                Layout.preferredWidth: battRow.implicitWidth + 18
                radius: 14
                color: card.battLow ? LockPalette.coralBg : (LockPalette.raised)

                RowLayout {
                    id: battRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: card.battCharging ? "battery_charging_full" : "battery_std"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        renderType: Text.CurveRendering
                        color: card.battLow
                            ? LockPalette.coral
                            : Theme.useRoleAccents ? Theme.toneFor("battery").accent
                            : (card.battCharging ? LockPalette.mint : LockPalette.amber)
                    }

                    Text {
                        text: card.battCharging ? (card.battPct + "% · AC") : (card.battPct + "%")
                        font.family: "Google Sans Flex"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        color: card.battLow ? LockPalette.coral : LockPalette.ink
                        renderType: Text.NativeRendering
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Qt.alpha(LockPalette.ink, 0.12)
        }
        // Power Actions Row (2-click confirm safety with distinct Lavender · Amber · Coral accents)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: [
                    { id: "suspend", icon: "bedtime", label: "Sleep", confirmLabel: "Confirm?", tint: LockPalette.lavender, tintBg: LockPalette.lavenderBg },
                    { id: "reboot", icon: "restart_alt", label: "Restart", confirmLabel: "Confirm?", tint: LockPalette.amber, tintBg: LockPalette.amberBg },
                    { id: "shutdown", icon: "power_settings_new", label: "Power off", confirmLabel: "Confirm?", tint: LockPalette.coral, tintBg: LockPalette.coralBg }
                ]

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool confirming: card.pendingAction === modelData.id

                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: ButtonShape.radius(height, pMa.containsPress, confirming)
                    Behavior on radius { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    color: confirming
                        ? modelData.tintBg
                        : (pMa.containsMouse
                            ? (LockPalette.hover)
                            : (LockPalette.raised))
                    scale: pMa.pressed ? 0.96 : 1.0
                    Behavior on scale { NumberAnimation { duration: 80 } }
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: modelData.icon
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 16
                            font.variableAxes: ({ "FILL": confirming ? 1 : 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                            renderType: Text.CurveRendering
                            color: (confirming || pMa.containsMouse) ? modelData.tint : LockPalette.inkMuted
                        }

                        Text {
                            text: confirming ? modelData.confirmLabel : modelData.label
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: confirming ? modelData.tint : LockPalette.ink
                            renderType: Text.NativeRendering
                        }
                    }

                    MouseArea {
                        id: pMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.triggerPower(modelData.id)
                    }
                }
            }
        }
    }
}
