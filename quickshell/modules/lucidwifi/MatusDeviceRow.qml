pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "." as Radio
import "../matusnip" as Matus

// The row and its disclosure share a single surface, including during a reversal.
Rectangle {
    id: card
    required property var tone
    required property int rowIndex
    required property int rowCount
    required property int pressedIndex
    required property bool connected
    required property bool expanded
    required property string title
    required property string subtitle
    required property string icon
    property bool busy: false
    property bool expandable: true
    property real battery: -1
    property alias actions: trailing.data
    property alias details: drawer.data

    readonly property bool pressed: !expanded && tap.containsPress
    readonly property bool hovered: tap.containsMouse
    readonly property bool grouped: rowCount > 1
    readonly property color ink: connected ? tone.onContainer : Matus.Theming.surfaceOn
    readonly property color muted: Matus.Theming.withAlpha(ink, 0.78)
    signal activated(int button)

    height: header.height + drawer.height
    color: connected ? tone.container : Matus.Theming.surfaceContainerHigh
    topLeftRadius: pressed || (pressedIndex >= 0 && pressedIndex === rowIndex - 1)
        ? 26 : !grouped ? 16 : rowIndex === 0 ? 26 : 10
    bottomLeftRadius: pressed || pressedIndex === rowIndex + 1
        ? 26 : !grouped ? 16 : rowIndex === rowCount - 1 ? 26 : 10
    topRightRadius: topLeftRadius
    bottomRightRadius: bottomLeftRadius
    Behavior on topLeftRadius { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on bottomLeftRadius { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

    Item {
        id: header
        width: parent.width
        height: 50
        Accessible.role: Accessible.Button
        Accessible.name: card.title + ", " + card.subtitle
        Accessible.onPressAction: if (tap.enabled) card.activated(Qt.LeftButton)

        Rectangle {
            anchors.fill: parent
            topLeftRadius: card.topLeftRadius
            topRightRadius: card.topRightRadius
            bottomLeftRadius: drawer.height > 1 ? 0 : card.bottomLeftRadius
            bottomRightRadius: bottomLeftRadius
            color: Matus.Theming.withAlpha(card.ink, tap.containsMouse ? 0.055 : 0)
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }
        Matus.MatusRipple {
            id: ripple
            anchors.fill: parent
            topLeftRadius: card.topLeftRadius
            topRightRadius: card.topRightRadius
            bottomLeftRadius: drawer.height > 1 ? 0 : card.bottomLeftRadius
            bottomRightRadius: bottomLeftRadius
            rippleColor: card.ink
        }
        MouseArea {
            id: tap
            anchors.fill: parent
            enabled: !card.busy || card.expandable
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => ripple.triggerRipple(mouse.x, mouse.y)
            onClicked: mouse => card.activated(mouse.button)
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: trailing.implicitWidth >= 32 ? 6 : 12
            spacing: 8
            Matus.MatusIcon {
                text: card.icon
                font.pixelSize: 18
                fill: 0
                color: card.ink
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1
                Matus.MatusText {
                    Layout.fillWidth: true
                    text: card.title
                    textFormat: Text.PlainText
                    size: 15
                    maximumLineCount: 1
                    axes: ({ "wght": 400, "opsz": 18 })
                    color: card.ink
                    elide: Text.ElideRight
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Matus.MatusText {
                        Layout.minimumWidth: 0
                        text: card.subtitle
                        textFormat: Text.PlainText
                        color: card.muted
                        size: 12
                        maximumLineCount: 1
                        features: ({ "tnum": 1 })
                        axes: ({ "wght": 400, "opsz": 13 })
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: card.battery >= 0
                        implicitWidth: 26
                        implicitHeight: 5
                        radius: 3
                        color: Matus.Theming.withAlpha(card.ink, 0.2)
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, card.battery))
                            height: parent.height
                            radius: 3
                            color: card.battery < 0.2 ? Matus.Theming.error : card.ink
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
            }
            Loader {
                active: card.busy
                visible: active
                sourceComponent: Radio.MatusWifiSpinner {
                    containerColor: card.tone.container
                    shapeColor: card.tone.accent
                }
            }
            Matus.MatusIcon {
                visible: card.connected && !card.busy
                text: "check_circle"
                font.pixelSize: 16
                fill: 0
                color: card.ink
            }
            RowLayout {
                id: trailing
                visible: implicitWidth > 0
                spacing: 4
            }
        }
    }
    Item {
        id: drawer
        y: header.height
        width: parent.width
        height: childrenRect.height
    }
}
