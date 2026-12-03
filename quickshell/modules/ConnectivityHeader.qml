import QtQuick
import QtQuick.Layouts
import qs
import "matusnip" as Matus

RowLayout {
    id: header
    required property string title
    required property string status
    required property bool powered
    property bool showPower: true
    property bool powerAvailable: true

    signal backRequested()
    signal powerRequested(bool enabled)

    spacing: 10
    implicitHeight: 40

    Matus.MatusIconButton {
        buttonSize: 32
        iconSize: 17
        iconName: "arrow_back"
        restShape: Matus.MaterialShape.Shape.Circle
        morphShape: Matus.MaterialShape.Shape.Cookie9Sided
        engage: Matus.MatusIconButton.Engage.Leap
        bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
        hoverColor: Qt.alpha(Theme.accent, 0.22)
        iconColor: Theme.alpha(Theme.text, 0.88)
        hoverIconColor: Theme.text
        rippleColor: Theme.accent
        nudgeOnHover: true
        Accessible.role: Accessible.Button
        Accessible.name: "Back to Control Center"
        onClicked: header.backRequested()
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 1

        Matus.MatusText {
            Layout.fillWidth: true
            text: header.title
            size: 16
            weight: Matus.MatusText.Weight.Medium
            axes: ({ "wght": 500, "wdth": 100 })
            color: Matus.Theming.surfaceOn
            elide: Text.ElideRight
        }

        Matus.MatusText {
            Layout.fillWidth: true
            text: header.status
            size: 12
            weight: Matus.MatusText.Weight.Regular
            axes: ({ "wght": 420, "wdth": 100 })
            color: Matus.Theming.surfaceVariantOn
            elide: Text.ElideRight
        }
    }

    ConnectivityToggle {
        visible: header.showPower
        powered: header.powered
        enabled: header.powerAvailable
        Accessible.name: header.title
        onClicked: header.powerRequested(!header.powered)
    }
}
