import QtQuick
import "."

// Material Symbols icon text element with variable-font axes.
// Override color, text, font.pixelSize, font.weight, Layout.* as needed.
// Use fill: 1 for filled icons (default 0 = outlined).
// matus-text-keep: icon primitive with FILL/GRAD/opsz axes — not body text, never migrate to MatusText.
Text {
    id: root

    property real fill: 0
    property int grad: Theming.fontIconGrad

    readonly property int snappedFill: root.fill >= 0.5 ? 1 : 0

    // Keep Material Symbols variable axes minimal (FILL only) and stay on NativeRendering:
    // multi-axis (FILL+GRAD+opsz+wght) + CurveRendering makes Qt 6.12's FreeType engine
    // create a separate 15 MB TTF mmap() per (size, axes) combo and leak hundreds of MB.
    renderType: Text.NativeRendering
    antialiasing: true
    smooth: true
    font.family: Theming.fontFamilyIcon
    font.hintingPreference: Font.PreferNoHinting
    font.variableAxes: root.snappedFill > 0 ? ({ "FILL": 1 }) : ({})
}
