import "../../components" as Ui
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import "../../modules/matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    Keys.onEscapePressed: (event) => {
        if (root.canNavigateBack) root.navigateBack();
        else root.collapseToIdle();
        event.accepted = true;
    }
    component Label: Text {
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    property var bindings: ({})
    property bool unavailable: false
    function refreshBindings(): void { debounce.restart() }
    Timer {
        id: debounce
        interval: 100
        onTriggered: if (reader.running) restart(); else reader.running = true
    }
    Process {
        id: reader
        running: true
        command: ["python3", "-B", Quickshell.shellPath("scripts/more_shortcuts.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.bindings = JSON.parse(text)
                    page.unavailable = false
                } catch (e) {
                    page.bindings = ({})
                    page.unavailable = true
                }
            }
        }
    }
    component Section: ColumnLayout {
        id: group
        required property string title
        required property var entries
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: entries.length * 36 + 32
        spacing: 5
        Label {
            Layout.leftMargin: 10
            text: group.title
            color: Theme.accent
            font.pixelSize: 13
            font.weight: Font.Normal
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Theme.glassLow
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 0
                Repeater {
                    model: group.entries
                    delegate: Rectangle {
                        id: entry
                        required property var modelData
                        readonly property string route: modelData.route
                        readonly property string keys: (page.bindings[modelData.shortcuts?.[0]] || page.bindings[route] || []).join("  /  ")
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        radius: 12
                        activeFocusOnTab: true
                        color: press.pressed ? Qt.alpha(Theme.accent, .22) : over.hovered || activeFocus ? Theme.glassHighest : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.title + (keys ? ", " + keys : "")
                        Accessible.onPressAction: root.features.open(route)
                        Keys.onReturnPressed: root.features.open(route)
                        Keys.onSpacePressed: root.features.open(route)
                        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                        TapHandler { id: press; onTapped: root.features.open(entry.route) }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10
                            Matus.MatusIcon {
                                text: entry.modelData.icon
                                font.pixelSize: 17
                                color: over.hovered || entry.activeFocus ? Theme.accent : Theme.subtext
                            }
                            Label { text: entry.modelData.title; Layout.fillWidth: true }
                            Label {
                                visible: !!entry.keys
                                text: entry.keys
                                font.pixelSize: 11
                                color: Theme.subtext
                            }
                            Matus.MatusIcon {
                                visible: !entry.keys
                                text: "chevron_right"
                                font.pixelSize: 15
                                color: Theme.subtext
                            }
                        }
                    }
                }
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            spacing: 10
            Ui.IslandButton { iconName: "arrow_back"; Accessible.name: "Back"; onClicked: root.canNavigateBack ? root.navigateBack() : root.openUtility("", false, true) }
            Label { text: "More tools"; font.pixelSize: 19; Layout.fillWidth: true }
            Label { visible: page.unavailable; text: "Shortcuts unavailable"; color: Theme.subtext; font.pixelSize: 12 }
            Ui.IslandButton { iconName: "close"; Accessible.name: "Close"; onClicked: root.collapseToIdle() }
        }
        RowLayout {
            spacing: 12
            Section {
                title: "Workspace"
                entries: root.features.section(title)
            }
            Section {
                title: "System"
                entries: root.features.section(title)
            }
        }
        RowLayout {
            spacing: 12
            Section {
                title: "Desktop"
                entries: root.features.section(title)
            }
            Section {
                title: "Clock & media"
                entries: root.features.section(title)
            }
        }
    }
}
