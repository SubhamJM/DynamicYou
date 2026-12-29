pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "lucidwifi" as Lucid
import "matusnip" as Matus

Item {
    id: frame

    required property var tone
    required property string title
    required property bool powered
    required property bool scanning
    required property real bodyHeight
    property bool powerVisible: true
    property bool powerAvailable: true
    property Component accessory
    property alias body: contents.data
    readonly property real viewportWidth: scroller.width
    signal backRequested()
    signal powerRequested(bool enabled)

    implicitHeight: headerRow.height + 8 + scanRail.height + 12 + bodyHeight
    function scrollToTop() { scroller.contentY = scroller.originY; }

    // Matus SidebarDialogHost top navigation header (height: 40, spacing: 12)
    RowLayout {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 40
        spacing: 12

        Item {
            id: backBtn
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            implicitWidth: 36
            implicitHeight: 36
            scale: backArea.containsPress ? 0.94 : 1.0
            transformOrigin: Item.Center

            Behavior on scale {
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }

            Matus.MaterialShape {
                id: backBg
                anchors.fill: parent
                shape: backArea.containsMouse ? Matus.MaterialShape.Shape.Cookie9Sided : Matus.MaterialShape.Shape.Circle
                color: backArea.containsPress
                    ? Matus.Theming.mix(frame.tone.onContainer, frame.tone.container, 0.12)
                    : (backArea.containsMouse
                        ? Matus.Theming.mix(frame.tone.onContainer, frame.tone.container, 0.08)
                        : frame.tone.container)

                Behavior on color {
                    Matus.MatusColorAnim {
                        type: Matus.MatusAnim.FastEffects
                    }
                }
            }

            Matus.MatusRipple {
                id: backRipple
                anchors.fill: parent
                cornerRadius: backBtn.width / 2
                rippleColor: frame.tone.onContainer
                z: 1
            }

            Matus.MatusIcon {
                anchors.centerIn: parent
                text: "arrow_back"
                font.pixelSize: 16
                color: frame.tone.onContainer
                z: 1
            }

            MouseArea {
                id: backArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => backRipple.triggerRipple(mouse.x, mouse.y)
                onClicked: frame.backRequested()
            }
        }

        Matus.MatusText {
            Layout.fillWidth: true
            text: frame.title
            size: 17
            axes: ({ "wght": 400, "opsz": 18 })
            color: Matus.Theming.surfaceOn
            elide: Text.ElideRight
        }

        Loader {
            visible: !!frame.accessory
            sourceComponent: frame.accessory
            Layout.alignment: Qt.AlignVCenter
        }

        Lucid.MatusWifiToggle {
            Layout.alignment: Qt.AlignVCenter
            visible: frame.powerVisible
            enabled: frame.powerAvailable
            Accessible.name: frame.title
            checked: frame.powered
            accentColor: frame.tone.accent
            accentFg: frame.tone.onAccent
            onToggled: frame.powerRequested(!checked)
        }
    }

    // Header divider doubling as the MDC disjoint linear scan progress rail
    Lucid.MatusScanRail {
        id: scanRail
        anchors.top: headerRow.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        height: 4
        barHeight: 4
        running: frame.scanning
        indicatorColor: frame.tone.accent
        trackColor: Matus.Theming.secondaryContainer
    }

    Flickable {
        id: scroller

        anchors.top: scanRail.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: frame.bodyHeight
        clip: true
        pixelAligned: true
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: contents
            width: scroller.width
            height: frame.bodyHeight
        }
    }

    // Keep native text on the same pixel grid through open, resize and close.
    // Paint just the bottom edge instead of moving the list into a texture.
    Rectangle {
        anchors.bottom: scroller.bottom
        anchors.left: scroller.left
        anchors.right: scroller.right
        height: Math.min(24, scroller.height * 0.15)
        readonly property real remaining: scroller.contentHeight - scroller.height
            - (scroller.contentY - scroller.originY)
        opacity: Math.max(0, Math.min(1, (remaining - 1) / Math.max(1, height)))
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Matus.Theming.surface, 0) }
            GradientStop { position: 1; color: Matus.Theming.surface }
        }
    }
}
