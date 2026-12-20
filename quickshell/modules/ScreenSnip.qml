import QtQuick
import "./matusnip" as MatusSnip

Item {
    id: root

    property alias barGap: impl.barGap
    readonly property alias snipOpen: impl.snipOpen
    readonly property alias previewOpen: impl.previewOpen

    function open(filePath, outputName) {
        return impl.open(filePath, outputName)
    }

    MatusSnip.ScreenSnip {
        id: impl
    }
}
