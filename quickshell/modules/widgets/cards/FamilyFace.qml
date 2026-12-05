import QtQuick
import Quickshell.Widgets
import qs
import ".."
import "../WidgetCatalog.js" as Catalog

Item {
    id: root
    required property string tileId
    property bool active: true
    property bool interactive: true
    readonly property var opts: WidgetStore.cardOptions(tileId)
    readonly property var families: Catalog.definitionFor(tileId)?.families ?? ({})
    readonly property string family: families[opts.family] ? String(opts.family) : "Iris"
    readonly property bool nihil: family === "Nihil"
    readonly property string face: {
        const choices = families[family] || [];
        return choices.includes(opts.face) ? opts.face : choices[0] || "";
    }
    readonly property bool small: opts.sizeMode === "1x1"
    readonly property bool large: opts.sizeMode === "2x2"
    readonly property color ink: opts.inkMode === "Dark" ? "#18191b" : opts.inkMode === "Light" ? "#f6f6f5" : Theme.text
    readonly property color muted: opts.inkMode && opts.inkMode !== "Theme" ? Qt.alpha(ink,0.76) : Theme.subtext
    readonly property color accent: nihil ? ink : Theme.accent
    readonly property string typeface: nihil ? "JetBrains Mono" : "Google Sans Flex"
    readonly property real inset: family === "Iris" && (face === "Prism" || tileId === "inirPlayer") ? 0 : WidgetStore.s(small ? 12 : 15)
    default property alias content: canvas.data
    Item {
        id: canvas
        anchors.fill: parent
        anchors.margins: root.inset
        clip: true
    }
}
