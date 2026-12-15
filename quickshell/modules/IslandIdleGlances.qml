pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../"
import "."
import "./widgets"

// Matushell-style resting Dynamic Island glance row:
// [Date • Time] [Network] [Material Battery w/ embedded percentage] (+ active timer)
RowLayout {
    id: root

    property date clockDate: new Date()
    property bool isScreenRecording: false
    property int notificationCount: 0
    property bool dndEnabled: false
    property string activeNetType: "wifi"
    property string activeNetName: ""
    property int activeNetSignal: 0

    signal timerOpenRequested(string tab)

    spacing: 10
    implicitHeight: 28

    readonly property color fgPrimary: Theme.colors.text_primary ?? "#f5f5f7"
    readonly property color fgSecondary: Qt.alpha(fgPrimary, 0.72)
    readonly property color accentColor: Theme.accent

    // --- Network Data ---
    readonly property bool wifiConnected: (typeof WidgetTelemetry !== "undefined" && WidgetTelemetry.wifiConnected)
        || (root.activeNetType === "wifi" && root.activeNetName.length > 0)
    readonly property bool ethernetConnected: (typeof Net !== "undefined" && Net.wiredDevices && Net.wiredDevices.some(d => d && d.connected))
        || (root.activeNetType === "eth" && root.activeNetName.length > 0)
    readonly property bool isNetConnected: wifiConnected || ethernetConnected
    readonly property real wifiSignalPct: {
        if (typeof WidgetTelemetry !== "undefined" && WidgetTelemetry.wifiSignal >= 0) {
            return WidgetTelemetry.wifiSignal;
        }
        return root.activeNetSignal;
    }
    // 1. Clock glance (Matushell textForm: ddd, MMM d • h:mm)
    Row {
        id: clockGlance
        Layout.alignment: Qt.AlignVCenter
        spacing: 5

        Text {
            id: dateLabel
            anchors.baseline: clockFigure.baseline
            text: Qt.formatDate(root.clockDate, "ddd, MMM d")
            color: root.fgPrimary
            font.family: "Google Sans Flex"
            font.pixelSize: 13
            font.weight: Font.Medium
            font.variableAxes: ({ "wght": 500, "wdth": 100 })
            font.hintingPreference: Font.PreferVerticalHinting
            renderType: Text.NativeRendering
            antialiasing: true
            smooth: true
        }

        Text {
            anchors.baseline: clockFigure.baseline
            text: "•"
            color: root.fgSecondary
            font.family: "Google Sans Flex"
            font.pixelSize: 12
            font.weight: Font.Medium
            font.variableAxes: ({ "wght": 500, "wdth": 100 })
            font.hintingPreference: Font.PreferVerticalHinting
            renderType: Text.NativeRendering
            antialiasing: true
            smooth: true
        }

        IrisClock {
            id: clockFigure
            transform: Translate { y: 1 }
            pixelSize: 13
            family: "Google Sans Flex"
            weight: Font.Medium
            axisWeight: 500
            renderType: Text.NativeRendering
            text: {
                const h = root.clockDate.getHours() % 12 || 12;
                const m = root.clockDate.getMinutes();
                return String(h) + ":" + (m < 10 ? "0" : "") + m;
            }
            color: root.fgPrimary
            separatorColor: root.accentColor
            isScreenRecording: root.isScreenRecording
        }
    }

    // Four rising signal bars, dimming from the right as reception drops.
    Row {
        visible: root.wifiConnected && !root.ethernetConnected
        Layout.alignment: Qt.AlignVCenter
        Layout.bottomMargin: 2
        spacing: 1.5
        Accessible.role: Accessible.StaticText
        Accessible.name: "Wi-Fi " + Math.round(root.wifiSignalPct) + "%"
        Repeater {
            model: 4
            Rectangle {
                required property int index
                anchors.bottom: parent.bottom
                width: 3
                height: 5 + index * 2.75
                radius: 1.5
                color: root.fgPrimary
                opacity: index === 0 || root.wifiSignalPct >= index * 25 ? 1 : 0.28
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }
    }

    Text {
        id: networkIcon
        Layout.alignment: Qt.AlignVCenter
        visible: !root.wifiConnected || root.ethernetConnected
        text: root.ethernetConnected ? "lan" : "android_cell_5_bar_off"
        color: root.isNetConnected ? root.accentColor : Qt.alpha(root.fgPrimary, 0.5)
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 16
        font.hintingPreference: Font.PreferNoHinting
        font.variableAxes: ({
            "FILL": 0,
            "opsz": 20,
            "wght": 400
        })
        renderType: Text.NativeRendering
        antialiasing: true
        smooth: true
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter

        Behavior on color {
            ColorAnimation { duration: 150 }
        }
    }

    // 3. Theme-colored battery with embedded percentage
    MatusBatteryCapsule {
        Layout.alignment: Qt.AlignVCenter
    }

    // 4. Active Chrono readouts (only shown when a timer/stopwatch is running)
    BarTimeReadouts {
        Layout.alignment: Qt.AlignVCenter
        onOpenRequested: tab => root.timerOpenRequested(tab)
    }
}
