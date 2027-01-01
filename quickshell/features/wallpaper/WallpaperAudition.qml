pragma ComponentBehavior: Bound
import "../../surfaces" as Surface
import "../../modules" as Shared
import QtQuick
import Quickshell
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/common/widgets" as ShellWidgets

// The gallery stays mounted at its original size underneath this view.
// No workspace dispatch, wallpaper write or renderer handoff is needed.
Item {
    id: stage
    required property var candidate
    required property var dock
    required property var dash
    required property var clocks
    required property bool recording
    required property bool locked
    required property real topGap
    required property bool attached
    required property color surface
    anchors.fill: parent
    z: 150
    property var shortlist: []
    property string currentKey: ""
    property bool held: false
    property Item returnFocus: null
    readonly property bool available: !locked && !!candidate?.source
    readonly property bool showing: available && currentKey !== ""
    readonly property bool inList: available && shortlist.some(c => c.key === candidate.key)
    readonly property var choices: available
        ? [candidate].concat(shortlist.filter(c => c.key !== candidate.key)) : []
    readonly property int index: choices.findIndex(c => c.key === currentKey)
    readonly property var current: index >= 0 ? choices[index] : null
    signal openRequested(var entry)

    function choose(): void {
        const entry = current
        const changed = entry && entry.key !== candidate?.key
        close()
        if (changed) openRequested(entry)
    }

    function toggle(): void {
        if (!available) return
        shortlist = inList ? shortlist.filter(c => c.key !== candidate.key)
                           : shortlist.concat([candidate])
    }
    function open(hold: bool): void {
        if (showing || !available) return
        returnFocus = Window.activeFocusItem
        held = hold
        currentKey = candidate.key
        forceActiveFocus()
    }
    function close(): void {
        const previous = returnFocus
        const restore = activeFocus && previous?.visible && previous.enabled && !locked
        returnFocus = null
        held = false
        currentKey = ""
        if (restore) previous.forceActiveFocus()
        else focus = false
    }
    function step(delta: int): void {
        if (choices.length > 1)
            currentKey = choices[(index + choices.length + delta) % choices.length].key
    }
    onLockedChanged: if (locked) { close(); shortlist = [] }
    onAvailableChanged: if (!available && currentKey) close()
    onActiveFocusChanged: if (!activeFocus && currentKey) close()
    onCandidateChanged: {
        if (currentKey && !choices.some(c => c.key === currentKey)) close()
        if (candidate && inList)
            shortlist = shortlist.map(c => c.key === candidate.key ? candidate : c)
    }
    Shortcut {
        sequence: "Space"
        autoRepeat: false
        enabled: stage.available && !stage.showing
        onActivated: stage.open(true)
    }
    Keys.onPressed: event => {
        event.accepted = true
        if (event.isAutoRepeat) return
        if (event.key === Qt.Key_Left) step(-1)
        else if (event.key === Qt.Key_Right) step(1)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) choose()
        else if (event.key === Qt.Key_Delete && current) {
            const removed = current.key
            if (removed !== candidate.key) step(1)
            shortlist = shortlist.filter(c => c.key !== removed)
        }
        else if (event.key === Qt.Key_Escape || (event.key === Qt.Key_Space && !held)) close()
    }
    Keys.onReleased: event => {
        event.accepted = true
        if (event.key === Qt.Key_Space && held && !event.isAutoRepeat) close()
    }

    Loader {
        anchors.fill: parent
        active: stage.showing
        sourceComponent: Item {
            id: scene
            readonly property bool ready: sample.status === Image.Ready || original.status === Image.Ready
            readonly property bool failed: sample.status === Image.Error && !original.busy && original.status !== Image.Ready
            readonly property Image photo: original.status === Image.Ready ? original : sample
            readonly property int dockHeight: dockPreview.visible ? dockPreview.height + stage.dock.bottomGap : 0
            Rectangle {
                anchors.fill: parent
                color: stage.surface
                visible: scene.ready
            }
            Image {
                id: sample
                anchors.fill: parent
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                // Match the gallery decode size to reuse the same Qt cache entry.
                source: stage.current?.source ?? ""
                sourceSize: stage.current?.key.startsWith("pixiv/") ? Qt.size(1700, -1) : Qt.size(1600, 1200)
            }
            // Match Wallhaven's thumbnail immediately, then refine from the
            // original while the user stays on that particular image.
            Timer {
                id: refine
                interval: 180
                onTriggered: original.source = stage.current?.detail ?? ""
            }
            Image {
                id: original
                anchors.fill: parent
                asynchronous: true
                autoTransform: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                readonly property bool busy: refine.running || status === Image.Loading
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                function updateDetail(): void {
                    refine.stop()
                    source = ""
                    if (stage.current?.detail) refine.restart()
                }
                Component.onCompleted: updateDetail()
                Connections {
                    target: stage
                    function onCurrentChanged() { original.updateDetail() }
                }
            }

            // Reuse the configurable resting row and the dock's live Papirus
            // catalog. These are display-only and cannot launch or focus apps.
            Rectangle {
                id: island
                visible: scene.ready
                enabled: false
                anchors.horizontalCenter: parent.horizontalCenter
                y: stage.topGap
                width: Math.max(180, Math.ceil(glances.implicitWidth / 2) * 2 + 32)
                height: NotchConfig.modeDimensions.idle.height
                radius: NotchConfig.modeDimensions.idle.radius
                topLeftRadius: stage.attached ? 0 : radius
                topRightRadius: topLeftRadius
                color: stage.attached ? "transparent" : Prefs.barGlassEnabled ? Qt.alpha(stage.surface, 0.62) : stage.surface
                ShellWidgets.Notch {
                    anchors.centerIn: parent
                    width: island.width + 2 * shoulderWidth
                    height: island.height
                    visible: stage.attached
                    shoulderWidth: Math.max(20, Math.round(island.radius * 1.15))
                    topRadius: 12
                    bottomRadius: island.radius
                    fillColor: Prefs.barGlassEnabled ? Qt.alpha(stage.surface, 0.62) : stage.surface
                    disableBehaviors: true
                }
                Shared.IslandIdleGlances {
                    id: glances
                    anchors.centerIn: parent
                    clockDate: new Date()
                    clocks: stage.clocks
                    isScreenRecording: stage.recording
                    activeNetType: stage.dash.activeNetType
                    activeNetName: stage.dash.activeNetName
                    activeNetSignal: stage.dash.activeNetSignal
                    Timer { running: true; repeat: true; interval: 1000; onTriggered: glances.clockDate = new Date() }
                }
            }
            Rectangle {
                id: dockPreview
                readonly property var model: stage.dock
                visible: scene.ready && Prefs.dockEnabled && model.apps.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: model.bottomGap
                width: icons.width + 16
                height: model.iconSize + 22
                radius: Math.min(Prefs.dockRadius, height / 2)
                color: Prefs.dockGlassEnabled ? "transparent" : Matus.Theming.surface
                Loader {
                    anchors.fill: parent
                    active: Prefs.dockGlassEnabled && dockPreview.visible
                    sourceComponent: Surface.DockLiquidGlass {
                        radius: dockPreview.radius
                        screenX: dockPreview.x
                        screenY: dockPreview.y
                        screenWidth: scene.width
                        screenHeight: scene.height
                        backdrop: scene.photo
                        tint: stage.surface
                        readable: true
                    }
                }
                Row {
                    id: icons
                    anchors.centerIn: parent
                    Repeater {
                        model: dockPreview.model.apps
                        delegate: Item {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property var catalog: stage.dock
                            readonly property bool current: modelData.windows.some(w => w?.activated)
                            readonly property int gap: catalog.divided && index === catalog.pinCount ? 9 : 0
                            width: catalog.step + gap
                            height: dockPreview.height
                            Rectangle {
                                visible: tile.gap > 0
                                x: 4
                                anchors.verticalCenter: parent.verticalCenter
                                width: 1; height: 22
                                color: Matus.Theming.outlineVariant
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: tile.gap / 2
                                anchors.verticalCenterOffset: -2
                                width: tile.catalog.iconSize
                                height: width
                                radius: Math.max(6, Math.min(Prefs.dockRadius - 8, width * 0.3))
                                color: Prefs.dockIconTiles ? Qt.alpha(Matus.Theming.surfaceOn, 0.08) : "transparent"
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: tile.catalog.iconInset
                                    source: tile.catalog.iconFor(tile.modelData.id, tile.modelData.entry)
                                    sourceSize: Qt.size(96, 96)
                                    fillMode: Image.PreserveAspectFit
                                }
                            }
                            Rectangle {
                                visible: Prefs.dockShowIndicators && tile.modelData.windows.length > 0
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: tile.gap / 2
                                y: parent.height - 9
                                width: tile.current ? 14 : 4
                                height: 4; radius: 2
                                color: tile.current ? Matus.Theming.primary : Matus.Theming.surfaceVariantOn
                            }
                        }
                    }
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: scene.dockHeight + 16
                z: 1
                width: hint.implicitWidth + 28
                height: 32
                radius: 16
                color: stage.surface
                visible: !scene.ready || stage.choices.length > 1 || !stage.held
                Text {
                    id: hint
                    anchors.centerIn: parent
                    text: !scene.ready ? (scene.failed ? "Preview unavailable · Esc to return" : "Loading preview…")
                        : (stage.choices.length > 1 ? "←   " + (stage.index + 1) + " / " + stage.choices.length + "   →     " : "")
                        + (stage.index > 0 ? "Enter to open in " + (stage.current.key.startsWith("pixiv/") ? "Pixiv" : "Wallhaven")
                            : stage.held ? "Release Space to return" : "Click to return")
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    color: Theme.text
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: stage.choose()
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: stage.close()
                onWheel: wheel => {
                    const d = wheel.angleDelta.y || wheel.angleDelta.x
                    if (d && !wheelPause.running) {
                        stage.step(d > 0 ? -1 : 1)
                        wheelPause.start()
                    }
                }
                Timer { id: wheelPause; interval: 160 }
            }
        }
    }
}
