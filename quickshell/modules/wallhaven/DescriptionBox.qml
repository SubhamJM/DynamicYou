import QtQuick
import QtQuick.Layouts
import qs
import "../matusnip" as Matus

Item {
    id: root
    property alias text: tagDescriptionText.text
    property bool showArrows: true
    property bool showTab: true

    visible: tagDescriptionText.text.length > 0
    Layout.fillWidth: true
    implicitHeight: tagDescriptionBackground.implicitHeight

    Rectangle {
        id: tagDescriptionBackground
        color: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.55)
        anchors.fill: parent
        radius: 14
        implicitHeight: descriptionRow.implicitHeight + 12

        RowLayout {
            id: descriptionRow
            spacing: 6
            anchors {
                fill: parent
                leftMargin: 12
                rightMargin: 12
            }

            Text {
                id: tagDescriptionText
                Layout.fillWidth: true
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                color: Theme.text
                renderType: Text.QtRendering
                font.hintingPreference: Font.PreferNoHinting
                wrapMode: Text.Wrap
            }

            Repeater {
                model: root.showArrows ? ["↑", "↓"] : []
                delegate: Rectangle {
                    required property string modelData
                    implicitWidth: kLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: 6
                    color: Qt.alpha(Theme.text, 0.08)
                    Text {
                        id: kLbl
                        anchors.centerIn: parent
                        text: modelData
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        color: Theme.subtext
                        renderType: Text.QtRendering
                    }
                }
            }

            Text {
                visible: root.showArrows && root.showTab
                text: "or"
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                color: Theme.subtext
                renderType: Text.QtRendering
            }

            Rectangle {
                visible: root.showTab
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: tabLbl.implicitWidth + 12
                implicitHeight: 20
                radius: 6
                color: Qt.alpha(Theme.text, 0.08)
                Text {
                    id: tabLbl
                    anchors.centerIn: parent
                    text: "Tab"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    color: Theme.subtext
                    renderType: Text.QtRendering
                }
            }
        }
    }
}
