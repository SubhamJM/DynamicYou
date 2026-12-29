import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    Keys.onEscapePressed: (event) => {
        if (root.canNavigateBack) root.navigateBack();
        else root.collapseToIdle();
        event.accepted = true;
    }
    component Label: Text {
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    property var bindings: ({})
    property bool unavailable: false
    function refreshBindings(): void { debounce.restart() }
    Timer {
        id: debounce
        interval: 100
        onTriggered: if (reader.running) restart(); else reader.running = true
    }
    Process {
        id: reader
        running: true
        command: ["python3", "-B", Quickshell.shellPath("scripts/more_shortcuts.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.bindings = JSON.parse(text)
                    page.unavailable = false
                } catch (e) {
                    page.bindings = ({})
                    page.unavailable = true
                }
            }
        }
    }
    function openTool(route: string): void {
        const [mode, section] = route.split("/")
        if (mode === "calendar") root.openClockTab(section)
        else if (mode === "utility") root.openUtility(section, false)
        else if (mode === "overview") root.showWorkspaceOverview()
        else if (mode === "settings") root.openSettings("")
        else if (mode === "widgets") root.openMoreWidgets()
        else if (mode === "capture") {
            root.collapseToIdle()
            Quickshell.execDetached(["sh", "-c", 'sleep 0.35 && exec bash "$1" "$2"', "screenshot",
                (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/hypr/scripts/screenshot.sh", section])
        } else root.switchMode(mode, false)
    }
    component Section: ColumnLayout {
        id: group
        required property string title
        required property var entries
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: entries.length * 36 + 32
        spacing: 5
        Label {
            Layout.leftMargin: 10
            text: group.title
            color: Theme.accent
            font.pixelSize: 13
            font.weight: Font.Normal
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Theme.glassLow
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 0
                Repeater {
                    model: group.entries
                    delegate: Rectangle {
                        id: entry
                        required property var modelData
                        readonly property string route: modelData[1]
                        readonly property string keys: (page.bindings[modelData[3]] || page.bindings[route] || []).join("  /  ")
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        radius: 12
                        activeFocusOnTab: true
                        color: press.pressed ? Qt.alpha(Theme.accent, .22) : over.hovered || activeFocus ? Theme.glassHighest : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData[0] + (keys ? ", " + keys : "")
                        Accessible.onPressAction: page.openTool(route)
                        Keys.onReturnPressed: page.openTool(route)
                        Keys.onSpacePressed: page.openTool(route)
                        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                        TapHandler { id: press; onTapped: page.openTool(entry.route) }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10
                            Matus.MatusIcon {
                                text: entry.modelData[2]
                                font.pixelSize: 17
                                color: over.hovered || entry.activeFocus ? Theme.accent : Theme.subtext
                            }
                            Label { text: entry.modelData[0]; Layout.fillWidth: true }
                            Label {
                                visible: !!entry.keys
                                text: entry.keys
                                font.pixelSize: 11
                                color: Theme.subtext
                            }
                            Matus.MatusIcon {
                                visible: !entry.keys
                                text: "chevron_right"
                                font.pixelSize: 15
                                color: Theme.subtext
                            }
                        }
                    }
                }
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            spacing: 10
            IslandButton { iconName: "arrow_back"; Accessible.name: "Back"; onClicked: root.canNavigateBack ? root.navigateBack() : root.openUtility("", false, true) }
            Label { text: "More tools"; font.pixelSize: 19; Layout.fillWidth: true }
            Label { visible: page.unavailable; text: "Shortcuts unavailable"; color: Theme.subtext; font.pixelSize: 12 }
            IslandButton { iconName: "close"; Accessible.name: "Close"; onClicked: root.collapseToIdle() }
        }
        RowLayout {
            spacing: 12
            Section {
                title: "Workspace"
                entries: [
                    ["Focus profiles","profiles","workspaces"],
                    ["Developer dashboard","developer","terminal"],
                    ["Workspace overview","overview","view_carousel","workspaceOverview"],
                    ["App launcher","launcher","search","toggleNotchLauncher"],
                    ["Clipboard","clipboard","content_paste","toggleClipboardNotch"],
                    ["File shelf","shelf","shelves","toggleShelfNotch"],
                    ["Screenshot","capture/snip","screenshot_monitor","capture:snip"],
                    ["Scrolling screenshot","scrollShot","unfold_more","scrollingScreenshot"]
                ]
            }
            Section {
                title: "System"
                entries: [
                    ["Device hub","deviceHub","devices","toggleDeviceHub"],
                    ["Phone link","phone","phonelink"],
                    ["Power & battery","battery","battery_full","toggleBatteryNotch"],
                    ["Notifications","notifications","notifications","toggleNotificationsNotch"],
                    ["Live activities","activities","bolt"],
                    ["VPN","utility/vpn","vpn_lock"],
                    ["Keyboard shortcuts","cheatsheet","keyboard","toggleCheatsheetNotch"],
                    ["Shell settings","settings","tune","toggleSettings"]
                ]
            }
        }
        RowLayout {
            spacing: 12
            Section {
                title: "Desktop"
                entries: [
                    ["Live crop","liveCrop","crop_free","peekLiveCrop"],
                    ["Themes","theme","palette","toggleThemeNotch"],
                    ["Wallpapers","wallpaper","wallpaper","toggleWallpaperNotch"],
                    ["Lock screen","lockscreen","lock","toggleLockscreenNotch"],
                    ["Transitions","transition","animation","toggleTransitionNotch"],
                    ["Weather","calendar/today","partly_cloudy_day"],
                    ["Widgets","widgets","widgets","toggleWidgetSidebar"],
                    ["Pixiv","pixiv","imagesmode","togglePixivNotch"]
                ]
            }
            Section {
                title: "Clock & media"
                entries: [
                    ["Media player","music","music_note","toggleMusicInfoNotch"],
                    ["Sound mixer","mixer","tune"],
                    ["Ambient sounds","ambient","nature"],
                    ["Identify music","recognize","graphic_eq"],
                    ["Calendar","calendar/calendar","calendar_month","toggleCalendarNotch"],
                    ["Timer","calendar/timer","hourglass_top"],
                    ["Stopwatch","calendar/stopwatch","timer"],
                    ["World clock","calendar/world","public"]
                ]
            }
        }
    }
}
