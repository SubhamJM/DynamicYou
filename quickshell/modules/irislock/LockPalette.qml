pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs

Singleton {
    id: root

    // Typed color properties auto-coerce hex strings from Theme.m3 into valid QColor objects (.r/.g/.b).
    readonly property color _themePrimary: Theme.m3.primary ?? "#7aa2f7"
    readonly property color _themeSurfaceHi: Theme.m3.surface_container_highest ?? "#2a2d38"

    // Harmonizes a target M3 pastel hue gently toward the active theme accent
    // while keeping strong visual separation (no monochrome accent flooding).
    function role(hue: real, sat: real, light: real): color {
        const base = Qt.hsla(hue, sat, light, 1.0);
        return Qt.rgba(
            base.r * 0.88 + root._themePrimary.r * 0.12,
            base.g * 0.88 + root._themePrimary.g * 0.12,
            base.b * 0.88 + root._themePrimary.b * 0.12,
            1.0
        );
    }

    function containerFor(c: color): color {
        return Qt.rgba(
            root._themeSurfaceHi.r * 0.76 + c.r * 0.24,
            root._themeSurfaceHi.g * 0.76 + c.g * 0.24,
            root._themeSurfaceHi.b * 0.76 + c.b * 0.24,
            1.0
        );
    }

    // Core Ink & Surface Hierarchy
    readonly property color ink: Theme.m3.on_surface ?? "#f3f6f4"
    readonly property color inkMuted: Theme.m3.on_surface_variant ?? "#9aa3b2"
    readonly property color inkSubtle: Qt.alpha(inkMuted, 0.72)

    // Caelestia-style Balanced Multi-Color Pastel Semantic Roles
    readonly property color sky: role(0.56, 0.76, 0.74)          // Sapphire / Rain / CPU / Wi-Fi
    readonly property color lavender: role(0.73, 0.74, 0.78)     // Mauve / Notifs / Media / RAM / BT
    readonly property color amber: role(0.10, 0.82, 0.72)        // Peach-Gold / Sun / UV / Warmth
    readonly property color coral: role(0.97, 0.78, 0.74)        // Rose / GPU / Alerts / Power
    readonly property color mint: role(0.43, 0.62, 0.70)         // Calm Sage / Battery / Uptime

    readonly property color skyBg: containerFor(sky)
    readonly property color lavenderBg: containerFor(lavender)
    readonly property color amberBg: containerFor(amber)
    readonly property color coralBg: containerFor(coral)
    readonly property color mintBg: containerFor(mint)
}
