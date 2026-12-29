pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../matusnip" as Matus

// Keep the hit area inside its slot so a nearby row tap cannot disconnect.
Item {
    id: root

    property string text: ""
    property color restColor: Matus.Theming.surfaceVariantOn
    property color hoverColor: Matus.Theming.error

    signal clicked

    implicitWidth: 32
    implicitHeight: 32
    Accessible.role: Accessible.Button
    Accessible.onPressAction: root.clicked()
    width: implicitWidth
    height: implicitHeight
    Layout.alignment: Qt.AlignVCenter

    // Bare MatuShell DeviceListActionIcon, with the hit area inside its own slot.
    activeFocusOnTab: true
    Keys.onPressed: event => {
        if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return
        event.accepted = true
        if (!event.isAutoRepeat) root.clicked()
    }

    Matus.MatusIcon {
        anchors.centerIn: parent
        text: root.text
        fill: 0
        color: actionArea.containsMouse || root.activeFocus ? root.hoverColor : root.restColor
        font.pixelSize: Matus.Theming.iconSizeSm
        scale: actionArea.containsPress ? 0.9 : 1
        Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
    }

    MouseArea {
        id: actionArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: function (mouse) {
            mouse.accepted = true;
        }
        onClicked: function (mouse) {
            mouse.accepted = true;
            root.clicked();
        }
    }
}
