pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../"
import "."
import "./widgets"

// MatuShell ungrouped island layout, backed by Dynamic You services.
Item {
    id: root

    property date clockDate: new Date()
    property bool isScreenRecording: false
    property string activeNetType: "wifi"
    property string activeNetName: ""
    property int activeNetSignal: 0

    required property var clocks
    signal timerOpenRequested(string tab)

    property bool editing: false
    signal finished()
    readonly property string order: /^[0-3]{4}$/.test(Prefs.glanceOrder)
        && ["0","1","2","3"].every(c => Prefs.glanceOrder.includes(c)) ? Prefs.glanceOrder : "0123"
    readonly property var indicators: [weather, dateTime, connection, battery]
    function orderAt(index, px) {
        const keys = order.split("");
        keys.splice(keys.indexOf(String(index)), 1);
        let target = 0;
        for (const id of keys) {
            const item = indicators[Number(id)];
            if (px > offset(Number(id)) + item.implicitWidth / 2) target++;
        }
        keys.splice(target, 0, String(index));
        return keys.join("");
    }

    readonly property int itemGap: Prefs.islandDensity === "compact" ? 5 : Prefs.islandDensity === "spacious" ? 12 : 8
    function offset(key) {
        let x = 0;
        for (const id of order) {
            if (Number(id) === key) break;
            x += indicators[Number(id)].implicitWidth + itemGap;
        }
        return x;
    }
    implicitWidth: weather.implicitWidth + dateTime.implicitWidth + connection.implicitWidth
        + battery.implicitWidth + 3 * itemGap + (readouts.visible ? readouts.implicitWidth + 8 : 0)
        + (editing ? 36 : 0)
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
        font.family: Theme.uiFamily
        font.variableAxes: Theme.styledAxes({})
        font.letterSpacing: Theme.tracking
        font.pixelSize: 15
        font.weight: Font.Normal
        renderType: Text.NativeRendering
        color: root.fgPrimary
    }

    component GlanceIcon: Text {
        Layout.alignment: Qt.AlignVCenter
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 18
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.NativeRendering
        color: root.accentColor
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    readonly property var forecast: WeatherSource.report
    Component.onCompleted: WeatherSource.ensure()

    RowLayout {
        id: weather
        anchors.verticalCenter: parent.verticalCenter
        x: root.offset(0)
        Behavior on x { enabled: root.editing; NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
        Layout.alignment: Qt.AlignVCenter
        spacing: 4
        VectorIcon {
            Layout.alignment: Qt.AlignVCenter
            size: 17
            ink: root.accentColor
            name: {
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
        id: dateTime
        anchors.verticalCenter: parent.verticalCenter
        x: root.offset(1)
        Behavior on x { enabled: root.editing; NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
        Layout.alignment: Qt.AlignVCenter
        anchors.verticalCenterOffset: 1
        spacing: 4
        GlanceLabel { text: Qt.formatDate(root.clockDate, "ddd, MMM d") }
        GlanceLabel { text: "•"; color: root.isScreenRecording ? Theme.colors.error : root.fgPrimary }
        StyleClock { Layout.alignment: Qt.AlignVCenter; text: Qt.formatTime(root.clockDate, "hh:mm") }
    }

    VectorIcon {
        id: connection
        anchors.verticalCenter: parent.verticalCenter
        x: root.offset(2)
        Behavior on x { enabled: root.editing; NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
        size: 16
        onNameChanged: networkPulse.restart()
        SequentialAnimation on scale {
            id: networkPulse
            running: false
            NumberAnimation { from: 0.7; to: 1.12; duration: 125; easing.type: Easing.OutCubic }
            NumberAnimation { to: 1; duration: 125; easing.type: Easing.OutQuad }
        }
        name: !root.isNetConnected ? "cell_off"
            : root.ethernetConnected ? "lan"
            : root.wifiSignalPct < 50 ? "cell_med" : "cell_full"
        ink: root.isNetConnected ? root.accentColor : Qt.alpha(root.fgPrimary, 0.6)
    }

    MatusBatteryCapsule {
        id: battery
        anchors.verticalCenter: parent.verticalCenter
        x: root.offset(3)
        Behavior on x { enabled: root.editing; NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
        Layout.alignment: Qt.AlignVCenter
    }

    BarTimeReadouts {
        id: readouts
        anchors.right: parent.right
        anchors.rightMargin: root.editing ? 36 : 0
        anchors.verticalCenter: parent.verticalCenter
        clocks: root.clocks
        Layout.alignment: Qt.AlignVCenter
        onOpenRequested: tab => root.timerOpenRequested(tab)
    }

    Repeater {
        model: root.editing ? 4 : 0
        delegate: Rectangle {
            id: handle
            required property int index
            readonly property var indicator: root.indicators[index]
            x: indicator.x - 3
            width: indicator.implicitWidth + 6
            height: 28
            radius: 10
            color: Qt.alpha(root.accentColor, dragger.pressed ? 0.32 : dragger.containsMouse ? 0.22 : 0.1)
            MouseArea {
                id: dragger
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPositionChanged: mouse => {
                    if (!pressed) return;
                    const px = mapToItem(root, mouse.x, mouse.y).x;
                    const next = root.orderAt(handle.index, px);
                    if (next !== root.order) Prefs.glanceOrder = next;
                }
            }
        }
    }
    Rectangle {
        anchors.right: parent.right
        visible: root.editing
        width: 28; height: 28; radius: 14
        color: root.accentColor
        VectorIcon { anchors.centerIn: parent; name: "check"; size: 16; ink: Theme.onAccent }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.finished()
        }
    }
}
