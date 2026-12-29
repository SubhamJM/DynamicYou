import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../../"
import qs.services
import "../"
import "../irislock" as Sky
import "WidgetCatalog.js" as Catalog
import "WidgetState.js" as State
import "WidgetDesktopLayout.js" as DesktopLayout

Variants {
    id: hosts

    property var notchRoot: null
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property var modelData
        readonly property var notchRoot: hosts.notchRoot
        readonly property string screenKey: String(modelData.name || "")
        readonly property real topInset: 46

        readonly property var screenNames: {
            const out = [];
            for (let i = 0; i < Quickshell.screens.length; i++) {
                out.push(String(Quickshell.screens[i].name || ""));
            }
            return out;
        }

        readonly property var desktopIds: {
            const _cards = WidgetStore.cards;
            return _cards ? WidgetStore.desktopIdsForScreen(win.screenKey, win.screenNames) : [];
        }
        readonly property bool visualiserPinned: win.desktopIds.indexOf("bgVisualiser") !== -1
        readonly property var cardDesktopIds: win.desktopIds.filter(id => id !== "bgVisualiser")

        readonly property bool ownsExternalGhost: WidgetDragSession.presentationActive
            && WidgetDragSession.screenName === win.screenKey
            && WidgetDragSession.presentationGhostRect.valid

        property string draggingTileId: ""
        property var dragPreviewPositions: ({})
        property var highlightRect: null
        property var dragGuides: [null, null]

        property string menuTileId: ""
        readonly property int currentWorkspaceId: HyprlandData.activeWorkspace?.id ?? -1
        onCurrentWorkspaceIdChanged: {
            win.menuTileId = "";
            win.desktopMenuOpen = false;
        }
        property real menuX: 0
        property real menuY: 0
        property bool desktopMenuOpen: false
        property real desktopMenuX: 0
        property real desktopMenuY: 0

        function slotItemFor(index) {
            return slotRepeater.itemAt(index);
        }

        function currentCardRects() {
            const list = [];
            win.cardDesktopIds.forEach(id => {
                const c = WidgetStore.card(id);
                const sz = WidgetStore.cardSize(id);
                if (!c) return;
                const pt = State.screenPoint(c.desktop.xNorm, c.desktop.yNorm, win.width, win.height, sz.width, sz.height);
                list.push({
                    id: id,
                    x: pt.x,
                    y: Math.max(win.topInset, pt.y),
                    width: sz.width,
                    height: sz.height
                });
            });
            return list;
        }

        readonly property var externalPlan: {
            if (!win.ownsExternalGhost || win.width <= 0 || win.height <= 0) return null;
            const g = WidgetDragSession.presentationGhostRect;
            return desktopCanvas.planDesktopDrop(WidgetDragSession.tileId, g.x, g.y, g.width, g.height);
        }
        readonly property var externalRects: externalPlan?.rects ?? []
        readonly property var snapGuides: win.ownsExternalGhost ? externalPlan?.guides : win.dragGuides

        readonly property bool desktopRightClickEnabled: (typeof Prefs === "undefined") || Prefs.desktopMenu !== false
        readonly property bool isFullscreen: !!(win.notchRoot && win.notchRoot.isWindowFullscreen)
        readonly property bool workspaceHasWindow: (typeof HyprlandData !== "undefined" && HyprlandData.windowListLoaded)
            ? HyprlandData.monitorHasWindow(win.screenKey)
            : false
        readonly property bool showAtmosphere: Prefs.desktopWeather && !isFullscreen && !workspaceHasWindow
            && !WidgetStore.desktopKeyboardFocus && win.menuTileId === "" && !win.desktopMenuOpen
            && WeatherSource.report !== null
        readonly property bool hostActive: !isFullscreen
            && (!workspaceHasWindow || WidgetStore.sidebarOpen || win.menuTileId !== "" || win.desktopMenuOpen)
        readonly property bool shouldPollTelemetry: visible && !win.isFullscreen && hostActive && win.desktopIds.length > 0

        onShouldPollTelemetryChanged: {
            WidgetTelemetry.hold("desktop:" + win.screenKey, win.shouldPollTelemetry);
        }
        Component.onCompleted: {
            WidgetTelemetry.hold("desktop:" + win.screenKey, win.shouldPollTelemetry);
        }
        Component.onDestruction: {
            WidgetTelemetry.hold("desktop:" + win.screenKey, false);
        }
        onIsFullscreenChanged: {
            if (isFullscreen) {
                win.menuTileId = "";
                win.desktopMenuOpen = false;
            }
        }

        // Keep the layer surface mapped across fullscreen toggles; hide canvas and empty mask instead.
        visible: showAtmosphere || desktopRightClickEnabled || win.desktopIds.length > 0 || win.ownsExternalGhost || win.desktopMenuOpen || win.menuTileId !== ""
        screen: modelData
        WlrLayershell.layer: (win.menuTileId !== "" || WidgetStore.desktopKeyboardFocus) ? WlrLayer.Top : WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell-desktop-widgets"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: (win.menuTileId !== "" || WidgetStore.desktopKeyboardFocus) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Static per-catalog-index mask regions + desktop backdrop + context menu regions
        mask: Region {
            Region { item: !win.isFullscreen && win.desktopRightClickEnabled ? desktopBackdrop : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 0 ? win.slotItemFor(0) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 1 ? win.slotItemFor(1) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 2 ? win.slotItemFor(2) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 3 ? win.slotItemFor(3) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 4 ? win.slotItemFor(4) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 5 ? win.slotItemFor(5) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 6 ? win.slotItemFor(6) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 7 ? win.slotItemFor(7) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 8 ? win.slotItemFor(8) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 9 ? win.slotItemFor(9) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 10 ? win.slotItemFor(10) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 11 ? win.slotItemFor(11) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 12 ? win.slotItemFor(12) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 13 ? win.slotItemFor(13) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 14 ? win.slotItemFor(14) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 15 ? win.slotItemFor(15) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 16 ? win.slotItemFor(16) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 17 ? win.slotItemFor(17) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 18 ? win.slotItemFor(18) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 19 ? win.slotItemFor(19) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 20 ? win.slotItemFor(20) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 21 ? win.slotItemFor(21) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 22 ? win.slotItemFor(22) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 23 ? win.slotItemFor(23) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 24 ? win.slotItemFor(24) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 25 ? win.slotItemFor(25) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 26 ? win.slotItemFor(26) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 27 ? win.slotItemFor(27) : null }
            Region { item: !win.isFullscreen && win.cardDesktopIds.length > 28 ? win.slotItemFor(28) : null }
            Region { item: !win.isFullscreen && win.menuTileId !== "" ? menuScrim : null }
            Region { item: !win.isFullscreen && win.menuTileId !== "" ? contextMenuLoader.item : null }
        }

        Connections {
            target: WidgetStore
            function onMenuRequested(cid) {
                win.desktopMenuOpen = false;
                if (win.desktopIds.indexOf(cid) === -1) {
                    win.menuTileId = "";
                    return;
                }
                const idx = win.cardDesktopIds.indexOf(cid);
                const s = idx !== -1 ? win.slotItemFor(idx) : null;
                if (s) {
                    win.menuX = s.x + s.width / 2;
                    win.menuY = s.y + s.height / 2;
                } else {
                    win.menuX = desktopCanvas.width * 0.5 - WidgetStore.s(148);
                    win.menuY = desktopCanvas.height * 0.45;
                }
                win.menuTileId = cid;
            }
            function onDesktopMenuRequested(px, py) {
                win.menuTileId = "";
                win.desktopMenuX = px > 0 ? px : desktopCanvas.width * 0.5;
                win.desktopMenuY = py > 0 ? py : desktopCanvas.height * 0.45;
                win.desktopMenuOpen = true;
            }
            function onDesktopMenuCloseRequested() {
                win.desktopMenuOpen = false;
            }
        }

        Item {
            id: desktopCanvas
            anchors.fill: parent
            visible: !win.isFullscreen

            Loader {
                anchors.fill: parent
                active: win.showAtmosphere
                opacity: 0.64
                sourceComponent: Sky.LockWeatherScene {
                    readonly property var report: WeatherSource.report
                    kind: report ? WeatherSource.kindFor(report.code, !report.isDay) : ""
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.alpha(Theme.accent, WeatherSource.report?.isDay ? 0.08 : 0.14) }
                            GradientStop { position: 0.58; color: Qt.alpha(Theme.accent, 0) }
                        }
                    }
                }
            }

            // Matushell Background Audio Visualiser pinned to full bottom wallpaper edge
            Loader {
                id: bgVisLoader
                anchors.fill: parent
                z: 0
                active: win.visible && win.visualiserPinned
                sourceComponent: WidgetCardContent {
                    tileId: "bgVisualiser"
                    onDesktop: true
                    interactive: false
                    active: win.visible && win.visualiserPinned && win.hostActive
                }
            }

            // Empty-desktop click layer (sits on WlrLayer.Bottom below normal windows & pinned cards)
            MouseArea {
                id: desktopBackdrop
                anchors.fill: parent
                z: 0
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        if (!win.desktopRightClickEnabled) return;
                        win.menuTileId = "";
                        win.desktopMenuX = mouse.x;
                        win.desktopMenuY = mouse.y;
                        win.desktopMenuOpen = true;
                    } else {
                        win.menuTileId = "";
                        win.desktopMenuOpen = false;
                    }
                }
            }

            function resolveDesktopDrop(tileId, x, y, w, h) {
                return planDesktopDrop(tileId, x, y, w, h).rects;
            }

            function planDesktopDrop(tileId, x, y, w, h) {
                const existing = win.currentCardRects();
                return DesktopLayout.planDesktopDrop(
                    existing, tileId,
                    { id: tileId, x: x, y: y, width: w, height: h },
                    desktopCanvas.width, desktopCanvas.height,
                    WidgetStore.gridSnapEnabled, win.topInset,
                    WidgetStore.s(Catalog.cellGap),
                    WidgetStore.s(Catalog.cardGridStep)
                );
            }

            Component.onCompleted: WidgetDragSession.registerHost(win.screenKey, desktopCanvas)
            Component.onDestruction: WidgetDragSession.unregisterHost(win.screenKey, desktopCanvas)

            Repeater {
                model: 2
                delegate: Item {
                    id: snapGuide
                    required property int index

                    readonly property bool vertical: index === 0
                    readonly property var match: win.snapGuides?.[index] ?? null
                    readonly property real thickness: 1 / Math.max(1, Screen.devicePixelRatio)
                    property var shown: null
                    property real drawn: 0

                    onMatchChanged: {
                        if (!match)
                            return;
                        const changed = !shown || shown.key !== match.key || opacity < 0.05;
                        shown = match;
                        if (changed)
                            draw.restart();
                    }

                    anchors.fill: parent
                    z: 30
                    visible: opacity > 0.01
                    opacity: match ? 0.85 : 0
                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    NumberAnimation {
                        id: draw
                        target: snapGuide
                        property: "drawn"
                        from: 0
                        to: 1
                        duration: 170
                        easing.type: Easing.OutCubic
                    }

                    Rectangle {
                        readonly property real length: snapGuide.shown
                            ? (snapGuide.shown.to - snapGuide.shown.from) * snapGuide.drawn : 0
                        readonly property real start: snapGuide.shown
                            ? (snapGuide.shown.from + snapGuide.shown.to - length) / 2 : 0
                        readonly property real at: snapGuide.shown?.at ?? 0
                        x: snapGuide.vertical ? at - width / 2 : start
                        y: snapGuide.vertical ? start : at - height / 2
                        width: snapGuide.vertical ? snapGuide.thickness : length
                        height: snapGuide.vertical ? length : snapGuide.thickness
                        color: Theme.accent
                    }
                }
            }

            // Target drop snap rectangle preview
            Rectangle {
                id: desktopDropHighlight
                readonly property var targetRect: {
                    if (win.ownsExternalGhost && win.externalRects.length > 0) {
                        return win.externalRects[0];
                    }
                    return win.highlightRect;
                }
                visible: (win.draggingTileId !== "" || win.ownsExternalGhost) && targetRect !== null
                x: targetRect ? targetRect.x : 0
                y: targetRect ? targetRect.y : 0
                width: targetRect ? targetRect.width : 0
                height: targetRect ? targetRect.height : 0
                radius: WidgetStore.s(24)
                z: 1
                color: Qt.alpha(Theme.m3.primary ?? Theme.accent, 0.14)
                border.width: Math.max(1, WidgetStore.s(2))
                border.color: Qt.alpha(Theme.m3.primary ?? Theme.accent, 0.85)
            }

            // Persistent desktop-pinned widget slots
            Repeater {
                id: slotRepeater
                model: win.cardDesktopIds

                delegate: Item {
                    id: cardSlot

                    required property string modelData
                    readonly property string tileId: modelData
                    readonly property var cardState: WidgetStore.card(tileId)
                    readonly property var cardSize: WidgetStore.cardSize(tileId)
                    readonly property bool isDragged: win.draggingTileId === tileId
                    readonly property bool waitingGhostHandoff: WidgetDragSession.waitingHandoff
                        && WidgetDragSession.tileId === tileId

                    readonly property var resolvedPoint: {
                        if (win.ownsExternalGhost) {
                            for (let i = 0; i < win.externalRects.length; i++) {
                                if (win.externalRects[i].id === tileId) return win.externalRects[i];
                            }
                        }
                        if (win.draggingTileId !== "" && win.dragPreviewPositions[tileId]) {
                            return win.dragPreviewPositions[tileId];
                        }
                        if (!cardState) return { x: 40, y: win.topInset + 16 };
                        const pt = State.screenPoint(
                            cardState.desktop.xNorm, cardState.desktop.yNorm,
                            desktopCanvas.width, desktopCanvas.height,
                            cardSize.width, cardSize.height
                        );
                        return { x: pt.x, y: Math.max(win.topInset, pt.y) };
                    }

                    property real dragX: 0
                    property real dragY: 0

                    x: isDragged ? (win.dragGuides[0] ? win.highlightRect.x : dragX) : resolvedPoint.x
                    y: isDragged ? (win.dragGuides[1] ? win.highlightRect.y : dragY) : resolvedPoint.y
                    width: cardSize.width
                    height: cardSize.height
                    z: isDragged ? 20 : 5
                    scale: isDragged ? 1.025 : 1.0
                    visible: win.visible

                    Behavior on x {
                        enabled: !cardSlot.isDragged && !cardSlot.waitingGhostHandoff
                        NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.39, 1.29, 0.35, 0.98, 1, 1] }
                    }
                    Behavior on y {
                        enabled: !cardSlot.isDragged && !cardSlot.waitingGhostHandoff
                        NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.39, 1.29, 0.35, 0.98, 1, 1] }
                    }
                    Behavior on width {
                        enabled: !cardSlot.isDragged && !cardSlot.waitingGhostHandoff
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    Behavior on height {
                        enabled: !cardSlot.isDragged && !cardSlot.waitingGhostHandoff
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                    }

                    Connections {
                        target: WidgetDragSession
                        function onHandoffCheckRequested(cid) {
                            if (cid === cardSlot.tileId) {
                                Qt.callLater(() => WidgetDragSession.completeHandoff(cid));
                            }
                        }
                    }

                    WidgetCardContent {
                        id: cardContent
                        anchors.fill: parent
                        tileId: cardSlot.tileId
                        active: win.visible && win.hostActive && !cardSlot.waitingGhostHandoff
                        interactive: !cardSlot.isDragged
                        onDesktop: true
                        notchRoot: win.notchRoot
                    }

                    HoverHandler {
                        cursorShape: cardContent.draggingLocked ? Qt.ArrowCursor : (cardDrag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                    }

                    DragHandler {
                        id: cardDrag
                        target: null
                        enabled: !cardContent.draggingLocked
                        acceptedButtons: Qt.LeftButton
                        grabPermissions: PointerHandler.TakeOverForbidden

                        property bool started: false
                        property real grabOffX: 0
                        property real grabOffY: 0

                        onActiveChanged: {
                            if (active) {
                                started = true;
                                win.menuTileId = "";
                                grabOffX = centroid.pressPosition.x;
                                grabOffY = centroid.pressPosition.y;
                                cardSlot.dragX = cardSlot.x;
                                cardSlot.dragY = cardSlot.y;
                                win.draggingTileId = cardSlot.tileId;
                            } else if (started) {
                                started = false;
                                const snapped = desktopCanvas.resolveDesktopDrop(
                                    cardSlot.tileId, cardSlot.dragX, cardSlot.dragY,
                                    cardSlot.width, cardSlot.height
                                );
                                const updates = [];
                                snapped.forEach(r => {
                                    const p = State.normalizedPosition(r.x, r.y, desktopCanvas.width, desktopCanvas.height);
                                    updates.push({ id: r.id, xNorm: p.xNorm, yNorm: p.yNorm });
                                });
                                win.draggingTileId = "";
                                win.dragPreviewPositions = ({});
                                win.dragGuides = [null, null];
                                win.highlightRect = null;
                                if (updates.length > 0) WidgetStore.setDesktopPositions(updates);
                            }
                        }

                        onCentroidChanged: {
                            if (!active || !started) return;
                            const inCanvas = cardSlot.mapToItem(desktopCanvas, centroid.position.x, centroid.position.y);
                            const nx = Math.max(0, Math.min(Math.max(0, desktopCanvas.width - cardSlot.width), inCanvas.x - grabOffX));
                            const ny = Math.max(win.topInset, Math.min(Math.max(win.topInset, desktopCanvas.height - cardSlot.height), inCanvas.y - grabOffY));
                            cardSlot.dragX = nx;
                            cardSlot.dragY = ny;
                            const plan = desktopCanvas.planDesktopDrop(
                                cardSlot.tileId, nx, ny, cardSlot.width, cardSlot.height
                            );
                            const map = {};
                            plan.rects.forEach(r => { map[r.id] = r; });
                            win.dragPreviewPositions = map;
                            win.highlightRect = map[cardSlot.tileId] || null;
                            win.dragGuides = plan.guides;
                        }
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: (eventPoint) => {
                            const pt = cardSlot.mapToItem(desktopCanvas, eventPoint.position.x, eventPoint.position.y);
                            win.desktopMenuOpen = false;
                            win.menuX = pt.x;
                            win.menuY = pt.y;
                            win.menuTileId = cardSlot.tileId;
                        }
                    }
                }
            }

            // Active drag ghost dragged out from sidebar onto desktop
            Item {
                id: externalGhost
                visible: win.ownsExternalGhost
                x: win.externalPlan?.guides[0] ? win.externalRects[0].x : WidgetDragSession.ghostX
                y: win.externalPlan?.guides[1] ? win.externalRects[0].y : WidgetDragSession.ghostY
                width: WidgetDragSession.ghostWidth
                height: WidgetDragSession.ghostHeight
                scale: 1.025
                z: 40

                Loader {
                    anchors.fill: parent
                    active: win.ownsExternalGhost
                    sourceComponent: WidgetCardContent {
                        anchors.fill: parent
                        tileId: WidgetDragSession.tileId
                        active: win.ownsExternalGhost
                        interactive: false
                        onDesktop: true
                    }
                }
            }

            // Dismiss scrim for widget options menu on desktop
            MouseArea {
                id: menuScrim
                anchors.fill: parent
                visible: win.menuTileId !== ""
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                z: 90
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton && win.desktopRightClickEnabled) {
                        win.menuTileId = "";
                        win.desktopMenuX = mouse.x;
                        win.desktopMenuY = mouse.y;
                        win.desktopMenuOpen = true;
                    } else {
                        win.menuTileId = "";
                    }
                }
            }

            // Floating end-4pc style desktop context menu on Overlay layer
            Loader {
                id: desktopMenuLoader
                active: win.desktopMenuOpen
                sourceComponent: DesktopContextMenu {
                    hostScreen: win.modelData
                    notchRoot: win.notchRoot
                    anchorX: win.desktopMenuX
                    anchorY: win.desktopMenuY
                    topInset: win.topInset
                    desktopIds: win.desktopIds
                    onMenuDismissed: win.desktopMenuOpen = false
                    onWidgetConfigureRequested: tileId => {
                        win.desktopMenuOpen = false;
                        const idx = win.cardDesktopIds.indexOf(tileId);
                        const s = idx !== -1 ? win.slotItemFor(idx) : null;
                        win.menuX = s ? (s.x + s.width / 2) : win.desktopMenuX;
                        win.menuY = s ? (s.y + s.height / 2) : win.desktopMenuY;
                        win.menuTileId = tileId;
                    }
                }
            }

            // Inline style-matched desktop options panel (M3 Expressive or Sekai Pop)
            Loader {
                id: contextMenuLoader
                active: win.menuTileId !== ""
                z: 100
                x: item ? Math.max(WidgetStore.s(12), Math.min(Math.max(WidgetStore.s(12), desktopCanvas.width - item.width - WidgetStore.s(12)), win.menuX)) : 0
                y: item ? Math.max(win.topInset + WidgetStore.s(8), Math.min(Math.max(win.topInset + WidgetStore.s(8), desktopCanvas.height - item.height - WidgetStore.s(12)), win.menuY)) : 0
                source: active ? Qt.resolvedUrl("WidgetOptionsPanel.qml") : ""
                onLoaded: if (item) {
                    item.visible = true;
                    item.tileId = Qt.binding(() => win.menuTileId);
                    item.availableHeight = Qt.binding(() => Math.max(WidgetStore.s(140), Math.min(WidgetStore.s(700), desktopCanvas.height - win.topInset - WidgetStore.s(20))));
                    item.onDesktop = true;
                    item.screenName = Qt.binding(() => win.screenKey);
                    item.notchRoot = Qt.binding(() => win.notchRoot);
                    item.closed.connect(() => { win.menuTileId = ""; });
                }
            }
        }
    }
}
