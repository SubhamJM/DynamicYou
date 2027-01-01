import "../../modules" as Shared
import QtQuick
import QtQuick.Controls
import "../../modules/matusnip" as Matus
import Quickshell
import "../.."
import "../../modules/lucidbt" as Lucid

FocusScope {
    id: bt
    readonly property var tone: Theme.toneFor("connectivity")

    Lucid.BtAgent { id: agent }
    Lucid.BtReceive { id: receiver }

    property string activeTab: "bluetooth"
    property alias expandedKey: panel.expandedKey
    readonly property bool resizingRows: panel.resizingRows > 0
    readonly property int calculatedHeight: Math.min(680, Math.max(240, frame.implicitHeight + 28))

    function refreshStatus() {
        frame.scrollToTop();
        Lucid.Bt.refresh();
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
        if (panel.forgetKey) panel.forgetKey = "";
        else if (panel.expandedKey !== "")
            panel.expandedKey = "";
        else
            bt.navigate("back");
        event.accepted = true;
    }

    Shared.RadioFrame {
        id: frame
        anchors.fill: parent
        title: Lucid.I18n.tr("Bluetooth")
        tone: bt.tone
        powered: Lucid.Bt.on
        powerAvailable: Lucid.Bt.present && !Lucid.Bt.hardBlocked && !Lucid.Bt.powerPending
        scanning: panel.scanning
        bodyHeight: panel.implicitHeight
        onBackRequested: bt.navigate("back")
        onPowerRequested: enabled => Lucid.Bt.setEnabled(enabled)
        accessory: Matus.MatusIconButton {
            buttonSize: 32
            iconSize: 18
            iconName: "devices"
            flat: true
            engage: Matus.MatusIconButton.Engage.Morph
            active: hovered || activeFocus
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: Lucid.I18n.tr("Device Hub")
            Accessible.onPressAction: clicked()
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onSpacePressed: clicked()
            ToolTip.visible: hovered
            ToolTip.delay: 450
            ToolTip.text: "Device Hub · Super + Shift + D"
            onClicked: bt.navigate("switchMode", ["deviceHub"])
        }
        body: Lucid.BluetoothPanel {
            id: panel
            width: frame.viewportWidth
            height: implicitHeight
            tone: bt.tone
            active: typeof root === "undefined" || root.activeMode === "bluetooth"
            onCloseRequested: bt.navigate("collapse")
        }
    }
}
