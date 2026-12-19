pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../../"
import "../"
import "../matusnip" as Matus
import "WidgetCatalog.js" as Catalog

// Borderless Matushell + Zenith Desktop Right-Click Context Menu
PanelWindow {
    id: menuWindow

    required property var hostScreen
    property var notchRoot: null
    property real anchorX: 0
    property real anchorY: 0
    property real topInset: 46
    property var desktopIds: []

    signal menuDismissed()
    signal widgetConfigureRequested(string tileId)

    // Unified obsidian notch-matched palette
    readonly property color colSurface: Theme.surfaceHigh
    readonly property color colTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color colTrackBg: Qt.alpha(Theme.text, 0.045)
    readonly property color colLayerHover: Qt.alpha(Theme.text, 0.085)
    readonly property color colSelection: Qt.alpha(Theme.accent, 0.16)
    readonly property color colText: Theme.text
    readonly property color colTextMuted: Theme.subtext
    readonly property color colPrimary: Theme.accent
    readonly property color colOnPrimary: Theme.onAccent
    readonly property color colDanger: Theme.error
    readonly property color colDangerHover: Qt.alpha(Theme.error, 0.18)

    component WIcon: Text {
        property bool filled: false
        property int weightAxis: 480
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 16
        font.variableAxes: ({
            "FILL": filled ? 1 : 0,
            "GRAD": Theme.fontIconGrad,
            "opsz": 20,
            "wght": weightAxis
        })
        renderType: Text.CurveRendering
        font.hintingPreference: Font.PreferNoHinting
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: menuWindow.colText
    }

    component WLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: menuWindow.colText
    }

    // State
    property string activeWallpaperPath: ""
    property var carouselModel: []
    property string openSubmenuKind: "" // "" | "widgets"
    property real submenuAnchorY: 0
    readonly property int menuWidth: 286
    readonly property int submenuWidth: 258
    property real revealProgress: 0

    function applyWallpaper(path) {
        if (!path) return;
        const trans = (Theme.activeTransition && Theme.activeTransition.trim()) || "simple";
        Quickshell.execDetached([
            Quickshell.env("HOME") + "/.config/quickshell/scripts/apply_wallpaper.sh",
            path,
            trans
        ]);
        menuWindow.menuDismissed();
    }

    function switchSubmenu(kind, rowItem) {
        submenuCloseTimer.stop();
        menuWindow.openSubmenuKind = kind;
        if (rowItem) {
            const pt = rowItem.mapToItem(menuWindow.contentItem, 0, 0);
            menuWindow.submenuAnchorY = pt ? pt.y : menuCard.y;
        }
    }

    visible: true
    screen: hostScreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "quickshell:desktopMenu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Component.onCompleted: {
        wallpaperScanner.running = true;
        keyScope.forceActiveFocus();
        revealAnim.start();
    }

    NumberAnimation {
        id: revealAnim
        target: menuWindow
        property: "revealProgress"
        from: 0.0
        to: 1.0
        duration: 160
        easing.type: Easing.OutCubic
    }

    // Scan wallpapers (prefer active theme library, fallback to ~/Pictures/Wallpapers)
    Process {
        id: wallpaperScanner
        running: false
        command: ["python3", "-c", `
import hashlib, json, os, random

home = os.path.expanduser("~")
active_dir = os.path.join(home, ".config/active-theme")
lib = os.path.join(home, "Pictures/Wallpapers")

theme = ""
name_file = os.path.join(active_dir, "theme-name.txt")
if os.path.isfile(name_file):
    try:
        with open(name_file, "r", encoding="utf-8") as f:
            theme = f.read().strip()
    except OSError:
        pass

active_wall = ""
wall_file = os.path.join(active_dir, "current-wallpaper.txt")
if os.path.isfile(wall_file):
    try:
        with open(wall_file, "r", encoding="utf-8") as f:
            active_wall = f.readline().strip()
    except OSError:
        pass

exts = (".jpg", ".jpeg", ".png", ".webp", ".mp4", ".webm", ".mkv", ".mov", ".m4v")
video_exts = (".mp4", ".webm", ".mkv", ".mov", ".m4v")

def collect(folder):
    out = []
    if not os.path.isdir(folder):
        return out
    for root_dir, dirs, fnames in os.walk(folder):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for fn in fnames:
            if fn.lower().endswith(exts) and not fn.startswith("."):
                out.append(os.path.join(root_dir, fn))
    return out

files = []
if theme:
    for cand in (os.path.join(lib, theme), os.path.join(lib, theme.lower())):
        files = collect(cand)
        if files:
            break
if not files:
    files = collect(lib)

thumbs_dir = os.path.join(home, ".cache/lucid/wallpaper-thumbs/680x422")
thumbs_map = {}
if os.path.isdir(thumbs_dir):
    try:
        for t in os.listdir(thumbs_dir):
            if t.endswith(".jpg"):
                parts = t.rsplit("-", 1)
                if len(parts) == 2:
                    thumbs_map[parts[0]] = os.path.join(thumbs_dir, t)
    except OSError:
        pass

live_frames = os.path.join(home, ".cache/dynamic-you/live-frames")

def resolve_entry(path):
    is_vid = path.lower().endswith(video_exts)
    thumb = ""
    try:
        st = os.stat(path)
        thumb = thumbs_map.get(f"{st.st_ino}-{st.st_size}", "")
        if not thumb and is_vid:
            key = hashlib.sha256(f"{path}:{st.st_size}:{int(st.st_mtime)}".encode()).hexdigest()[:24]
            cand = os.path.join(live_frames, f"{key}.jpg")
            if os.path.isfile(cand):
                thumb = cand
    except OSError:
        pass
    if is_vid and not thumb:
        return None
    name = os.path.splitext(os.path.basename(path))[0]
    return {"name": name, "path": path, "thumb": thumb, "isVideo": is_vid}

entries = []
seen = set()
if active_wall and os.path.isfile(active_wall):
    item = resolve_entry(active_wall)
    if item:
        entries.append(item)
        seen.add(active_wall)

others = [f for f in set(files) if f not in seen and os.path.isfile(f)]
random.shuffle(others)
for f in others:
    item = resolve_entry(f)
    if item:
        entries.append(item)
        if len(entries) >= 10:
            break

print(json.dumps({"active": active_wall, "items": entries}))
`]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(this.text || "{}");
                    menuWindow.activeWallpaperPath = parsed.active || "";
                    menuWindow.carouselModel = Array.isArray(parsed.items) ? parsed.items : [];
                } catch (e) {
                    menuWindow.carouselModel = [];
                }
            }
        }
    }

    Timer {
        id: submenuCloseTimer
        interval: 260
        onTriggered: menuWindow.openSubmenuKind = ""
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: {
            if (menuWindow.openSubmenuKind !== "") {
                menuWindow.openSubmenuKind = "";
            } else {
                menuWindow.menuDismissed();
            }
        }

        // Outside click scrim
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: menuWindow.menuDismissed()
        }

        // Unified Borderless Floating Context Menu
        Rectangle {
            id: menuCard

            readonly property real pad: 8
            readonly property real pointerGap: 6
            readonly property bool fitsRight: (menuWindow.anchorX + pointerGap + width) <= (menuWindow.width - pad)
            readonly property bool fitsBelow: (menuWindow.anchorY + pointerGap + height) <= (menuWindow.height - pad)

            width: menuWindow.menuWidth
            height: Math.round(menuCol.implicitHeight + 28)
            x: Math.round(fitsRight
                ? Math.max(pad, menuWindow.anchorX + pointerGap)
                : Math.max(pad, Math.min(menuWindow.width - width - pad, menuWindow.anchorX - width - pointerGap)))
            y: Math.round(fitsBelow
                ? Math.max(menuWindow.topInset + 6, menuWindow.anchorY + pointerGap)
                : Math.max(menuWindow.topInset + 6, Math.min(menuWindow.height - height - pad, menuWindow.anchorY - height - pointerGap)))

            radius: 14
            color: menuWindow.colSurface
            opacity: menuWindow.revealProgress

            transform: Translate {
                y: (1.0 - menuWindow.revealProgress) * (menuCard.fitsBelow ? -8 : 8)
            }

            // Dedicated drop shadow background (never wraps Text in FBO)
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: menuWindow.colSurface
                z: -1
                layer.enabled: menuCard.opacity > 0.05 && width > 1 && height > 1
                layer.smooth: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.55)
                    shadowBlur: 0.72
                    shadowVerticalOffset: 6
                    autoPaddingEnabled: true
                }
            }

            // Swallow clicks inside the menu surface
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            ColumnLayout {
                id: menuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 9

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7

                    WIcon {
                        text: "desktop_windows"
                        color: menuWindow.colTextMuted
                    }

                    WLabel {
                        text: "Desktop"
                        font.pixelSize: 14
                        weightAxis: 500
                    }
                }

                // --- 1. Flush Borderless Wallpaper Carousel Strip (zero outer nested box) ---
                Item {
                    id: carousel
                    Layout.fillWidth: true
                    Layout.preferredHeight: 86

                    readonly property int focusedIndex: listView.currentIndex
                    readonly property real largeRatio: 0.52
                    readonly property real mediumRatio: 0.32
                    readonly property real smallRatio: 0.12

                    function widthForOffset(offset) {
                        if (offset === 0) return width * largeRatio;
                        if (Math.abs(offset) === 1) return width * mediumRatio;
                        return width * smallRatio;
                    }

                    Row {
                        visible: menuWindow.carouselModel.length === 0
                        anchors.centerIn: parent
                        spacing: 6
                        WIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "wallpaper"
                            font.pixelSize: 17
                            color: menuWindow.colTextMuted
                        }
                        WLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Loading wallpapers…"
                            color: menuWindow.colTextMuted
                            font.pixelSize: 12
                            weightAxis: 420
                        }
                    }

                    ListView {
                        id: listView
                        anchors.fill: parent
                        orientation: ListView.Horizontal
                        spacing: 6
                        clip: true
                        interactive: true
                        snapMode: ListView.SnapOneItem
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        preferredHighlightBegin: 0
                        preferredHighlightEnd: 0
                        highlightMoveDuration: 220
                        model: menuWindow.carouselModel

                        WheelHandler {
                            id: wheelHandler
                            target: listView
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            property bool coolingDown: false
                            onWheel: (event) => {
                                if (coolingDown) return;
                                coolingDown = true;
                                wheelCooldown.restart();
                                if (event.angleDelta.y < 0 || event.angleDelta.x > 0)
                                    listView.incrementCurrentIndex();
                                else
                                    listView.decrementCurrentIndex();
                            }
                        }

                        Timer {
                            id: wheelCooldown
                            interval: 80
                            onTriggered: wheelHandler.coolingDown = false
                        }

                        delegate: Item {
                            id: sliceRoot
                            required property var modelData
                            required property int index

                            readonly property int offsetFromCurrent: index - carousel.focusedIndex
                            readonly property bool isActiveWall: menuWindow.activeWallpaperPath !== ""
                                && modelData.path === menuWindow.activeWallpaperPath
                            readonly property string imgUrl: "file://" + (modelData.thumb && modelData.thumb.length > 0 ? modelData.thumb : modelData.path)

                            width: Math.round(carousel.widthForOffset(offsetFromCurrent))
                            height: listView.height

                            Behavior on width {
                                NumberAnimation {
                                    duration: 200
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: [0.2, 0.0, 0.0, 1.0, 1, 1]
                                }
                            }

                            // Mask ONLY the image texture cleanly
                            Item {
                                id: sliceClip
                                anchors.fill: parent

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 14
                                    color: menuWindow.colTileBg
                                }

                                Image {
                                    anchors.fill: parent
                                    source: sliceRoot.imgUrl
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                    sourceSize.width: Math.round(carousel.width * carousel.largeRatio * WidgetStore.qtScale)
                                    sourceSize.height: Math.round(listView.height * WidgetStore.qtScale)
                                }

                                layer.enabled: width > 1 && height > 1
                                layer.smooth: true
                                layer.textureSize: Qt.size(
                                    Math.max(1, Math.round(width * WidgetStore.qtScale)),
                                    Math.max(1, Math.round(height * WidgetStore.qtScale))
                                )
                                layer.effect: OpacityMask {
                                    maskSource: Rectangle {
                                        width: sliceClip.width
                                        height: sliceClip.height
                                        radius: 14
                                    }
                                }
                            }

                            // Hover feedback over the preview
                            Rectangle {
                                anchors.fill: parent
                                radius: 14
                                color: sliceMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.06) : "transparent"
                            }

                            // Top-right check badge matching WallpaperSelector
                            Rectangle {
                                visible: sliceRoot.isActiveWall
                                anchors { top: parent.top; right: parent.right; margins: 7 }
                                width: 22
                                height: 22
                                radius: 11
                                color: menuWindow.colPrimary

                                WIcon {
                                    anchors.centerIn: parent
                                    text: "check"
                                    font.pixelSize: 13
                                    filled: true
                                    color: menuWindow.colOnPrimary
                                }
                            }

                            Rectangle {
                                visible: !!sliceRoot.modelData.isVideo
                                anchors { bottom: parent.bottom; right: parent.right; margins: 6 }
                                width: 20
                                height: 20
                                radius: 10
                                color: Qt.rgba(0, 0, 0, 0.65)
                                WIcon {
                                    anchors.centerIn: parent
                                    text: "play_arrow"
                                    font.pixelSize: 13
                                    filled: true
                                    color: "#ffffff"
                                }
                            }

                            MouseArea {
                                id: sliceMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    listView.currentIndex = sliceRoot.index;
                                    menuWindow.applyWallpaper(sliceRoot.modelData.path);
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    MenuActionRow {
                        icon: "dashboard_customize"
                        label: "Widget gallery"
                        featured: true
                        onHoveredRowChanged: (isHov) => { if (isHov) submenuCloseTimer.restart(); }
                        onTriggered: {
                            menuWindow.menuDismissed();
                            WidgetStore.openSidebar();
                        }
                    }

                    MenuActionRow {
                        id: widgetsRow
                        icon: "widgets"
                        label: "Desktop widgets"
                        valueText: menuWindow.desktopIds.length > 0 ? (menuWindow.desktopIds.length + " pinned") : ""
                        hasSubmenu: true
                        submenuActive: menuWindow.openSubmenuKind === "widgets"
                        onHoveredRowChanged: (isHov, item) => {
                            if (isHov) menuWindow.switchSubmenu("widgets", item);
                            else submenuCloseTimer.restart();
                        }
                        onTriggered: {
                            menuWindow.switchSubmenu("widgets", widgetsRow);
                        }
                    }

                    MenuSeparator {}

                    MenuActionRow {
                        icon: "settings"
                        label: "Settings"
                        onHoveredRowChanged: (isHov) => { if (isHov) submenuCloseTimer.restart(); }
                        onTriggered: {
                            menuWindow.menuDismissed();
                            if (menuWindow.notchRoot && typeof menuWindow.notchRoot.openSettings === "function")
                                menuWindow.notchRoot.openSettings("");
                        }
                    }
                }
            }
        }

        // --- Floating Widgets Submenu ---
        Loader {
            id: submenuLoader
            active: menuWindow.openSubmenuKind === "widgets"
            width: menuWindow.submenuWidth
            sourceComponent: widgetsSubmenuComp

            x: Math.round((menuCard.x + menuCard.width + 8 + menuWindow.submenuWidth > menuWindow.width - 8)
                ? (menuCard.x - menuWindow.submenuWidth - 8)
                : (menuCard.x + menuCard.width + 8))
            y: Math.round(Math.min(
                Math.max(menuWindow.submenuAnchorY, menuWindow.topInset + 6),
                Math.max(menuWindow.topInset + 6, menuWindow.height - (item ? item.implicitHeight : 220) - 8)
            ))

            opacity: active ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 120 } }

            HoverHandler {
                onHoveredChanged: {
                    if (hovered) submenuCloseTimer.stop();
                    else submenuCloseTimer.restart();
                }
            }
        }
    }

    // --- Submenu: Widgets Quick Toggles & Working Edit (Tune) Button ---
    Component {
        id: widgetsSubmenuComp

        Rectangle {
            width: menuWindow.submenuWidth
            implicitHeight: wSubLayout.implicitHeight + 28
            radius: 14
            color: menuWindow.colSurface

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: menuWindow.colSurface
                z: -1
                layer.enabled: width > 1 && height > 1
                layer.smooth: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.55)
                    shadowBlur: 0.72
                    shadowVerticalOffset: 6
                    autoPaddingEnabled: true
                }
            }

            // Swallow clicks so scrim does not dismiss before row actions run
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            readonly property var quickIds: {
                const base = ["inirVitals", "inirLyrics", "inirPlayer", "time", "weather", "resources", "music", "end4Media", "nothingPlayer", "nothingBuds", "bgVisualiser"];
                const out = [];
                const seen = {};
                const pinned = menuWindow.desktopIds || [];
                for (let i = 0; i < pinned.length; i++) {
                    const id = String(pinned[i]);
                    if (!seen[id]) { seen[id] = true; out.push(id); }
                }
                for (let i = 0; i < base.length && out.length < 9; i++) {
                    if (!seen[base[i]]) { seen[base[i]] = true; out.push(base[i]); }
                }
                return out;
            }

            ColumnLayout {
                id: wSubLayout
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 3

                SubmenuToggleRow {
                    icon: "grid_4x4"
                    label: "Snap to grid"
                    checked: WidgetStore.gridSnapEnabled
                    onToggled: WidgetStore.toggleGridSnap()
                }

                SubmenuActionRow {
                    visible: menuWindow.desktopIds.length > 0
                    icon: "layers_clear"
                    label: "Return all widgets"
                    danger: true
                    onTriggered: {
                        menuWindow.menuDismissed();
                        WidgetStore.returnAllToSidebar();
                    }
                }

                MenuSeparator {}

                Repeater {
                    model: parent.parent.quickIds

                    delegate: Rectangle {
                        id: qwRow
                        required property string modelData
                        readonly property var wDef: Catalog.definitionFor(modelData)
                        readonly property bool pinned: WidgetStore.isPinned(modelData)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 13
                        clip: true
                        color: qwMa.containsMouse ? menuWindow.colLayerHover : "transparent"

                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                        Matus.MatusRipple {
                            id: qwRipple
                            anchors.fill: parent
                            cornerRadius: parent.radius
                            rippleColor: menuWindow.colPrimary
                        }

                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                            spacing: 8
                            z: 2

                            // Main clickable row region (toggle pin) excludes Tune button on the right
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 9

                                    WIcon {
                                        text: qwRow.wDef ? qwRow.wDef.icon : "widgets"
                                        font.pixelSize: 17
                                        filled: qwRow.pinned
                                        color: qwRow.pinned ? menuWindow.colPrimary : menuWindow.colTextMuted
                                    }

                                    WLabel {
                                        Layout.fillWidth: true
                                        text: qwRow.wDef ? qwRow.wDef.name : qwRow.modelData
                                        color: menuWindow.colText
                                        font.pixelSize: 13
                                        weightAxis: qwRow.pinned ? 460 : 420
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: qwMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => qwRipple.triggerRipple(mouse.x + 10, mouse.y)
                                    onClicked: WidgetStore.togglePin(qwRow.modelData, menuWindow.hostScreen ? String(menuWindow.hostScreen.name) : "")
                                }
                            }

                            // Dedicated Edit / Options Button (no overlapping MouseArea!)
                            Rectangle {
                                visible: qwRow.pinned
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 13
                                color: tuneMa.containsMouse ? menuWindow.colSelection : Qt.alpha(Theme.text, 0.06)

                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                                WIcon {
                                    anchors.centerIn: parent
                                    text: "tune"
                                    font.pixelSize: 14
                                    filled: tuneMa.containsMouse
                                    color: tuneMa.containsMouse ? menuWindow.colPrimary : menuWindow.colTextMuted
                                }

                                MouseArea {
                                    id: tuneMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: menuWindow.widgetConfigureRequested(qwRow.modelData)
                                }
                            }

                            MenuMiniSwitch {
                                checked: qwRow.pinned

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: WidgetStore.togglePin(qwRow.modelData, menuWindow.hostScreen ? String(menuWindow.hostScreen.name) : "")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component MenuSeparator: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        Layout.preferredHeight: 1
        color: Qt.alpha(Theme.text, 0.06)
    }

    component MenuMiniSwitch: Rectangle {
        property bool checked: false
        Layout.preferredWidth: 30
        Layout.preferredHeight: 17
        radius: 8.5
        color: checked ? menuWindow.colPrimary : Qt.alpha(Theme.text, 0.20)
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Rectangle {
            width: 11
            height: 11
            radius: 5.5
            anchors.verticalCenter: parent.verticalCenter
            x: checked ? (parent.width - width - 3) : 3
            color: checked ? menuWindow.colOnPrimary : "#ffffff"
            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }
    }

    component SubmenuToggleRow: Rectangle {
        property string icon: ""
        property string label: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        Layout.preferredHeight: 32
        radius: 13
        clip: true
        color: tMa.containsMouse ? menuWindow.colLayerHover : "transparent"

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Matus.MatusRipple {
            id: toggleRowRipple
            anchors.fill: parent
            cornerRadius: parent.radius
            rippleColor: menuWindow.colPrimary
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
            spacing: 9
            z: 2
            WIcon {
                text: icon
                font.pixelSize: 17
                filled: checked
                color: checked ? menuWindow.colPrimary : menuWindow.colTextMuted
            }
            WLabel {
                Layout.fillWidth: true
                text: label
                color: menuWindow.colText
                font.pixelSize: 13
                weightAxis: 430
            }
            MenuMiniSwitch { checked: parent.parent.checked }
        }

        MouseArea {
            id: tMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => toggleRowRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: parent.toggled()
        }
    }

    component SubmenuActionRow: Rectangle {
        property string icon: ""
        property string label: ""
        property bool danger: false
        signal triggered()

        Layout.fillWidth: true
        Layout.preferredHeight: visible ? 36 : 0
        radius: 13
        clip: true
        color: aMa.containsMouse
            ? (danger ? menuWindow.colDangerHover : menuWindow.colLayerHover)
            : "transparent"

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Matus.MatusRipple {
            id: actRowRipple
            anchors.fill: parent
            cornerRadius: parent.radius
            rippleColor: danger ? menuWindow.colDanger : menuWindow.colPrimary
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            spacing: 9
            z: 2
            WIcon {
                text: icon
                font.pixelSize: 17
                color: danger ? menuWindow.colDanger : menuWindow.colTextMuted
            }
            WLabel {
                Layout.fillWidth: true
                text: label
                color: danger ? menuWindow.colDanger : menuWindow.colText
                font.pixelSize: 13
                weightAxis: 440
            }
        }

        MouseArea {
            id: aMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => actRowRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: parent.triggered()
        }
    }

    // Borderless Matushell Context Menu Row
    component MenuActionRow: Rectangle {
        id: rowItem
        property string icon: ""
        property string label: ""
        property string valueText: ""
        property bool hasSubmenu: false
        property bool submenuActive: false
        property bool featured: false
        signal triggered()
        signal hoveredRowChanged(bool hovered, var rowItem)

        readonly property bool isLit: rowMouse.containsMouse || rowHover.hovered || submenuActive

        Layout.fillWidth: true
        Layout.preferredHeight: 32
        radius: 8
        clip: true
        color: submenuActive || (featured && isLit)
            ? menuWindow.colSelection
            : isLit ? menuWindow.colLayerHover : featured ? Qt.alpha(menuWindow.colPrimary, 0.12) : "transparent"

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Matus.MatusRipple {
            id: rowRipple
            anchors.fill: parent
            cornerRadius: parent.radius
            rippleColor: menuWindow.colPrimary
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 11; rightMargin: 10 }
            spacing: 10
            z: 2

            WIcon {
                text: rowItem.icon
                font.pixelSize: 18
                filled: rowItem.isLit
                color: rowItem.isLit || rowItem.featured ? menuWindow.colPrimary : menuWindow.colTextMuted
            }

            WLabel {
                Layout.fillWidth: true
                text: rowItem.label
                color: menuWindow.colText
                font.pixelSize: 13
                weightAxis: rowItem.isLit ? 470 : 420
                elide: Text.ElideRight
            }

            WLabel {
                visible: rowItem.valueText !== ""
                text: rowItem.valueText
                color: menuWindow.colTextMuted
                font.pixelSize: 12
                weightAxis: 430
                tabular: true
            }

            WIcon {
                visible: rowItem.hasSubmenu
                text: "chevron_right"
                font.pixelSize: 17
                color: rowItem.isLit || rowItem.featured ? menuWindow.colPrimary : menuWindow.colTextMuted
            }
        }

        HoverHandler {
            id: rowHover
            onHoveredChanged: rowItem.hoveredRowChanged(hovered, rowItem)
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => rowRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: rowItem.triggered()
        }
    }
}
