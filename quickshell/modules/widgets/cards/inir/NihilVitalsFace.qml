// Based on iNiR by snowarch (https://github.com/snowarch/inir).
// Modified for Dynamic You. See NOTICE and LICENSE in this directory.
pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs
import "../.."

NihilFace {
    id: root

    readonly property var readings: {
        const list = []
        if (root.widget.showCpu) list.push({ name: Translation.tr("CPU"), glyph: "memory", level: Sys.cpu, value: Math.round(Sys.cpu * 100) + "%" })
        if (root.widget.showMemory) list.push({ name: Translation.tr("RAM"), glyph: "storage", level: Sys.ram, value: Math.round(Sys.ram * 100) + "%" })
        if (root.widget.showGpu) list.push({ name: Translation.tr("GPU"), glyph: "developer_board", level: root.widget._getValue("gpu"), value: root.widget._getDisplayText("gpu") })
        if (root.widget.showTemp) list.push({ name: Translation.tr("CPU heat"), glyph: "thermostat", level: Sys.temp / 100, value: Sys.temp > 0 ? Sys.temp + "°C" : "—" })
        if (root.widget.showGpuTemp) list.push({ name: Translation.tr("GPU heat"), glyph: "thermostat", level: WidgetTelemetry.gpuTemp / 100, value: WidgetTelemetry.gpuTemp > 0 ? WidgetTelemetry.gpuTemp + "°C" : "—" })
        if (root.widget.showDisk) list.push({ name: Translation.tr("Disk"), glyph: "storage", level: Sys.disk, value: Math.round(Sys.disk * 100) + "%" })
        return list
    }
    readonly property bool hero: root.widget.showCpu && !root.small
    readonly property var others: root.hero ? root.readings.slice(1) : root.readings
    readonly property int columns: !root.hero && !root.small ? 2 : 1

    NihilFaceBlank {
        face: root
        visible: !root.readings.length
        glyph: "memory"
        title: Translation.tr("System monitor")
    }
    Item {
        id: processor
        visible: root.hero
        width: root.medium ? Math.round((parent.width - root.dp(14)) * 0.46) : parent.width
        height: root.medium ? parent.height : Math.round(parent.height * 0.47)

        NihilFaceHead {
            id: processorHead
            face: root
            glyph: "memory"
            title: Translation.tr("CPU")
            trailing: Sys.temp > 0 ? Sys.temp + "°C" : ""
        }
        NDisplay {
            anchors.top: processorHead.bottom
            anchors.topMargin: root.dp(2)
            text: Math.round(Sys.cpu * 100) + "%"
            size: root.figureSize(text, parent.width, root.dp(root.large ? 68 : 46))
            color: Sys.cpu > 0.9 ? root.danger : root.foreground
        }
        Item {
            id: chart
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.dp(root.large ? 54 : 38)
            readonly property var samples: Array.from(Sys.cpuHistory).slice(-24)
            Repeater {
                model: 24
                delegate: Rectangle {
                    required property int index
                    readonly property real value: chart.samples[index - (24 - chart.samples.length)] ?? 0
                    width: Math.max(1, Math.floor(chart.width / 24) - root.dp(2))
                    x: Math.round(index * chart.width / 24)
                    anchors.bottom: parent.bottom
                    height: Math.max(root.dp(2), Math.round(parent.height * NihilStyle.clamp(value, 0, 1)))
                    radius: Math.min(width / 2, root.dp(2))
                    color: index === 23 ? root.accent : Qt.alpha(root.foreground, 0.28)
                }
            }
        }
    }

    Grid {
        id: ledger
        visible: root.others.length > 0
        anchors.left: root.hero && root.medium ? processor.right : parent.left
        anchors.leftMargin: root.hero && root.medium ? root.dp(14) : 0
        anchors.right: parent.right
        anchors.top: root.hero && root.large ? processor.bottom : parent.top
        anchors.topMargin: root.hero && root.large ? root.dp(10) : 0
        anchors.bottom: parent.bottom
        columns: root.columns
        columnSpacing: root.dp(12)
        rowSpacing: root.dp(3)
        readonly property int rowsCount: Math.max(1, Math.ceil(root.others.length / columns))
        readonly property real rowH: Math.max(1, Math.floor((height - rowSpacing * (rowsCount - 1)) / rowsCount))

        Repeater {
            model: root.others
            delegate: Item {
                id: reading
                required property var modelData
                readonly property color ink: modelData.level >= 0.9 ? root.danger : root.foreground
                width: Math.floor((ledger.width - ledger.columnSpacing * (ledger.columns - 1)) / ledger.columns)
                height: ledger.rowH

                NText {
                    id: label
                    anchors.left: parent.left
                    anchors.right: number.left
                    anchors.rightMargin: root.dp(4)
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: meter.visible ? -root.dp(5) : 0
                    text: root.widget.opts.showLabels === false ? "" : reading.modelData.name
                    font.pixelSize: Math.min(root.dp(13), Math.max(1, parent.height * 0.52))
                    color: root.foregroundSecondary
                }
                NText {
                    id: number
                    anchors.right: parent.right
                    anchors.verticalCenter: label.verticalCenter
                    text: reading.modelData.value
                    font.pixelSize: Math.min(root.dp(root.large ? 18 : 15), Math.max(1, parent.height * 0.58))
                    font.weight: Font.Medium
                    figures: true
                    color: reading.ink
                }
                NihilFaceBar {
                    id: meter
                    visible: parent.height >= root.dp(30)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: label.bottom
                    anchors.topMargin: root.dp(3)
                    implicitHeight: root.dp(4)
                    foreground: root.foreground
                    trackOpacity: Number(root.widget.opts.trackAlpha ?? 14) / 100
                    tint: Qt.alpha(reading.modelData.level >= 0.9 ? root.danger : root.accent, Number(root.widget.opts.fillOpacity ?? 100) / 100)
                    level: reading.modelData.level
                }
            }
        }
    }
}
