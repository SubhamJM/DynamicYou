pragma Singleton
import QtQuick
import qs
import "../.."

QtObject {
    readonly property FontLoader geist: FontLoader { source: Qt.resolvedUrl("Geist.ttf") }
    readonly property string fontFamily: geist.status === FontLoader.Ready ? geist.name : "Google Sans Flex"
    readonly property string titleFontFamily: fontFamily
    readonly property color text: Theme.text
    readonly property real textBody: s(14)
    readonly property real textDisplay: s(56)
    readonly property int durationShort: 120
    readonly property int durationMedium: 260

    function s(value: real): real { return WidgetStore.s(value) }
    function clamp(value: real, low: real, high: real): real { return Math.min(high, Math.max(low, value)) }
}
