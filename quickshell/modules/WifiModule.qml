import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import "../"
import "lucidwifi" as Lucid
import "matusctrl" as MatusCtrl

FocusScope {
    id: wifi
    readonly property var tone: Theme.toneFor("primary")

    property string activeTab: "wifi"
    readonly property bool resizingRows: panel.resizingRows > 0
    readonly property real pageContentHeight: wifi.activeTab === "hotspot"
        ? (hotspotPage.item ? hotspotPage.item.implicitHeight : 320)
        : panel.implicitHeight
    readonly property int calculatedHeight: Math.min(680, Math.max(220,
        header.height + 10 + tabs.height + 10 + pageContentHeight + 36))

    function refreshStatus() {
        scroller.contentY = 0;
        panel.refreshActiveNetwork();
    }

    function navigate(method, args = []) {
        if (typeof root !== "undefined") {
            if (method === "collapse" && typeof root.collapseToIdle === "function") {
                root.collapseToIdle();
                return;
            }
            if (method === "switchMode" && typeof root.switchMode === "function" && args.length > 0) {
                root.switchMode(String(args[0]), false);
                return;
            }
        }
        Quickshell.execDetached(["quickshell", "ipc", "--id", Quickshell.instanceId, "call", "notch", method].concat(args));
    }

    focus: true
    Keys.onEscapePressed: (event) => {
        if (wifi.activeTab === "hotspot")
            wifi.activeTab = "wifi";
        else if (panel.expandedKey !== "")
            panel.expandedKey = "";
        else if (panel.hiddenFormOpen)
            panel.hiddenFormOpen = false;
        else
            wifi.navigate("collapse");
        event.accepted = true;
    }

    ConnectivityHeader {
        id: header
        tone: wifi.tone

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: implicitHeight
        title: Lucid.I18n.tr("Internet")
        status: !Networking.wifiHardwareEnabled ? Lucid.I18n.tr("Wi-Fi hardware disabled")
            : !Networking.wifiEnabled ? Lucid.I18n.tr("Wi-Fi off") : panel.statusText
        showPower: wifi.activeTab === "wifi"
        powered: Networking.wifiEnabled
        powerAvailable: Networking.wifiHardwareEnabled
        onBackRequested: wifi.navigate("switchMode", ["utility"])
        onPowerRequested: enabled => Networking.wifiEnabled = enabled
    }

    MatusCtrl.MatusConnectedToggleRow {
        id: tabs
        anchors.top: header.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        height: 32
        buttonHeight: 32
        spacing: 4
        bounceExpand: 0
        fixedRounding: true
        fixedRadius: 8
        model: [
            {
                id: "wifi",
                text: Lucid.I18n.tr("Wi-Fi"),
                icon: "wifi",
                active: wifi.activeTab === "wifi",
                iconOnly: false,
                tint: wifi.tone.accent,
                onTint: wifi.tone.onAccent
            },
            {
                id: "hotspot",
                text: "Hotspot",
                icon: "wifi_tethering",
                active: wifi.activeTab === "hotspot",
                iconOnly: false,
                tint: wifi.tone.accent,
                onTint: wifi.tone.onAccent
            }
        ]
        onToggled: (idx) => {
            wifi.activeTab = idx === 0 ? "wifi" : "hotspot";
        }
    }

    Flickable {
        id: scroller

        anchors.top: tabs.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: wifi.activeTab === "hotspot" ? (hotspotPage.item?.implicitHeight ?? 0) : panel.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Connections {
            target: wifi
            function onActiveTabChanged() { scroller.contentY = 0; }
        }

        Lucid.WifiPanel {
            id: panel

            width: scroller.width
            height: implicitHeight
            visible: wifi.activeTab === "wifi"
            active: visible && (typeof root === "undefined" || root.activeMode === "wifi")
        }

        Loader {
            id: hotspotPage
            width: scroller.width
            active: wifi.activeTab === "hotspot"
            sourceComponent: HotspotPanel { hotspot: root.hotspot }
        }
    }
}
