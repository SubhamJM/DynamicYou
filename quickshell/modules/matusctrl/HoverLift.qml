pragma ComponentBehavior: Bound
import QtQuick
import "../matusnip" as Matus

// Match the one-unit nudge of Matushell's sidebar quick toggles.
// Apply only to the painted face so the pointer target stays still.
Translate {
    required property bool hovered
    required property bool pressed
    property real distance: 1
    y: Matus.Theming.buttonLift && hovered && !pressed ? -distance : 0
    Behavior on y {
        enabled: Matus.Theming.buttonLift
        Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
    }
}
