import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

Column {
    id: panel
    readonly property var ui: parent.host
    readonly property string script: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/kitty/dynamic-you/editor.py"
    property var saved: null
    property var defaults: null
    property var draft: ({size: 0, padding: 10, opacity: 100, cursor: "beam", trail: false, tabs: "bottom", greeting: "compact", alerts: false})
    property real inheritedSize: 13
    property string notice: "Loading terminal settings…"
    readonly property bool dirty: saved !== null && JSON.stringify(saved) !== JSON.stringify(draft)
    spacing: 10

    function change(key, value) {
        const next = Object.assign({}, draft)
        next[key] = value
        draft = next
        notice = ""
    }
    function load(save) {
        worker.command = ["python3", panel.script].concat(save ? [JSON.stringify(draft)] : [])
        worker.running = true
    }
    Component.onCompleted: load(false)
    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text)
                    panel.notice = panel.saved ? "Saved. New windows use the greeting." : ""
                    panel.saved = data.values
                    panel.defaults = data.defaults
                    panel.draft = data.values
                    panel.inheritedSize = data.fontSize
                } catch (e) {
                    panel.notice = "Studio settings unavailable. Check Kitty."
                }
            }
        }
    }

    component LabelText: Text {
        color: panel.ui.cInk
        font.family: panel.ui.fontBody
        font.pixelSize: 13
        elide: Text.ElideRight
    }
    component Action: AbstractButton {
        id: action
        property bool primary: false
        implicitWidth: Math.max(72, contentItem.implicitWidth + 24)
        implicitHeight: 32
        hoverEnabled: true
        activeFocusOnTab: true
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) click() }
        opacity: enabled ? 1 : 0.48
        background: Rectangle {
            radius: 10
            color: action.primary ? panel.ui.cAccent : action.hovered ? panel.ui.tint(0.13) : panel.ui.tint(0.065)
            border.color: action.visualFocus ? panel.ui.cInk : "transparent"
        }
        contentItem: LabelText {
            text: action.text
            color: action.primary ? panel.ui.cOnAccent : panel.ui.cInk
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
    component Choice: RowLayout {
        id: choice
        required property string title
        required property string field
        required property var options
        property var labels: options
        width: parent.width
        spacing: 6
        LabelText { text: choice.title; Layout.fillWidth: true }
        Repeater {
            model: choice.options
            Action {
                required property var modelData
                required property int index
                text: choice.labels[index]
                Accessible.name: choice.title + " " + text
                primary: panel.draft[choice.field] === modelData
                onClicked: panel.change(choice.field, modelData)
            }
        }
    }
    component Adjust: RowLayout {
        id: adjust
        required property string title
        required property string field
        required property int low
        required property int high
        property string unit: " pt"
        width: parent.width
        LabelText { text: adjust.title; Layout.fillWidth: true }
        Slider {
            id: slider
            objectName: adjust.field
            activeFocusOnTab: true
            Layout.preferredWidth: Math.min(320, adjust.width * 0.5)
            Layout.preferredHeight: 32
            Accessible.name: adjust.title
            from: adjust.low
            to: adjust.high
            stepSize: 1
            snapMode: Slider.SnapAlways
            value: panel.draft[adjust.field] || (adjust.field === "size" ? panel.inheritedSize : 0)
            onMoved: panel.change(adjust.field, Math.round(value))
            background: Rectangle {
                x: slider.leftPadding
                y: (slider.height - height) / 2
                width: slider.availableWidth
                height: 5
                radius: 3
                color: panel.ui.tint(0.12)
                Rectangle { height: parent.height; width: parent.width * slider.visualPosition; radius: 3; color: panel.ui.cAccent }
            }
            handle: Rectangle {
                width: 16; height: 16; radius: 8
                x: slider.leftPadding + (slider.availableWidth - width) * slider.visualPosition
                y: (slider.height - height) / 2
                color: panel.ui.cAccent
                border.color: slider.visualFocus ? panel.ui.cInk : "transparent"
            }
        }
        LabelText {
            Layout.preferredWidth: 60
            horizontalAlignment: Text.AlignRight
            text: slider.value + adjust.unit
        }
    }

    Rectangle {
        width: parent.width
        height: 142
        radius: 18
        color: panel.ui.tint(0.14)
        clip: true
        Rectangle {
            anchors.fill: parent
            radius: 18
            color: panel.ui.alpha(panel.ui.cBg, panel.draft.opacity / 100)
        }
        Row {
            x: 14
            y: panel.draft.tabs === "top" ? 5 : parent.height - height - 5
            spacing: 14
            LabelText { text: "1  zsh"; color: panel.ui.cAccent; font.pixelSize: 11; font.bold: true }
            LabelText { text: "2  nvim"; color: panel.ui.cMuted; font.pixelSize: 11 }
        }
        Column {
            anchors.verticalCenterOffset: panel.draft.tabs === "top" ? 10 : -10
            x: 14 + panel.draft.padding
            width: parent.width - 2 * x
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            LabelText {
                visible: panel.draft.greeting !== "off"
                text: panel.draft.greeting === "full" ? "✦  System information   ·   Fastfetch" : "✦  " + Quickshell.env("USER") + "   ·   " + Qt.formatDate(new Date(), "ddd dd MMM")
                color: panel.ui.cMuted
                font.family: "JetBrainsMono Nerd Font"
                width: parent.width
            }
            LabelText {
                id: sample
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: Math.round(1.33 * (panel.draft.size || panel.inheritedSize))
                color: panel.ui.cAccent
                text: "~/git/dynamic_you    main"
                width: parent.width
            }
            Row {
                spacing: 6
                LabelText { text: "❯"; font: sample.font; color: panel.ui.cAccent }
                Rectangle {
                    width: panel.draft.cursor === "beam" ? 2 : Math.ceil(sample.font.pixelSize * 0.6)
                    height: panel.draft.cursor === "underline" ? 2 : sample.font.pixelSize
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3
                    color: panel.ui.cInk
                    Rectangle {
                        visible: panel.draft.trail
                        x: parent.width + 3
                        height: parent.height
                        width: 9
                        color: panel.ui.alpha(panel.ui.cInk, 0.24)
                    }
                }
            }
        }
    }
    Rectangle {
        width: parent.width
        height: controls.implicitHeight + 24
        radius: 18
        color: panel.ui.tint(0.04)
        Column {
            id: controls
            x: 14; y: 12; width: parent.width - 28
            spacing: 5
            enabled: panel.saved !== null && !worker.running
            Adjust { title: "Font size"; field: "size"; low: 9; high: 22 }
            Adjust { title: "Padding"; field: "padding"; low: 0; high: 24 }
            Adjust { title: "Opacity"; field: "opacity"; low: 65; high: 100; unit: "%" }
            Choice { title: "Cursor"; field: "cursor"; options: ["beam","block","underline"]; labels: ["Beam","Block","Underline"] }
            Choice { title: "Cursor trail"; field: "trail"; options: [false,true]; labels: ["Off","On"] }
            Choice { title: "Tabs"; field: "tabs"; options: ["top","bottom"]; labels: ["Top","Bottom"] }
            Choice { title: "Greeting"; field: "greeting"; options: ["off","compact","full"]; labels: ["Off","Compact","Full"] }
            Choice { title: "Background job alerts"; field: "alerts"; options: [false,true]; labels: ["Off","After 15 s"] }
        }
    }
    RowLayout {
        width: parent.width
        enabled: panel.saved !== null && !worker.running
        Action { text: "Reset"; onClicked: { panel.draft = panel.defaults; panel.notice = "" } }
        LabelText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 12
            color: panel.ui.cMuted
            text: panel.notice || (panel.dirty ? "Preview only" : "Colors follow your desktop")
        }
        Action { text: "Undo"; enabled: panel.dirty; onClicked: { panel.draft = panel.saved; panel.notice = "" } }
        Action { text: "Apply"; primary: true; enabled: panel.dirty; onClicked: panel.load(true) }
    }
}
