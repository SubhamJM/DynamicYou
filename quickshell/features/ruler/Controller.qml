import QtQuick
import Quickshell
import Quickshell.Hyprland

Loader {
    id: rulerLoader
    required property bool blocked
    property var output: null
    signal beforeOpen()

    active: false
    onBlockedChanged: if (blocked) active = false
    onOutputChanged: if (!output) active = false
    sourceComponent: ScreenRuler {
        screen: rulerLoader.output
        onDismissed: rulerLoader.active = false
    }

    function toggle(): string {
        if (rulerLoader.active) {
            rulerLoader.active = false
            return "CLOSED"
        }
        if (rulerLoader.blocked) return "BUSY"
        beforeOpen()
        rulerLoader.output = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        if (!rulerLoader.output) return "NO DISPLAY"
        rulerLoader.active = true
        return "OPEN"
    }
}
