import QtQuick
import QtQuick.Layouts
import qs
import "./wallhaven"

Item {
    id: activityPanel
    readonly property var service: root.activityStatus
    readonly property var items: service.items
    readonly property bool hasTransfers: service.transferKeys.length > 0
    function isTransfer(item) {
        return !!service.transferKey(item)
    }
    readonly property int targetHeight: 70 + (items.length ? items.slice(0, 5).reduce(
        (sum, item) => sum + (isTransfer(item) ? 110 : 70), 0) : 78)
    component Label: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Label { text: activityPanel.items.length && activityPanel.items.every(t => t.mode === "folder") ? "Downloads" : "Live activities"; font.pixelSize: 21; font.weight: Font.DemiBold; Layout.fillWidth: true }
            Label {
                text: activityPanel.items.length + " active"
                visible: activityPanel.hasTransfers
                font.pixelSize: 12
                color: Theme.subtext
            }
            GalleryButton {
                visible: activityPanel.hasTransfers
                iconName: activityPanel.service.transfersHidden ? "visibility" : "visibility_off"
                text: activityPanel.service.transfersHidden ? "Show" : "Hide"
                tooltip: activityPanel.service.transfersHidden ? "Show download indicator" : "Hide indicator for current transfers"
                onClicked: activityPanel.service.toggleIndicators()
            }
            GalleryButton { iconName: "close"; tooltip: "Close"; onClicked: root.collapseToIdle() }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: activityPanel.items.length
            boundsBehavior: Flickable.StopAtBounds
            Label {
                anchors.centerIn: parent
                visible: !activityPanel.items.length
                color: Theme.subtext
                text: "No active tasks"
            }
            delegate: Rectangle {
                id: card
                required property int index
                readonly property var entry: activityPanel.items[index] ?? ({})
                width: ListView.view.width
                readonly property bool transfer: activityPanel.isTransfer(entry)
                readonly property bool known: entry.progress >= 0
                height: transfer ? 106 : 66
                radius: 6
                topLeftRadius: index === 0 ? 21 : radius
                topRightRadius: topLeftRadius
                bottomLeftRadius: index === activityPanel.items.length - 1 ? 21 : radius
                bottomRightRadius: bottomLeftRadius
                color: Theme.m3.surface_container ?? Theme.colors.card_bg

                Loader {
                    anchors.fill: parent
                    active: card.transfer
                    sourceComponent: ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 7
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Rectangle {
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: 13
                                color: Theme.primaryContainer
                                Label {
                                    anchors.centerIn: parent
                                    font.family: Theme.fontFamilyIcon
                                    text: card.entry.glyph ?? "download"
                                    font.pixelSize: 21
                                    color: Theme.fgPrimaryContainer
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 1
                                Label {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: card.entry.title ?? ""
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    maximumLineCount: 1
                                }
                                Label {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: card.entry.mode === "folder" ? (card.entry.received ? card.entry.received + " received" : "Downloading") : card.entry.info ?? ""
                                    font.pixelSize: 12
                                    color: Theme.subtext
                                    maximumLineCount: 1
                                }
                            }
                            GalleryButton {
                                iconName: card.entry.mode === "folder" ? "folder_open" : "arrow_outward"
                                tooltip: card.entry.mode === "folder" ? "Open Downloads" : card.entry.mode === "app" ? "Task Manager" : "Open"
                                active: true
                                onClicked: activityPanel.service.open(card.entry)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Label {
                                visible: !!card.entry.speed
                                text: card.entry.speed ?? ""
                                font.pixelSize: 13
                                font.features: ({ "tnum": 1 })
                            }
                            Item {
                                id: strip
                                Layout.fillWidth: true
                                implicitHeight: 12
                                property real amount: Math.min(1, Math.max(0, card.entry.progress ?? 0))
                                Behavior on amount { NumberAnimation { duration: Theme.ms(400); easing.type: Easing.OutCubic } }
                                property real phase: -0.2
                                NumberAnimation on phase {
                                    running: !card.known && strip.visible
                                    from: -0.2; to: 1.2; loops: Animation.Infinite; duration: 1500
                                }
                                Row {
                                    anchors.fill: parent
                                    spacing: 3
                                    Repeater {
                                        model: 32
                                        Rectangle {
                                            required property int index
                                            width: Math.max(1, (strip.width - 93) / 32)
                                            height: strip.height
                                            radius: 3
                                            color: Theme.accent
                                            opacity: 0.2 + 0.8 * (card.known
                                                ? Math.max(0, Math.min(1, strip.amount * 32 - index))
                                                : Math.max(0, 1 - Math.abs(strip.phase - index / 31) * 5))
                                        }
                                    }
                                }
                            }
                            Label {
                                visible: card.known
                                text: card.entry.value ?? ""
                                color: Theme.accent
                                font.pixelSize: 21
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }
                RowLayout {
                    visible: !card.transfer
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10
                    Label {
                        text: card.entry.glyph ?? ""
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 22
                        color: card.entry.mode === "recorder" ? Theme.colors.error : Theme.accent
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Label { Layout.fillWidth: true; Layout.minimumWidth: 0; text: card.entry.title ?? ""; font.weight: Font.Medium }
                            Label { text: card.entry.value ?? ""; font.features: ({ "tnum": 1 }); color: Theme.accent }
                        }
                        Label { Layout.fillWidth: true; Layout.minimumWidth: 0; text: card.entry.info ?? ""; color: Theme.subtext; font.pixelSize: 12 }
                        Rectangle {
                            visible: card.entry.progress >= 0
                            Layout.fillWidth: true
                            height: 3
                            radius: 2
                            color: Qt.alpha(Theme.text,0.14)
                            Rectangle {
                                radius: 2
                                height: parent.height
                                width: parent.width * Math.min(1,Math.max(0,card.entry.progress ?? 0))
                                color: Theme.accent
                                Behavior on width { NumberAnimation { duration: 220 } }
                            }
                        }
                    }
                    GalleryButton {
                        visible: card.entry.playing !== undefined
                        iconName: card.entry.playing ? "pause" : "play_arrow"
                        tooltip: card.entry.playing ? "Pause" : "Resume"
                        onClicked: activityPanel.service.toggle(card.entry)
                    }
                    GalleryButton {
                        iconName: card.entry.mode === "folder" ? "folder_open" : "arrow_outward"
                        tooltip: card.entry.mode === "folder" ? "Open Downloads" : card.entry.mode === "app" ? "Task Manager" : "Open"
                        onClicked: activityPanel.service.open(card.entry)
                    }
                }
            }
        }
    }
}
