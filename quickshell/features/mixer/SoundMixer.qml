pragma ComponentBehavior: Bound
import "../../components" as Ui
import "../music" as Music
import "../../modules" as Shared
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import "../.."
import "../../modules/matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    readonly property var engine: root.soundMix
    property bool saved: false
    property string choosing: ""
    property string confirming: ""
    readonly property var selected: engine.applications.find(app => app.key === choosing)
    readonly property var preference: engine.ruleFor(choosing)
    readonly property bool offline: !!preference?.device && !engine.outputs.some(o => o.name === preference.device)
    // Leave a little of the next row visible when more apps are available.
    readonly property int calculatedHeight: {
        const rows = selected ? (engine.outputs.length + 1) * 38
            : saved ? engine.rules.length * 68 : engine.applications.length * 90
        return Math.min(402, Math.max(238, (selected ? 122 : 138) + rows - 6))
    }
    onSelectedChanged: if (!selected) choosing = ""
    onSavedChanged: confirming = ""
    function back() {
        if (choosing) choosing = ""
        else if (confirming) confirming = ""
        else {
            if (root.mixerReturnMode === "music") root.requestedMusicPanel = "players"
            root.navigateBack()
        }
    }
    Keys.onEscapePressed: event => {
        back()
        event.accepted = true
    }
    component Label: Text {
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        renderType: Text.NativeRendering
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component AppIcon: Item {
        required property var app
        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
        readonly property string url: Quickshell.iconPath(app.icon, true) || Quickshell.iconPath(app.name.toLowerCase(), true)
        Image {
            id: icon
            anchors.fill: parent
            source: parent.url
            sourceSize: Qt.size(48,48)
            asynchronous: true
            fillMode: Image.PreserveAspectFit
        }
        Matus.MatusIcon {
            anchors.centerIn: parent
            visible: icon.status !== Image.Ready
            text: "graphic_eq"
            color: Theme.accent
            font.pixelSize: 20
        }
    }

    component LiveRow: Rectangle {
        id: row
        required property var modelData
        readonly property var app: modelData
        readonly property var target: page.engine.outputFor(app.nodes[0])
        readonly property bool muted: app.nodes.every(n => !!n?.audio?.muted)
        readonly property real level: app.nodes.reduce((v,n) => Math.max(v, n?.audio?.volume || 0), 0)
        height: 84
        radius: 16
        color: Theme.glassLow
        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 4
            RowLayout {
                spacing: 10
                AppIcon { app: row.app }
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: row.app.name
                    font.pixelSize: 15
                }
                TextMetrics {
                    id: routeLabel
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    text: page.engine.deviceName(row.target)
                    elide: Text.ElideRight
                    elideWidth: Math.round(row.width * .44) - 54
                }
                Ui.MusicActionButton {
                    Layout.maximumWidth: Math.round(row.width * .44)
                    iconName: "expand_more"
                    text: routeLabel.elidedText
                    Accessible.name: "Output for " + row.app.name + ", " + routeLabel.text
                    onClicked: page.choosing = row.app.key
                }
            }
            RowLayout {
                spacing: 10
                Shared.IrisScrubber {
                    id: slider
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    value: Math.min(1, row.level)
                    seekable: true
                    Accessible.name: row.app.name + " volume"
                    trackColor: Theme.glassHighest
                    fillColor: row.muted ? Theme.subtext : Theme.accent
                    onMoved: next => page.engine.setLevel(row.app, next, false)
                    onSeekRequested: next => page.engine.setLevel(row.app, next, true)
                }
                Label {
                    Layout.preferredWidth: 43
                    horizontalAlignment: Text.AlignRight
                    font.features: ({tnum: 1})
                    text: Math.round(100 * (slider.isDragging ? slider.dragValue : row.level)) + "%"
                    color: row.muted ? Theme.subtext : Theme.text
                    font.pixelSize: 13
                }
                Music.MusicIconButton {
                    hint: (row.muted ? "Unmute " : "Mute ") + row.app.name
                    iconName: row.muted ? "volume_off" : "volume_up"
                    active: row.muted
                    onClicked: page.engine.mute(row.app, !row.muted)
                }
            }
        }
    }
    component SavedRow: Rectangle {
        id: pref
        required property var modelData
        readonly property var rule: modelData
        readonly property bool confirming: page.confirming === rule.key
        height: 62
        radius: 16
        color: Theme.glassLow
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10
            AppIcon { app: pref.rule }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 3
                Label { Layout.fillWidth: true; text: pref.rule.name }
                Label {
                    Layout.fillWidth: true
                    text: [pref.rule.volume !== undefined ? Math.round(pref.rule.volume * 100) + "%" : "",
                        pref.rule.muted ? "Muted" : pref.rule.muted === false ? "Unmuted" : "",
                        pref.rule.label].filter(Boolean).join("  ·  ")
                    color: Theme.subtext
                    font.pixelSize: 12
                }
            }
            Ui.MusicActionButton {
                text: pref.confirming ? "Confirm" : "Forget"
                active: pref.confirming
                onClicked: {
                    if (pref.confirming) {
                        page.confirming = ""
                        page.engine.forget(pref.rule)
                    } else page.confirming = pref.rule.key
                }
            }
            Music.MusicIconButton {
                visible: pref.confirming
                hint: "Cancel"
                iconName: "close"
                onClicked: page.confirming = ""
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            spacing: 8
            Music.MusicIconButton { iconName: "arrow_back"; hint: "Back"; onClicked: page.back() }
            Label {
                text: page.selected ? page.selected.name : "Sound mixer"
                font.pixelSize: 18
                Layout.fillWidth: true
                Layout.minimumWidth: 0
            }
            Music.MusicIconButton { iconName: "close"; hint: "Close"; onClicked: root.collapseToIdle() }
        }
        RowLayout {
            visible: !page.selected
            spacing: 6
            Repeater {
                model: ["Apps", "Saved"]
                Ui.MusicActionButton {
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: modelData + "   " + (index ? page.engine.rules.length : page.engine.applications.length)
                    active: page.saved === (index === 1)
                    onClicked: page.saved = index === 1
                }
            }
        }
        Label {
            visible: !!page.selected
            Layout.fillWidth: true
            text: "Choose an output for this app"
            color: Theme.subtext
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                id: list
                anchors.fill: parent
                visible: !page.selected
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: page.saved ? page.engine.rules : page.engine.applications
                delegate: Loader {
                    id: holder
                    required property var modelData
                    width: list.width
                    sourceComponent: page.saved ? savedDelegate : liveDelegate
                    Component { id: liveDelegate; LiveRow { width: list.width; modelData: holder.modelData } }
                    Component { id: savedDelegate; SavedRow { width: list.width; modelData: holder.modelData } }
                }
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
            }
            Column {
                anchors.centerIn: parent
                visible: !list.count && !page.selected
                spacing: 8
                Matus.MatusIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: page.saved ? "bookmark" : "tune"
                    font.pixelSize: 34
                    color: Theme.accent
                }
                Label { text: page.saved ? "No saved settings yet" : "Play audio to see apps here" }
            }
            ListView {
                anchors.fill: parent
                visible: !!page.selected
                clip: true
                spacing: 6
                model: page.selected ? [null].concat(page.engine.outputs) : []
                delegate: Ui.MusicActionButton {
                    id: chooser
                    required property var modelData
                    readonly property var rule: page.engine.ruleFor(page.choosing)
                    width: ListView.view.width
                    centered: false
                    horizontalPadding: 14
                    iconName: !modelData ? "sync" : /bluez|headphone|buds/i.test(modelData.name) ? "headphones" : "speaker"
                    TextMetrics {
                        id: outputLabel
                        font.family: "Google Sans Flex"
                        font.pixelSize: 13
                        text: page.engine.deviceName(chooser.modelData)
                        elide: Text.ElideRight
                        elideWidth: Math.max(1, chooser.width - (chooser.active ? 134 : 66))
                    }
                    text: outputLabel.elidedText
                    Accessible.name: outputLabel.text
                    active: (rule?.device || "") === (modelData?.name || "")
                    trailingText: active ? "Selected" : ""
                    onClicked: {
                        if (page.selected) page.engine.route(page.selected, modelData)
                        page.choosing = ""
                    }
                }
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
            }
        }
        Label {
            Layout.fillWidth: true
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            color: page.engine.storageError ? Theme.error : Theme.subtext
            text: page.engine.storageError || (page.selected ? (page.offline ? "Saved output offline · " + page.preference.label : "System default follows your output changes.")
                : page.saved ? "Forget stops restoring this app’s settings."
                : "Changes are saved on this device.")
        }
    }
}
