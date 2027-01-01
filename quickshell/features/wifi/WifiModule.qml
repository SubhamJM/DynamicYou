pragma ComponentBehavior: Bound

import "../../modules" as Shared
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import "../.."
import "../../modules/lucidwifi" as Lucid
import "../../modules/matusnip" as Matus

// 1:1 Matus SidebarDialogHost Wi-Fi wrapper preserving Dynamic You's shell.qml contract
FocusScope {
    id: wifi
    readonly property var tone: Theme.toneFor("connectivity")

    property string activeTab: "wifi"
    readonly property bool resizingRows: panel.resizingRows > 0
    readonly property int calculatedHeight: Math.round(Math.min(680, Math.max(240,
        frame.implicitHeight + 28)))

    function refreshStatus() {
        frame.scrollToTop();
        panel.refreshActiveNetwork();
    }

    function navigate(method, args = []) {
        if (typeof root !== "undefined") {
            if (method === "back" && typeof root.navigateBack === "function") {
                root.navigateBack();
                return;
            }
            if (method === "collapse" && typeof root.collapseToIdle === "function") {
                root.collapseToIdle();
                return;
            }
            if (method === "switchMode" && typeof root.switchMode === "function" && args.length > 0) {
                root.switchMode(String(args[0]), false);
                return;
            }
        }
        Quickshell.execDetached(["quickshell", "ipc", "--id", Quickshell.instanceId, "call", "notch", method === "back" ? "navigateBack" : method].concat(args));
    }

    focus: true
    Keys.onEscapePressed: (event) => {
        if (panel.confirmForgetKey !== "")
            panel.confirmForgetKey = "";
        else if (panel.expandedKey !== "")
            panel.expandedKey = "";
        else if (panel.hiddenFormOpen)
            panel.hiddenFormOpen = false;
        else
            wifi.navigate("back");
        event.accepted = true;
    }

    Shared.RadioFrame {
        id: frame
        anchors.fill: parent
        tone: wifi.tone
        title: Lucid.I18n.tr("Network Connection")
        powerVisible: Networking.wifiHardwareEnabled && !panel.ethernetConnected
        powered: Networking.wifiEnabled
        scanning: panel.progressVisible
        bodyHeight: panel.implicitHeight
        onBackRequested: wifi.navigate("back")
        onPowerRequested: enabled => panel.requestPower(enabled)

        body: Lucid.WifiPanel {
            id: panel
            width: frame.viewportWidth
            height: implicitHeight
            tone: wifi.tone
            active: typeof root === "undefined" || root.activeMode === "wifi"
        }
    }

    // Matus ConnectionStateBar bottom status toast overlay
    Rectangle {
        id: statusToast
        readonly property string message: panel.statusToastText
        onMessageChanged: if (message) toastLabel.text = message
        visible: opacity > 0
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 8
        height: toastRow.implicitHeight + 12
        radius: 16
        color: Matus.Theming.surfaceContainerHighest
        border.width: 1
        border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.35)
        opacity: message ? 1 : 0
        z: 5

        Behavior on opacity {
            Matus.MatusAnim { type: Matus.MatusAnim.DefaultEffects }
        }

        RowLayout {
            id: toastRow
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 28)
            spacing: 8

            Matus.MatusIcon {
                text: panel.statusToastIsError ? "error" : "check_circle"
                color: panel.statusToastIsError ? Matus.Theming.error : wifi.tone.accent
                font.pixelSize: 18
                Layout.alignment: Qt.AlignVCenter
            }

            Matus.MatusText {
                id: toastLabel
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                color: panel.statusToastIsError ? Matus.Theming.error : Matus.Theming.surfaceOn
                size: 14
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 400, "opsz": 18 })
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }
}
