import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs
import "./wallhaven"

FocusScope {
    id: shelf
    focus: true
    property var selected: []
    property bool confirming: false
    property string feedback: ""
    readonly property var files: root.shelfFiles
    readonly property var batch: selected.length ? selected : files
    function path(url) { return decodeURIComponent(url.slice(7)) }
    function toggle(url) {
        selected = selected.includes(url) ? selected.filter(item => item !== url) : selected.concat(url)
    }
    function remove(urls) {
        root.shelfFiles = files.filter(item => !urls.includes(item))
    }
    onFilesChanged: {
        confirming = false
        selected = selected.filter(item => files.includes(item))
    }
    onSelectedChanged: confirming = false
    Connections {
        target: root
        function onActiveModeChanged() {
            shelf.confirming = false
            shelf.selected = []
            if (root.activeMode !== "shelf") picker.close()
        }
    }
    Keys.onPressed: event => {
        if (event.matches(StandardKey.SelectAll)) {
            selected = files.slice()
            event.accepted = true
        }
    }
    FileDialog {
        id: picker
        fileMode: FileDialog.OpenFiles
        title: "Add to File Shelf"
        onAccepted: root.addShelfFiles(selectedFiles)
    }
    Process {
        id: copyPaths
        property string payload
        command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
        stdinEnabled: true
        onStarted: {
            write(payload)
            stdinEnabled = false
        }
        onExited: code => {
            payload = ""
            shelf.feedback = code === 0 ? "Paths copied" : "Copy failed"
            clearFeedback.restart()
        }
    }
    Timer { id: clearFeedback; interval: 1600; onTriggered: shelf.feedback = "" }
    component Label: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
    }
    component Symbol: Label {
        font.family: Theme.fontFamilyIcon
        font.variableAxes: ({ "FILL": 1, "opsz": 24 })
        font.pixelSize: 24
        color: Theme.accent
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Symbol { text: "inventory_2" }
            Label { text: "File Shelf"; font.pixelSize: 19; font.weight: Font.DemiBold }
            Label {
                Layout.fillWidth: true
                color: Theme.subtext
                text: shelf.files.length ? "·  " + shelf.files.length : ""
            }
            GalleryButton { text: "Add files"; iconName: "add"; primary: true; onClicked: picker.open() }
            GalleryButton { iconName: "close"; tooltip: "Close shelf"; onClicked: root.collapseToIdle() }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !shelf.files.length
            radius: 16
            color: Theme.colors.card_bg
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 7
                Symbol { Layout.alignment: Qt.AlignHCenter; text: "move_to_inbox"; font.pixelSize: 42 }
                Label { Layout.alignment: Qt.AlignHCenter; text: "Drop files on the bar"; font.pixelSize: 19; font.weight: Font.Medium }
                Label { Layout.alignment: Qt.AlignHCenter; text: "Drag them out to another app whenever you’re ready."; color: Theme.subtext }
            }
        }
        GridView {
            id: grid
            visible: shelf.files.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: shelf.files
            cellWidth: width / 3
            cellHeight: height / 2
            boundsBehavior: Flickable.StopAtBounds
            onCountChanged: if (count) positionViewAtBeginning()
            delegate: Item {
                id: tile
                required property string modelData
                readonly property string name: shelf.path(modelData).split("/").filter(Boolean).pop() || "/"
                readonly property string ext: name.includes(".") ? name.split(".").pop().toLowerCase() : ""
                readonly property bool chosen: shelf.selected.includes(modelData)
                readonly property var urls: chosen ? shelf.selected : [modelData]
                width: grid.cellWidth
                height: grid.cellHeight
                Rectangle {
                    id: face
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: 14
                    color: tile.chosen ? Qt.tint(Theme.colors.card_bg, Qt.alpha(Theme.accent,0.16))
                        : hover.hovered ? Qt.tint(Theme.colors.card_bg, Qt.alpha(Theme.text,0.06)) : Theme.colors.card_bg
                    Behavior on color { ColorAnimation { duration: 120 } }
                    HoverHandler { id: hover; cursorShape: Qt.OpenHandCursor }
                    TapHandler { onTapped: shelf.toggle(tile.modelData) }
                    DragHandler { id: grip; target: null; acceptedButtons: Qt.LeftButton }
                    Drag.active: grip.active
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.proposedAction: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": tile.urls.join("\r\n") + "\r\n" })
                    Drag.imageSource: preview.status === Image.Ready ? preview.source : Quickshell.iconPath("text-x-generic")
                    Drag.imageSourceSize: Qt.size(64,64)
                    Drag.hotSpot: Qt.point(24,24)
                    Image {
                        id: preview
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        width: parent.width - 78
                        height: parent.height - 46
                        asynchronous: true
                        sourceSize: Qt.size(260,150)
                        fillMode: Image.PreserveAspectFit
                        autoTransform: true
                        source: /^(png|jpe?g|gif|webp|bmp|avif)$/.test(tile.ext) ? tile.modelData : ""
                    }
                    Column {
                        anchors.centerIn: preview
                        visible: preview.status !== Image.Ready
                        spacing: 3
                        Symbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.pixelSize: 32
                            text: /^(mp4|mkv|webm|mov)$/.test(tile.ext) ? "movie" : /^(mp3|ogg|flac|wav)$/.test(tile.ext) ? "music_note"
                                : /^(zip|gz|rar|7z)$/.test(tile.ext) ? "folder_zip" : tile.ext ? "description" : "folder"
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: tile.ext.slice(0,8).toUpperCase(); font.pixelSize: 11; color: Theme.subtext }
                    }
                    Label {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 24
                        text: tile.name
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Symbol { x: 9; y: 9; font.pixelSize: 18; visible: tile.chosen; text: "check_circle" }
                    GalleryButton {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 3
                        visible: hover.hovered || hovered
                        iconName: "close"
                        quiet: true
                        tooltip: "Remove from shelf"
                        onClicked: shelf.remove([tile.modelData])
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8
            Label {
                Layout.fillWidth: true
                color: Theme.subtext
                font.pixelSize: 13
                text: shelf.feedback || (shelf.selected.length ? shelf.selected.length + " selected  ·  Drag together"
                    : shelf.files.length ? "Click to select  ·  Drag to copy" : "Temporary until shell restart  ·  Originals stay in place")
            }
            GalleryButton {
                visible: shelf.files.length > 0
                text: shelf.selected.length ? "Deselect" : "Select all"
                quiet: true
                onClicked: shelf.selected = shelf.selected.length ? [] : shelf.files.slice()
            }
            GalleryButton {
                visible: shelf.files.length > 0
                text: "Copy paths"
                enabled: !copyPaths.running
                onClicked: {
                    copyPaths.payload = shelf.batch.map(url => shelf.path(url)).join("\n")
                    copyPaths.stdinEnabled = true
                    copyPaths.running = true
                }
            }
            GalleryButton {
                visible: shelf.files.length > 0
                text: shelf.confirming ? "Confirm clear" : shelf.selected.length ? "Remove" : "Clear shelf"
                onClicked: {
                    if (shelf.selected.length || shelf.confirming) shelf.remove(shelf.batch)
                    else shelf.confirming = true
                }
            }
        }
    }
}
