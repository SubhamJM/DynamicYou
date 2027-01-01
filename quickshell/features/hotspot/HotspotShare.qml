pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../modules/matusnip" as Matus

// Instantiated only while the user is sharing. Keep credentials off the command line.
Item {
    id: share
    required property string ssid
    required property string password
    required property bool sharing
    property var rows: []
    implicitHeight: 158

    function escapeField(value: string): string {
        return value.replace(/[\\;,:"]/g, "\\$&");
    }

    Process {
        id: encoder
        command: ["qrencode", "-t", "ASCII", "-m", "0", "-l", "M", "-8"]
        stdinEnabled: true
        onStarted: {
            write("WIFI:T:WPA;S:" + share.escapeField(share.ssid) + ";P:" + share.escapeField(share.password) + ";;");
            stdinEnabled = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                share.rows = this.text.split("\n").filter(line => line.length > 0);
                qr.requestPaint();
            }
        }
    }
    Component.onCompleted: encoder.running = true

    // Same integer modules and four-module quiet zone as lucidwifi/WifiShare.
    Rectangle {
        id: paper
        width: share.height
        height: width
        radius: 12
        visible: share.rows.length > 0
        color: "white"
        Canvas {
            id: qr
            anchors.fill: parent
            smooth: false
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const n = share.rows.length;
                if (!n) return;
                const unit = Math.floor(width / (n + 8));
                const offset = Math.floor((width - n * unit) / 2);
                ctx.fillStyle = "#000000";
                for (let y = 0; y < n; ++y)
                    for (let x = 0; x < n; ++x)
                        if (share.rows[y].charAt(2 * x) === "#")
                            ctx.fillRect(offset + x * unit, offset + y * unit, unit, unit);
            }
        }
    }
    Column {
        anchors.left: paper.visible ? paper.right : parent.left
        anchors.leftMargin: paper.visible ? 16 : 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Matus.MatusText {
            width: parent.width
            text: paper.visible ? "Scan to join" : encoder.running ? "Preparing code…" : "QR code unavailable"
            size: 15
            wrapMode: Text.WordWrap
        }
        Matus.MatusText {
            width: parent.width
            text: paper.visible ? (share.sharing ? "Open the camera on your phone and point it at the code." : "Turn on the hotspot before scanning.")
                : encoder.running ? "" : "Check that qrencode is installed, then try again."
            color: Matus.Theming.surfaceVariantOn
            size: 12
            wrapMode: Text.WordWrap
        }
    }
}
