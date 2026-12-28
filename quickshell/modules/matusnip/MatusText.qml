pragma ComponentBehavior: Bound

import QtQuick
import "."

// Standardized styled text primitive for all UI labels across Matushell.
// Encapsulates Google Sans Flex variable font axes (wght/wdth), default colors,
// and auto-scaling font size tokens.
Text {
    id: root

    // --- Public API ---
    enum Weight {
        Light,
        Regular,
        Medium,
        DemiBold,
        Bold
    }

    property int weight: MatusText.Weight.Regular
    property alias size: root.font.pixelSize
    property alias features: root.font.features
    property var axes: null

    // Tracked outside the font group: a binding that reads font.* while writing
    // font.variableAxes depends on its own write (fontChanged) -> binding loop.
    property string family: Theming.fontFamily

    // --- Helper Functions ---
    function resolvedAxes() {
        return axes !== null ? axes : ({})
    }

    function resolvedWeight() {
        switch (weight) {
        case MatusText.Weight.Light:
            return Theming.fontWeightLight
        case MatusText.Weight.Regular:
            return Theming.fontWeightNormal
        case MatusText.Weight.Medium:
            return Theming.fontWeightMedium
        case MatusText.Weight.DemiBold:
            return Theming.fontWeightDemiBold
        case MatusText.Weight.Bold:
            return Theming.fontWeightBold
        default:
            return Theming.fontWeightNormal
        }
    }

    // --- Layout & Styling ---
    renderType: Text.NativeRendering
    antialiasing: true
    smooth: true
    verticalAlignment: Text.AlignVCenter
    font.family: root.family
    font.pixelSize: Theming.fontSizeSmall
    font.variableAxes: Theming.textAxes(resolvedAxes())
    font.letterSpacing: Theming.tracking
    font.weight: resolvedWeight()
    color: Theming.surfaceOn
    linkColor: Theming.primary
}
