import QtQuick
import "../"

FocusScope {
    id: page
    focus: true
    readonly property int calculatedHeight: header.implicitHeight + 10 + form.implicitHeight + 28
    Keys.onEscapePressed: root.collapseToIdle()

    ConnectivityHeader {
        id: header
        anchors.top: parent.top
        width: parent.width
        height: implicitHeight
        title: "Hotspot"
        status: "Wi-Fi sharing"
        powered: root.hotspot.active
        tone: Theme.toneFor("connectivity")
        showPower: false
        onBackRequested: root.switchMode("utility", true)
    }

    Flickable {
        anchors.top: header.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        width: parent.width
        contentWidth: width
        contentHeight: form.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        HotspotPanel {
            id: form
            width: page.width
            hotspot: root.hotspot
        }
    }
}
