pragma ComponentBehavior: Bound

import QtQuick
import "." as WifiUi
import "../matusnip" as Matus

// Saved Wi-Fi network share QR view styled with Matus tokens (password read on open, cleared on close).
Item {
    id: share

    required property string ssid
    property bool compact: false
    property int qrSize: share.compact ? 144 : 156
    property bool revealed: false
    property bool copied: false
    property color accentColor: Matus.Theming.primary
    property color accentFg: Matus.Theming.primaryOn
    property color textColor: Matus.Theming.surfaceOn
    property color subtextColor: Matus.Theming.surfaceVariantOn
    property color fieldBg: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.06)

    readonly property var info: WifiUi.Net.sharedSsid === share.ssid ? WifiUi.Net.shared : ({})
    readonly property bool loading: WifiUi.Net.sharedSsid === share.ssid && WifiUi.Net.shareLoading
    readonly property var rows: share.info.qr || []
    readonly property bool open: share.info.security === "nopass"
    readonly property string problem: {
        if (share.loading || share.info.found === undefined)
            return "";
        if (!share.info.found)
            return WifiUi.I18n.tr("There is no saved profile for this network, so there is nothing to share.");
        if (share.info.security === "enterprise")
            return WifiUi.I18n.tr("This network signs in with an account, not a password a phone could scan.");
        if (!share.open && !share.info.psk)
            return share.info.agentOwned
                ? WifiUi.I18n.tr("The password is kept in your keyring, not by NetworkManager, so it can't be read from here.")
                : WifiUi.I18n.tr("No password is saved for this network.");
        return "";
    }
    readonly property bool ready: share.problem === "" && share.info.found === true
    // High-contrast optical colors required for reliable phone camera scanning
    readonly property color paper: "#ffffff"
    readonly property color ink: "#000000"

    implicitHeight: share.qrSize
    // Required ssid is set before completion. Read it only once per opening.
    property bool mounted: false
    Component.onCompleted: {
        mounted = true;
        WifiUi.Net.loadShare(share.ssid);
    }
    Component.onDestruction: WifiUi.Net.clearShare(share.ssid)
    onSsidChanged: {
        share.revealed = false;
        share.copied = false;
        if (mounted) WifiUi.Net.loadShare(share.ssid);
    }

    Timer {
        id: copiedTimer
        interval: 1600
        onTriggered: share.copied = false
    }

    component QrTile: Rectangle {
        width: share.qrSize
        height: share.qrSize
        radius: 14
        color: share.paper

        Canvas {
            id: qr
            anchors.fill: parent
            visible: share.rows.length > 0
            smooth: false
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const rows = share.rows;
                const n = rows.length;
                if (n === 0)
                    return;
                const m = Math.max(1, Math.floor(share.qrSize / (n + 8)));
                const ox = Math.floor((width - m * n) / 2);
                const oy = Math.floor((height - m * n) / 2);
                ctx.fillStyle = share.ink;
                for (let y = 0; y < n; y++) {
                    const row = rows[y];
                    for (let x = 0; x < row.length; x++) {
                        if (row.charAt(x) === "1")
                            ctx.fillRect(ox + x * m, oy + y * m, m, m);
                    }
                }
            }

            Connections {
                target: share
                function onRowsChanged() { qr.requestPaint(); }
                function onInkChanged() { qr.requestPaint(); }
            }
        }

        Matus.MatusText {
            anchors.centerIn: parent
            width: parent.width - 28
            visible: share.rows.length === 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: share.loading
                ? WifiUi.I18n.tr("Reading…")
                : (share.ready ? WifiUi.I18n.tr("Install qrencode to show a code.") : WifiUi.I18n.tr("No code"))
            color: Matus.Theming.withAlpha(share.ink, 0.6)
            size: 12
            axes: ({ "wght": 450, "opsz": 13 })
        }
    }

    component Details: Column {
        spacing: 8
        Matus.MatusText {
            width: parent.width
            text: share.problem ? WifiUi.I18n.tr("Unable to share")
                : share.rows.length || !share.ready ? WifiUi.I18n.tr("Scan to join") : WifiUi.I18n.tr("Wi-Fi password")
            size: 15
            axes: ({ "wght": 540, "opsz": 16 })
            color: share.textColor
            elide: Text.ElideRight
        }
        Matus.MatusText {
            visible: share.problem !== "" || share.open
            width: parent.width
            wrapMode: Text.Wrap
            text: share.problem || WifiUi.I18n.tr("No password needed")
            color: share.problem ? Matus.Theming.error : share.subtextColor
            size: 12
            axes: ({ "wght": 425, "opsz": 13 })
            maximumLineCount: 7
            elide: Text.ElideRight
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: 10
            visible: !share.problem && !share.open
            enabled: share.ready
            color: share.fieldBg

            Matus.MatusText {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: eye.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                // Fixed row of dots so hidden state never leaks password length
                textFormat: Text.PlainText
                text: !share.ready ? "" : share.revealed ? (share.info.psk || "") : "••••••••••"
                color: share.textColor
                size: 13
                axes: ({ "wght": 450, "opsz": 13 })
                font.letterSpacing: share.revealed ? 0.3 : 2
                elide: Text.ElideRight
            }

            Rectangle {
                id: eye
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: 14
                color: Matus.Theming.withAlpha(
                    share.textColor,
                    shareEyeArea.containsPress ? 0.12 : (shareEyeArea.containsMouse ? 0.08 : 0)
                )
                scale: shareEyeArea.containsPress ? 0.90 : 1.0
                transformOrigin: Item.Center

                Behavior on color {
                    Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Matus.MatusIcon {
                    anchors.centerIn: parent
                    text: share.revealed ? "visibility_off" : "visibility"
                    font.pixelSize: 16
                    fill: 0
                    color: (shareEyeArea.containsMouse || shareEyeArea.containsPress)
                        ? share.textColor
                        : share.subtextColor

                    Behavior on color {
                        Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                    }
                }

                MouseArea {
                    id: shareEyeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: share.revealed = !share.revealed
                }
            }
        }

        WifiUi.MatusRadioButton {
            visible: !share.problem && !share.open
            enabled: share.ready
            width: parent.width
            fillColor: share.accentColor
            textColor: share.accentFg
            text: share.copied ? WifiUi.I18n.tr("Copied") : WifiUi.I18n.tr("Copy password")
            onClicked: {
                WifiUi.Net.copyShared();
                share.copied = true;
                copiedTimer.restart();
            }
        }
    }

    QrTile { id: tile }
    Details {
        anchors.left: tile.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.verticalCenter: tile.verticalCenter
    }
}
