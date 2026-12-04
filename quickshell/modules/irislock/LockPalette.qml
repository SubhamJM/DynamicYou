pragma Singleton
import QtQuick
import Quickshell
import qs

Singleton {
    readonly property color base: Theme.m3.surface_container_lowest ?? Theme.bg
    readonly property color surface: "#0b0b0b"
    readonly property color raised: "#191919"
    readonly property color hover: "#292929"
    readonly property color ink: "#f5f5f5"
    readonly property color inkMuted: "#bdbdbd"
    readonly property color inkSubtle: Qt.alpha(inkMuted, 0.85)

    readonly property color sky: Theme.m3.primary ?? Theme.accent
    readonly property color lavender: Theme.tertiary
    readonly property color amber: Theme.m3.tertiary ?? Theme.secondary
    readonly property color coral: Theme.m3.error ?? Theme.error
    readonly property color mint: Theme.secondary

    readonly property color skyBg: Qt.tint(surface, Qt.alpha(sky, 0.14))
    readonly property color lavenderBg: Qt.tint(surface, Qt.alpha(lavender, 0.14))
    readonly property color amberBg: Qt.tint(surface, Qt.alpha(amber, 0.14))
    readonly property color coralBg: Qt.tint(surface, Qt.alpha(coral, 0.14))
    readonly property color mintBg: Qt.tint(surface, Qt.alpha(mint, 0.14))
}
