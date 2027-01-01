pragma ComponentBehavior: Bound
import "../../components" as Ui
import "../music" as Music
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls

RowLayout {
    id: controls
    required property var audition
    spacing: 3
    Music.MusicIconButton {
        iconName: active ? "playlist_add_check" : "playlist_add"
        active: controls.audition.inList
        enabled: controls.audition.available
        hint: (active ? "Remove from comparison" : "Add to comparison")
            + (controls.audition.shortlist.length ? " · " + controls.audition.shortlist.length + " saved for this session" : "")
        onClicked: controls.audition.toggle()
    }
    Ui.MusicActionButton {
        text: "Preview"
        iconName: "desktop_windows"
        enabled: controls.audition.available
        Accessible.name: "Preview on desktop"
        onClicked: controls.audition.open(false)
        Controls.ToolTip.visible: isHovered && !controls.audition.showing
        Controls.ToolTip.delay: 450
        Controls.ToolTip.text: "Hold Space to peek · Use ← → to compare"
    }
}
