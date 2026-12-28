import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import "../"
import "matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    readonly property var mix: root.ambientMixer
    function back() {
        if (root.ambientReturnMode === "idle") root.collapseToIdle()
        else root.switchMode(root.ambientReturnMode, true)
    }
    Keys.onEscapePressed: page.back()
    component Label: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }
    component Action: IslandButton {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            spacing: 10
            IslandButton { iconName: "arrow_back"; Accessible.name: "Back"; onClicked: page.back() }
            Label { text: "Ambient sounds"; font.pixelSize: 19; Layout.fillWidth: true }
            Label {
                color: Theme.accent
                font.pixelSize: 12
                text: !page.mix.layers.length ? "" : page.mix.paused ? "Paused"
                    : page.mix.remaining ? Math.floor(page.mix.remaining / 60) + ":" + String(page.mix.remaining % 60).padStart(2, "0")
                    : page.mix.layers.length + " playing"
            }
            IslandButton { iconName: "close"; Accessible.name: "Close"; onClicked: root.collapseToIdle() }
        }

        GridLayout {
            columns: 2
            rowSpacing: 6
            columnSpacing: 6
            Layout.fillWidth: true
            Layout.fillHeight: true
            Repeater {
                model: page.mix.tracks
                delegate: Rectangle {
                    id: tile
                    required property int index
                    required property var modelData
                    readonly property bool selected: page.mix.layers.includes(index)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 78
                    Layout.preferredWidth: 1
                    radius: selected ? 13 : 19
                    color: selected ? Qt.tint(Theme.glassCard, Qt.alpha(Theme.accent, 0.18))
                        : hover.hovered || activeFocus ? Theme.glassHigh : Theme.glassLow
                    Behavior on radius { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 135 } }
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: modelData.name
                    Accessible.checked: selected
                    Accessible.onPressAction: page.mix.toggle(index)
                    Keys.onSpacePressed: page.mix.toggle(index)
                    Keys.onReturnPressed: page.mix.toggle(index)
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    MouseArea { anchors.fill: parent; onClicked: page.mix.toggle(tile.index) }
                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 9
                        Matus.MatusIcon {
                            text: tile.modelData.icon
                            font.pixelSize: 22
                            color: tile.selected ? Theme.accent : Theme.subtext
                            fill: tile.selected ? 1 : 0
                        }
                        Label { text: tile.modelData.name; Layout.fillWidth: true }
                        Matus.MatusIcon {
                            text: tile.selected ? "check" : "add"
                            fill: tile.selected ? 1 : 0
                            font.pixelSize: 18
                            color: tile.selected ? Theme.accent : Theme.subtext
                        }
                    }
                    Controls.Slider {
                        id: level
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.bottomMargin: 3
                        height: 32
                        padding: 0
                        from: 0; to: 100; stepSize: 1
                        value: page.mix.levels[tile.index]
                        Accessible.name: tile.modelData.name + " volume"
                        onMoved: page.mix.setLevel(tile.index, value)
                        background: Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 6
                            radius: 3
                            color: Qt.alpha(Theme.text, 0.12)
                            Rectangle {
                                width: parent.width * level.visualPosition
                                height: parent.height
                                radius: 3
                                color: tile.selected ? Theme.accent : Qt.alpha(Theme.subtext, 0.52)
                            }
                        }
                        handle: Rectangle {
                            x: level.visualPosition * (level.width - width)
                            anchors.verticalCenter: parent.verticalCenter
                            width: 4; height: level.pressed || level.visualFocus ? 21 : 16
                            radius: 2
                            color: tile.selected || level.visualFocus ? Theme.accent : Theme.subtext
                        }
                    }
                }
            }
        }
        RowLayout {
            spacing: 6
            Matus.MatusIcon { text: "timer"; color: Theme.subtext; font.pixelSize: 18 }
            Label { text: "Sleep timer"; font.pixelSize: 13; Layout.rightMargin: 6 }
            Repeater {
                model: [0, 15, 30, 60]
                Action {
                    required property int modelData
                    text: modelData ? modelData + "m" : "Off"
                    active: page.mix.minutes === modelData
                    onClicked: page.mix.setTimer(modelData)
                }
            }
        }
        RowLayout {
            visible: page.mix.layers.length > 0
            spacing: 6
            Action {
                active: true
                text: page.mix.paused ? "Resume" : "Pause"
                onClicked: page.mix.paused = !page.mix.paused
            }
            Action { text: "Stop all"; onClicked: page.mix.reset() }
        }
        Label {
            visible: !page.mix.layers.length || !!page.mix.errorMessage
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 13
            text: page.mix.errorMessage || "Choose a sound to play. Combine several to make a mix."
            color: page.mix.errorMessage ? Theme.colors.error : Theme.subtext
        }
    }
}
