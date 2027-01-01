pragma ComponentBehavior: Bound
import "../../components" as Ui
import "../music" as Music
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Widgets
import "../.."
import "../../modules/matusnip" as Matus

ColumnLayout {
    id: history
    required property var songs
    signal selected(var song)
    signal bookmark(var song)
    property bool savedOnly: false
    spacing: 8
    component Label: Text {
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        color: Theme.text
        elide: Text.ElideRight
    }
    RowLayout {
        spacing: 6
        Repeater {
            model: ["Recent", "Saved"]
            Ui.MusicActionButton {
                required property int index
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData
                iconName: index ? "bookmark" : "history"
                active: history.savedOnly === (index === 1)
                onClicked: history.savedOnly = index === 1
            }
        }
    }
    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 16
        color: Theme.glassLow
        Label {
            anchors.centerIn: parent
            visible: !list.count
            color: Theme.subtext
            text: history.savedOnly ? "Bookmark a match to keep it here." : "Songs you identify will appear here."
        }
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 5
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: history.savedOnly ? history.songs.filter(s => s.saved) : history.songs
            Controls.ScrollBar.vertical: Controls.ScrollBar {}
            delegate: RowLayout {
                id: row
                required property var modelData
                readonly property var song: modelData
                width: list.width - 4
                height: 53
                spacing: 2
                Controls.AbstractButton {
                    id: open
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    hoverEnabled: true
                    activeFocusOnTab: true
                    padding: 8
                    Accessible.name: row.song.title + " " + row.song.artist
                    onClicked: history.selected(row.song)
                    Keys.onReturnPressed: if (!event.isAutoRepeat) click()
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: Rectangle {
                        radius: 12
                        color: open.visualFocus || open.hovered ? Theme.glassHigh : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 10
                        ClippingRectangle {
                            Layout.preferredHeight: 36
                            Layout.preferredWidth: 36
                            radius: 8
                            color: Theme.glassHigh
                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                text: "music_note"
                                color: Theme.accent
                                font.pixelSize: 19
                                visible: image.status !== Image.Ready
                            }
                            Image {
                                id: image
                                anchors.fill: parent
                                source: row.song.covers[1] || row.song.covers[0] || ""
                                sourceSize: Qt.size(80,80)
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 2
                            Label { Layout.fillWidth: true; text: row.song.title; font.pixelSize: 14 }
                            Label {
                                Layout.fillWidth: true
                                color: Theme.subtext
                                text: row.song.artist || row.song.album || "Unknown artist"
                                font.pixelSize: 12
                            }
                        }
                        Label {
                            color: Theme.subtext
                            font.pixelSize: 11
                            text: {
                                const when = new Date(row.song.at)
                                return Qt.formatDateTime(when, when.toDateString() === new Date().toDateString() ? "HH:mm" : "MMM d")
                            }
                        }
                    }
                }
                Music.MusicIconButton {
                    iconName: "bookmark"
                    active: row.song.saved
                    iconFill: active ? 1 : 0
                    hint: active ? "Remove bookmark" : "Save song"
                    onClicked: history.bookmark(row.song)
                }
            }
        }
    }
}
