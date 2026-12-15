import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

TextField {
    id: field

    required property int page
    required property int lastPage
    required property color foreground
    required property color accent
    required property color onAccent
    required property color errorColor

    readonly property int maximum: lastPage > 0 ? lastPage : 2147483647
    readonly property bool validPage: /^[0-9]+$/.test(text)
        && Number(text) >= 1 && Number(text) <= maximum

    signal requested(int number)
    signal finished()

    implicitHeight: 32
    implicitWidth: Math.max(46, metrics.advanceWidth + 20)
    horizontalAlignment: TextInput.AlignHCenter
    verticalAlignment: TextInput.AlignVCenter
    font.family: "Google Sans Flex"
    font.pixelSize: 13
    font.weight: Font.Medium
    font.features: ({ "tnum": 1 })
    color: validPage ? foreground : errorColor
    selectionColor: accent
    selectedTextColor: onAccent
    hoverEnabled: true
    Accessible.name: "Jump to page"
    Accessible.description: lastPage > 0 ? "Page 1 through " + lastPage : "Enter a positive page number"
    inputMethodHints: Qt.ImhDigitsOnly
    validator: RegularExpressionValidator {
        regularExpression: /[0-9]{0,10}/
    }

    TextMetrics {
        id: metrics
        font: field.font
        text: String(field.lastPage || field.page)
    }

    background: Rectangle {
        color: field.activeFocus ? Qt.alpha(field.accent, 0.14)
            : Qt.alpha(field.foreground, field.hovered ? 0.13 : 0.075)
        radius: 9
        border.width: field.activeFocus ? 1 : 0
        border.color: field.validPage ? field.accent : field.errorColor
    }

    function resetNumber() {
        text = String(page)
    }

    function submit() {
        if (!validPage) {
            selectAll()
            return
        }
        const number = Number(text)
        resetNumber()
        finished()
        requested(number)
    }

    Component.onCompleted: resetNumber()
    onPageChanged: resetNumber()
    onActiveFocusChanged: {
        if (activeFocus)
            Qt.callLater(selectAll)
        else
            resetNumber()
    }

    Keys.onEscapePressed: event => {
        resetNumber()
        finished()
        event.accepted = true
    }

    Keys.onReturnPressed: event => {
        submit()
        event.accepted = true
    }

    Keys.onEnterPressed: event => {
        submit()
        event.accepted = true
    }
}
