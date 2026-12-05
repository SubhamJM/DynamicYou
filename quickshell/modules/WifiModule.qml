import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import "../"
import "lucidwifi" as Lucid

FocusScope {
    id: wifi
    readonly property var tone: Theme.toneFor("connectivity")

    property string activeTab: "wifi"
    readonly property bool resizingRows: panel.resizingRows > 0
    readonly property int calculatedHeight: Math.min(540, Math.max(240,
        header.height + 10 + panel.implicitHeight + 32))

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
        if (panel.expandedKey !== "")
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
        showPower: true
        powered: Networking.wifiEnabled
        powerAvailable: Networking.wifiHardwareEnabled
        onBackRequested: wifi.navigate("switchMode", ["utility"])
        onPowerRequested: enabled => Networking.wifiEnabled = enabled
    }

    Flickable {
        id: scroller

        anchors.top: header.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: panel.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Lucid.WifiPanel {
            id: panel

            width: scroller.width
            height: implicitHeight
            tone: wifi.tone
            visible: true
            active: typeof root === "undefined" || root.activeMode === "wifi"
        }
    }
}
