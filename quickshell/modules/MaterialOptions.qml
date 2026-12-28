pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../"
import "matusctrl" as MatusCtrl
import "matusnip" as Matus

ColumnLayout {
    id: options
    spacing: 6
    readonly property var keys: ["materialTint", "materialWarmth", "materialContrast",
        "materialAccent", "materialElevation", "materialTexture", "materialEdge"]

    component Action: MatusCtrl.MatusExpressiveButton {
        buttonHeight: 32
        fontWeightAxis: 400
        fontSize: 12
        horizontalPadding: iconName ? 10 : 0
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        border.width: activeFocus ? 1 : 0
        border.color: active ? onAccentColor : accentColor
    }
    component Choices: ColumnLayout {
        id: group
        required property string label
        required property string preference
        required property list<string> labels
        Layout.fillWidth: true
        spacing: 4
        Matus.MatusText {
            Layout.topMargin: 3
            text: group.label
            color: Theme.colors.text_secondary
            size: 12
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: group.labels
                Action {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 1
                    text: modelData
                    active: Prefs[group.preference] === modelData.toLowerCase()
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: group.label + " " + text
                    Accessible.checked: active
                    onClicked: Prefs.set(group.preference, modelData.toLowerCase())
                }
            }
        }
    }

    SurfaceSlider { label: "Tint"; preference: "materialTint" }
    SurfaceSlider { label: "Warmth"; preference: "materialWarmth"; lower: -100; unit: "" }
    SurfaceSlider { label: "Contrast"; preference: "materialContrast"; lower: -100; unit: "" }
    Choices { label: "Accent emphasis"; preference: "materialAccent"; labels: ["Auto", "Controls", "Icons", "Text", "Cards"] }
    Choices { label: "Elevation"; preference: "materialElevation"; labels: ["Flat", "Soft", "Raised", "Pop"] }
    Choices { label: "Texture"; preference: "materialTexture"; labels: ["Clean", "Grain", "Paper", "Frost"] }
    Choices { label: "Edge"; preference: "materialEdge"; labels: ["Auto", "None", "Line", "Glow", "Inset"] }
    Action {
        Layout.fillWidth: true
        Layout.topMargin: 6
        text: "Reset material"
        iconName: "restart_alt"
        fontSize: 13
        onClicked: Prefs.resetKeys(options.keys)
    }
}
