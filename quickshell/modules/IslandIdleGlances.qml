pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../"
import "."
import "./widgets"

// MatuShell ungrouped island layout, backed by Dynamic You services.
RowLayout {
    id: root

    property date clockDate: new Date()
    property bool isScreenRecording: false
    property string activeNetType: "wifi"
    property string activeNetName: ""
    property int activeNetSignal: 0

    signal timerOpenRequested(string tab)

    spacing: 8
    implicitHeight: 28

    readonly property color fgPrimary: Theme.colors.text_primary ?? "#f5f5f7"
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
    component GlanceLabel: Text {
        Layout.alignment: Qt.AlignVCenter
        font.family: "Google Sans Flex"
        font.pixelSize: 15
        font.weight: Font.Medium
        font.variableAxes: ({ "wght": 500 })
        renderType: Text.NativeRendering
        color: root.fgPrimary
    }

    component GlanceIcon: Text {
        Layout.alignment: Qt.AlignVCenter
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 18
        font.hintingPreference: Font.PreferNoHinting
        font.variableAxes: ({ "FILL": 0, "opsz": 18, "wght": 400 })
        renderType: Text.NativeRendering
        color: root.accentColor
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    readonly property var forecast: WeatherSource.report
    Component.onCompleted: WeatherSource.ensure()

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        spacing: 4
        GlanceIcon {
            text: {
                const wx = root.forecast;
                if (!wx) return "cloud";
                const kind = WeatherSource.kindFor(wx.code, !wx.isDay);
                return ({
                    "clear": "sunny", "clear-night": "clear_night",
                    "partly": "partly_cloudy_day", "partly-night": "partly_cloudy_night",
                    "fog": "foggy", "rain": "rainy", "snow": "weather_snowy",
                    "storm": "thunderstorm"
                })[kind] ?? "cloud";
            }
        }
        GlanceLabel {
            text: root.forecast ? Units.deg(root.forecast.tempC, root.forecast.tempF) : "…"
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.topMargin: 2
        spacing: 4
        GlanceLabel { text: Qt.formatDate(root.clockDate, "ddd, MMM d") }
        GlanceLabel { text: "•"; color: root.isScreenRecording ? Theme.colors.error : root.fgPrimary }
        GlanceLabel { text: Qt.formatTime(root.clockDate, "hh:mm") }
    }

    GlanceIcon {
        text: !root.isNetConnected ? "android_cell_5_bar_off"
            : root.ethernetConnected ? "lan"
            : root.wifiSignalPct < 50 ? "android_cell_4_bar" : "android_cell_5_bar"
        color: root.isNetConnected ? root.accentColor : Qt.alpha(root.fgPrimary, 0.6)
    }

    MatusBatteryCapsule {
        Layout.alignment: Qt.AlignVCenter
    }

    BarTimeReadouts {
        Layout.alignment: Qt.AlignVCenter
        onOpenRequested: tab => root.timerOpenRequested(tab)
    }
}
