pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import "../calendar" as CalParts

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
                renderType: Text.QtRendering
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: Sys.netDown > 0 || Sys.netUp > 0
                Layout.preferredHeight: 22
                Layout.preferredWidth: netSpeedRow.implicitWidth + 12
                radius: 11
                color: Theme.m3.surface_container_high ?? "#21242d"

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
                        renderType: Text.QtRendering
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 22
                Layout.preferredWidth: upRow.implicitWidth + 14
                radius: 11
                color: Theme.m3.surface_container_high ?? "#21242d"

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
                        renderType: Text.QtRendering
                    }
                }
            }
        }

        // Three Caelestia Multi-Color Resource Rings
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // CPU Ring (Sky)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 102
                radius: 18
                color: Theme.m3.surface_container_high ?? "#21242d"

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 54
                        height: 54

                        CalParts.CalRing {
                            anchors.fill: parent
                            thickness: 5.5
                            value: Sys.cpu
                            progressColor: LockPalette.sky
                            trackColor: Qt.alpha(LockPalette.sky, 0.16)
                            Behavior on value { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: card.cpuPct + "%"
                            font.family: "Google Sans Flex"
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            color: LockPalette.ink
                            renderType: Text.QtRendering
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Sys.temp > 0 ? ("CPU · " + Math.round(Sys.temp) + "°") : (Sys.cpuMhz > 0 ? ((Sys.cpuMhz / 1000).toFixed(1) + " GHz") : "CPU")
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.inkMuted
                        renderType: Text.QtRendering
                    }
                }
            }

            // Memory Ring (Lavender)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 102
                radius: 18
                color: Theme.m3.surface_container_high ?? "#21242d"

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 54
                        height: 54

                        CalParts.CalRing {
                            anchors.fill: parent
                            thickness: 5.5
                            value: Sys.ram
                            progressColor: LockPalette.lavender
                            trackColor: Qt.alpha(LockPalette.lavender, 0.16)
                            Behavior on value { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: card.ramPct + "%"
                            font.family: "Google Sans Flex"
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            color: LockPalette.ink
                            renderType: Text.QtRendering
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Sys.ramTotalGb > 0 ? (Sys.ramUsedGb.toFixed(1) + "/" + Math.round(Sys.ramTotalGb) + "G") : "Memory"
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.inkMuted
                        renderType: Text.QtRendering
                    }
                }
            }

            // GPU / Disk Ring (Coral / Amber)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 102
                radius: 18
                color: Theme.m3.surface_container_high ?? "#21242d"

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 54
                        height: 54

                        CalParts.CalRing {
                            anchors.fill: parent
                            thickness: 5.5
                            value: card.hasGpu ? Sys.gpu : Sys.disk
                            progressColor: card.hasGpu ? LockPalette.coral : LockPalette.amber
                            trackColor: Qt.alpha(card.hasGpu ? LockPalette.coral : LockPalette.amber, 0.16)
                            Behavior on value { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: card.hasGpu
                                ? (Math.round(Math.max(0, Math.min(1, Sys.gpu)) * 100) + "%")
                                : (card.diskPct + "%")
                            font.family: "Google Sans Flex"
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            color: LockPalette.ink
                            renderType: Text.QtRendering
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: card.hasGpu
                            ? (Sys.gpuTemp > 0 ? ("GPU · " + Math.round(Sys.gpuTemp) + "°") : "GPU")
                            : (Sys.diskFreeGb > 0 ? (Math.round(Sys.diskFreeGb) + "G free") : "Disk")
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.inkMuted
                        renderType: Text.QtRendering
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
                    color: Theme.m3.surface_container_high ?? "#21242d"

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
                            renderType: Text.QtRendering
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
