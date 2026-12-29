pragma ComponentBehavior: Bound

import QtQuick
import "../matusnip" as Matus

// Both connectivity panels share the same text baseline and action slot.
Item {
    id: root

    property string label: ""
    property bool interactive: false
    property color accentColor: Matus.Theming.primary

    property string actionName: label
    signal clicked

    // MatuShell DeviceListSectionHeader: a single target across the label and glyph.
    width: parent ? parent.width : 0
    implicitHeight: 30
    height: implicitHeight
    activeFocusOnTab: interactive
    Accessible.role: interactive ? Accessible.Button : Accessible.StaticText
    Accessible.name: interactive ? actionName : label
    Accessible.onPressAction: if (interactive) root.clicked()
    Keys.onPressed: event => {
        if (!interactive || ![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return
        event.accepted = true
        if (!event.isAutoRepeat) root.clicked()
    }

    Matus.MatusText {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.right: root.interactive ? refresh.left : parent.right
        anchors.rightMargin: 4
        text: root.label
        color: Matus.Theming.surfaceOn
        size: 13
        axes: ({ "wght": 400, "opsz": 13 })
        opacity: root.interactive && (headerArea.containsMouse || root.activeFocus) ? 1 : 0.82
        elide: Text.ElideRight
        maximumLineCount: 1
        Behavior on opacity { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
    }

    Matus.MatusIcon {
        id: refresh
        visible: root.interactive
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: "refresh"
        font.pixelSize: Matus.Theming.iconSizeSm
        color: root.accentColor
    }

    Rectangle {
        anchors.fill: parent
        visible: root.interactive && root.activeFocus
        color: "transparent"
        radius: 10
        border.color: root.accentColor
    }

    MouseArea {
        id: headerArea
        anchors.fill: parent
        hoverEnabled: root.interactive
        cursorShape: Qt.PointingHandCursor
        enabled: root.interactive
        onClicked: root.clicked()
    }
}
