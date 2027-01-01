pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../.."
import "../../modules/matusnip" as Matus
import "RulerMath.js" as Measure

PanelWindow {
    id: ruler
    signal dismissed()
    anchors { top: true; right: true; bottom: true; left: true }
    visible: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dynamic-you-ruler"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property var resolution: Measure.outputSize(monitor?.lastIpcObject, width, height, screen?.devicePixelRatio ?? 1)
    RulerSurface {
        anchors.fill: parent
        pixelWidth: ruler.resolution.w
        pixelHeight: ruler.resolution.h
        family: Matus.Theming.fontFamily
        paper: Theme.m3.surface_container ?? Theme.bg
        ink: Theme.text
        accent: Theme.accent
        accentInk: Theme.onAccent
        onDismissed: ruler.dismissed()
        onCopyRequested: value => Quickshell.clipboardText = value
    }
}
