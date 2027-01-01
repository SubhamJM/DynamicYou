import "../../modules" as Shared
import QtQuick
import "../.."

FocusScope {
    id: page
    focus: true
    readonly property bool resizingRows: form.resizingRows > 0
    readonly property int calculatedHeight: Math.min(680, Math.round(frame.implicitHeight + 28))
    Keys.onEscapePressed: event => {
        if (form.drawer !== "") form.showDrawer("");
        else root.navigateBack();
        event.accepted = true;
    }

    Shared.RadioFrame {
        id: frame
        anchors.fill: parent
        tone: form.tone
        title: "Hotspot"
        powered: root.hotspot.active
        powerAvailable: form.canPower
        scanning: root.hotspot.busy
        bodyHeight: form.implicitHeight
        onPowerRequested: form.power()
        onBackRequested: root.navigateBack()
        body: HotspotPanel {
            id: form
            width: frame.viewportWidth
            hotspot: root.hotspot
        }
    }
}
