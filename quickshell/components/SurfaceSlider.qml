pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."
import "../modules/matusctrl" as MatusCtrl
import "../modules/matusnip" as Matus

RowLayout {
    id: row
    property int labelWidth: 72
    required property string label
    required property string preference
    property int lower: 0
    property int upper: 100
    property string unit: "%"
    property bool commitOnRelease: false
    property var pending: null
    readonly property int amount: pending ?? Prefs[preference]
    Layout.fillWidth: true
    spacing: 8

    function commit(n: int): void {
        Prefs.set(preference, Math.min(upper, Math.max(lower, n)))
        pending = null
    }

    Matus.MatusText {
        Layout.preferredWidth: row.labelWidth
        text: row.label
        color: Theme.colors.text_primary
        size: 13
    }
    MatusCtrl.MatusSlider {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: 32
        trackHeight: 16
        handleHeight: 26
        iconClickable: false
        icon: ""
        value: (row.amount - row.lower) / (row.upper - row.lower)
        activeFocusOnTab: true
        Accessible.role: Accessible.Slider
        Accessible.name: row.label
        Accessible.description: readout.text
        Accessible.onIncreaseAction: row.commit(row.amount + 1)
        Accessible.onDecreaseAction: row.commit(row.amount - 1)
        Keys.onLeftPressed: row.commit(row.amount - 1)
        Keys.onRightPressed: row.commit(row.amount + 1)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home) row.commit(row.lower)
            else if (event.key === Qt.Key_End) row.commit(row.upper)
            else return
            event.accepted = true
        }
        onMoved: (ratio, drag) => {
            const next = Math.round(row.lower + ratio * (row.upper - row.lower))
            // The compositor reads its parameters from disk. Apply once per drag.
            if (row.commitOnRelease && drag >= 0) row.pending = next
            else row.commit(row.pending ?? next)
        }
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: "transparent"
            border.color: Theme.pigment
            visible: parent.activeFocus
        }
    }
    Matus.MatusText {
        id: readout
        Layout.preferredWidth: 47
        horizontalAlignment: Text.AlignRight
        text: row.preference === "dockGlassTint" && row.amount === 0 ? "Auto"
            : row.unit === "×" ? (row.amount / 100).toFixed(2) + "×"
            : (row.lower < 0 && row.amount > 0 ? "+" : "") + row.amount + row.unit
        color: Theme.colors.text_secondary
        size: 12
    }
}
