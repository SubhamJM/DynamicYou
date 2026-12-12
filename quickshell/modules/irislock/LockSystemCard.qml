pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs

LockCardFrame {
    id: card

    readonly property int cpuPct: Math.round(Math.max(0, Math.min(1, Sys.cpu)) * 100)
    readonly property int ramPct: Math.round(Math.max(0, Math.min(1, Sys.ram)) * 100)
    readonly property int diskPct: Math.round(Math.max(0, Math.min(1, Sys.disk)) * 100)
    readonly property bool hasGpu: Sys.gpu >= 0
    readonly property string uptimeStr: Sys.duration(Sys.uptime) || "Active"
    readonly property string osLabel: String(Sys.info?.os || "Linux").replace(" Linux", "")
    readonly property string cpuShort: {
        const m = String(Sys.info?.cpuModel || "CPU").trim();
        return m.replace(/(?:\d+th Gen )?Intel\s+/gi, "").replace(/AMD\s+/gi, "").trim();
    }
    readonly property string gpuShort: {
        const g = String(Sys.info?.gpuModel || "").trim();
        if (!g) return "";
        const m = g.match(/\[([^\]]+)\]/);
        return (m ? m[1] : g.replace(/NVIDIA Corporation |Advanced Micro Devices |Intel Corporation /gi, "")).slice(0, 18);
    }
    readonly property string kernelShort: String(Sys.info?.kernel || "").split("-")[0]

    implicitHeight: mainCol.implicitHeight + 34

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 17
        spacing: 10

        // Header + Live Net Throughput + Uptime
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "System"
                font.family: "Google Sans Flex"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: LockPalette.ink
                renderType: Text.NativeRendering
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: Sys.netDown > 0 || Sys.netUp > 0
                Layout.preferredHeight: 22
                Layout.preferredWidth: netSpeedRow.implicitWidth + 12
                radius: 11
                color: LockPalette.raised

                RowLayout {
                    id: netSpeedRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: "swap_vert"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 12
                        renderType: Text.CurveRendering
                        color: LockPalette.sky
                    }
                    Text {
                        text: Sys.rate(Sys.netDown)
                        font.family: "Google Sans Flex"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.inkMuted
                        renderType: Text.NativeRendering
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 22
                Layout.preferredWidth: upRow.implicitWidth + 14
                radius: 11
                color: LockPalette.raised

                RowLayout {
                    id: upRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: "schedule"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 12
                        renderType: Text.CurveRendering
                        color: LockPalette.amber
                    }
                    Text {
                        text: "Up " + card.uptimeStr
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.inkMuted
                        renderType: Text.NativeRendering
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7
            Repeater {
                model: 3
                delegate: RowLayout {
                    required property int index
                    readonly property real usage: Math.max(0, Math.min(1, [Sys.cpu, Sys.ram, card.hasGpu ? Sys.gpu : Sys.disk][index]))
                    readonly property color accent: [LockPalette.sky, LockPalette.mint, LockPalette.lavender][index]
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.preferredWidth: 54
                        text: ["CPU", "Memory", card.hasGpu ? "GPU" : "Disk"][parent.index]
                        color: LockPalette.ink
                        font.family: "Google Sans Flex"
                        font.pixelSize: 13
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 5
                        radius: 2
                        color: Qt.alpha(parent.accent, 0.15)
                        Rectangle {
                            width: parent.width * parent.parent.usage
                            height: parent.height
                            radius: parent.radius
                            color: parent.parent.accent
                            Behavior on width { NumberAnimation { duration: 220 } }
                        }
                    }
                    Text {
                        Layout.preferredWidth: 32
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(parent.usage * 100) + "%"
                        color: parent.accent
                        font.pixelSize: 12
                    }
                    Text {
                        Layout.preferredWidth: 77
                        horizontalAlignment: Text.AlignRight
                        text: [Sys.temp > 0 ? Math.round(Sys.temp) + "°" : (Sys.cpuMhz / 1000).toFixed(1) + " GHz",
                            Sys.ramUsedGb.toFixed(1) + "/" + Math.round(Sys.ramTotalGb) + " GB",
                            card.hasGpu ? (Sys.gpuTemp > 0 ? Math.round(Sys.gpuTemp) + "°" : "") : Math.round(Sys.diskFreeGb) + " GB free"][parent.index]
                        color: LockPalette.inkMuted
                        font.pixelSize: 11
                    }
                }
            }
        }

        // Caelestia Compact Fetch Spec Grid (OS · Hardware · Kernel · Storage)
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 6
            columnSpacing: 6

            Repeater {
                model: [
                    { icon: "deployed_code", label: card.osLabel + (Sys.info?.packages ? (" · " + Sys.info.packages + "p") : ""), tint: LockPalette.lavender },
                    { icon: "memory", label: card.cpuShort + (Sys.info?.cores ? (" · " + Sys.info.cores + "t") : ""), tint: LockPalette.sky },
                    { icon: "hard_drive", label: "Disk " + card.diskPct + "% · " + Math.round(Sys.diskFreeGb) + "G", tint: LockPalette.amber },
                    { icon: "terminal", label: (card.hasGpu && card.gpuShort) ? card.gpuShort : ("Linux " + (card.kernelShort || "Hyprland")), tint: LockPalette.mint }
                ]

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 12
                    color: LockPalette.raised

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        Text {
                            text: modelData.icon
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 13
                            renderType: Text.CurveRendering
                            color: modelData.tint
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label
                            font.family: "Google Sans Flex"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            color: LockPalette.ink
                            renderType: Text.NativeRendering
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
