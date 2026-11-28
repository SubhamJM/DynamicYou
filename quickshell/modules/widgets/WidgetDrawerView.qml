import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../"
import "../"
import "../matusnip" as Matus
import "./cards"
import "WidgetCatalog.js" as Catalog
import "WidgetDesktopLayout.js" as DesktopLayout
import "WidgetState.js" as State

// Horizontal Matushell + Zenith Showcase Shelf
Item {
    id: root

    property string screenName: ""
    property bool active: true
    property string sourceFilter: "all"
    property string searchQuery: ""
    property var notchRoot: null
    property var sidebarContainsFn: null
    property Item overlayHost: null

    readonly property color colSurface: Theme.colors.bg
    readonly property color colTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color colTileHover: Matus.Theming.surfaceContainerHighest
    readonly property color colLayerHover: Qt.alpha(Theme.text, 0.09)
    readonly property color colSelection: Qt.alpha(Theme.accent, 0.14)
    readonly property color colText: Theme.text
    readonly property color colTextMuted: Theme.subtext
    readonly property color colPrimary: Theme.accent
    readonly property color colOnPrimary: Theme.onAccent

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
        color: root.colText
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
        color: root.colText
    }

    readonly property real plateHeight: 136
    readonly property real labelGap: 8
    readonly property real labelHeight: 24
    readonly property real tileGap: 14

    function sourceIcon(cid) {
        const srcs = Catalog.sources();
        for (let i = 0; i < srcs.length; i++) {
            if (srcs[i].id === cid) return srcs[i].icon;
        }
        return "widgets";
    }

    // Flat ordered list of shelf entries (optional category markers when viewing "All")
    readonly property var shelfEntries: {
        const order = ["resources", "time", "media", "system", "personal"];
        const q = String(root.searchQuery || "").trim().toLowerCase();
        const allDefs = Catalog.all();
        const want = (root.sourceFilter === "all") ? order : [root.sourceFilter];
        const showHeaders = (root.sourceFilter === "all" && q === "");
        const entries = [];

        for (let i = 0; i < want.length; i++) {
            const cid = want[i];
            const items = allDefs.filter(d => {
                if (d.source !== cid) return false;
                if (q !== "") {
                    const hay = (String(d.name || "") + " " + String(d.id || "") + " " + Catalog.sourceLabel(cid)).toLowerCase();
                    if (hay.indexOf(q) === -1) return false;
                }
                return true;
            });
            if (items.length === 0) continue;

            if (showHeaders) {
                entries.push({
                    kind: "divider",
                    cid: cid,
                    label: Catalog.sourceLabel(cid),
                    icon: sourceIcon(cid),
                    count: items.length
                });
            }
            for (let k = 0; k < items.length; k++) {
                entries.push({
                    kind: "tile",
                    def: items[k]
                });
            }
        }
        return entries;
    }

    property string draggingTileId: ""
    property string menuTileId: ""
    property real menuX: 0
    property real menuY: 0

    Connections {
        target: WidgetDragSession
        function onCanceled() {
            if (root.draggingTileId !== "") root.draggingTileId = "";
        }
    }

    function sidebarContainsWindowPoint(winX, winY) {
        if (typeof root.sidebarContainsFn === "function") return root.sidebarContainsFn(winX, winY);
        return true;
    }

    function scrollBy(dx) {
        const maxX = Math.max(0, shelfFlick.contentWidth - shelfFlick.width);
        shelfFlick.contentX = Math.max(0, Math.min(maxX, shelfFlick.contentX + Number(dx || 0)));
    }

    function scrollToFraction(frac) {
        const maxX = Math.max(0, shelfFlick.contentWidth - shelfFlick.width);
        shelfFlick.contentX = Math.round(maxX * Math.max(0, Math.min(1, Number(frac || 0))));
    }

    function closeContextMenu() {
        root.menuTileId = "";
    }

    function openContextMenu(tileId, winPtX, winPtY) {
        const targetParent = root.overlayHost || root;
        const pt = targetParent.mapFromItem(null, winPtX, winPtY);
        const menuW = 244;
        const menuH = Math.max(120, contextMenu.height);
        root.menuTileId = tileId;
        root.menuX = Math.round(Math.max(10, Math.min(targetParent.width - menuW - 10, pt.x - menuW / 2)));
        root.menuY = Math.round(Math.max(54, pt.y - menuH - 12));
    }

    onSourceFilterChanged: {
        shelfFlick.contentX = 0;
        root.menuTileId = "";
    }
    onSearchQueryChanged: shelfFlick.contentX = 0

    // Empty Search State
    Column {
        visible: root.shelfEntries.length === 0
        anchors.centerIn: parent
        spacing: 8

        WIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "search_off"
            font.pixelSize: 28
            color: root.colPrimary
        }
        WLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No matching widgets"
            color: root.colText
            font.pixelSize: 13
            weightAxis: 460
        }
    }

    // Horizontal Paged Showcase Track
    Flickable {
        id: shelfFlick
        anchors {
            fill: parent
            topMargin: 6
            bottomMargin: 2
        }
        clip: true
        contentWidth: Math.max(width, shelfRow.implicitWidth)
        contentHeight: height
        boundsBehavior: Flickable.DragAndOvershootBounds
        flickableDirection: Flickable.HorizontalFlick

        Behavior on contentX {
            NumberAnimation {
                duration: 210
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.2, 0.0, 0.0, 1.0, 1, 1]
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (event) => {
                const delta = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y)
                    ? -event.angleDelta.x
                    : -event.angleDelta.y;
                root.scrollBy(delta * 1.45);
                event.accepted = true;
            }
        }

        Row {
            id: shelfRow
            height: shelfFlick.height
            spacing: root.tileGap

            Repeater {
                model: root.shelfEntries

                delegate: Item {
                    id: slotRoot
                    required property var modelData
                    readonly property bool isDivider: modelData.kind === "divider"

                    width: isDivider ? dividerCard.width : tileLoader.width
                    height: shelfRow.height

                    // Borderless Category Marker (zero inner icon bubble)
                    Rectangle {
                        id: dividerCard
                        visible: slotRoot.isDivider
                        width: slotRoot.isDivider ? 84 : 0
                        height: root.plateHeight
                        y: 0
                        radius: 18
                        color: Qt.alpha(Theme.text, 0.04)

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            width: parent.width - 14

                            WIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: slotRoot.isDivider ? slotRoot.modelData.icon : ""
                                font.pixelSize: 22
                                filled: true
                                color: root.colPrimary
                            }

                            WLabel {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: slotRoot.isDivider ? slotRoot.modelData.label : ""
                                color: root.colText
                                font.pixelSize: 12
                                weightAxis: 470
                                wrapMode: Text.WordWrap
                            }

                            WLabel {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: slotRoot.isDivider ? (slotRoot.modelData.count + " items") : ""
                                color: root.colTextMuted
                                font.pixelSize: 11
                                weightAxis: 420
                                tabular: true
                            }
                        }
                    }

                    // True-Aspect Showcase Preview (no double box frame around widgets)
                    Item {
                        id: tileLoader
                        visible: !slotRoot.isDivider
                        width: visible ? Math.max(plate.width, titleRow.implicitWidth + 8) : 0
                        height: visible ? shelfRow.height : 0

                        readonly property var def: !slotRoot.isDivider ? slotRoot.modelData.def : null
                        readonly property string tileId: def ? def.id : ""
                        readonly property string title: def ? def.name : ""
                        readonly property string icon: def ? def.icon : "widgets"
                        readonly property var cardDim: def ? WidgetStore.cardSize(tileId) : ({ width: 172, height: 172 })
                        readonly property var cardSpan: def
                            ? Catalog.spanForSizeMode(WidgetStore.cardOption(tileId, "sizeMode", ""), def.columnSpan, def.rowSpan)
                            : ({ columnSpan: 1, rowSpan: 1 })
                        readonly property real aspect: cardDim.width / Math.max(1, cardDim.height)
                        readonly property bool placed: def ? WidgetStore.isPinned(tileId) : false
                        readonly property bool isDragged: def ? (root.draggingTileId === tileId) : false

                        // Scale widgets directly to exact proportional aspect inside root.plateHeight (zero grey padding box)
                        readonly property real fit: Math.min(
                            (320) / Math.max(1, cardDim.width),
                            (root.plateHeight - 4) / Math.max(1, cardDim.height),
                            0.94
                        )
                        readonly property real shownW: Math.round(cardDim.width * fit)
                        readonly property real shownH: Math.round(cardDim.height * fit)
                        readonly property real plateW: Math.max(shownW + 8, 96)

                        opacity: isDragged ? 0.35 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 140 } }

                        // Clean Frame (transparent at rest; subtle accent ring only when pinned or hovered)
                        Rectangle {
                            id: plate
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: Math.round((root.plateHeight - height) / 2)
                            width: tileLoader.shownW + 8
                            height: tileLoader.shownH + 8
                            readonly property real targetRad: tileMouse.pressed ? 16 : 22
                            topLeftRadius: targetRad
                            topRightRadius: targetRad
                            bottomLeftRadius: targetRad
                            bottomRightRadius: targetRad
                            color: tileLoader.placed
                                ? Qt.alpha(root.colPrimary, 0.14)
                                : (tileMouse.containsMouse ? Qt.alpha(Theme.text, 0.05) : "transparent")
                            border.width: tileLoader.placed ? 2 : 0
                            border.color: tileLoader.placed ? root.colPrimary : "transparent"
                            scale: tileMouse.pressed ? 0.97 : (tileMouse.containsMouse ? 1.02 : 1.0)
                            transformOrigin: Item.Center

                            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                            // Hard clip guard renders actual card directly at exact aspect ratio
                            Item {
                                id: previewClip
                                anchors.centerIn: parent
                                width: tileLoader.shownW
                                height: tileLoader.shownH
                                clip: true
                                enabled: false

                                WidgetCardContent {
                                    width: tileLoader.cardDim.width
                                    height: tileLoader.cardDim.height
                                    scale: tileLoader.fit
                                    transformOrigin: Item.TopLeft
                                    layer.enabled: root.active && !tileLoader.isDragged && width > 1 && height > 1
                                    layer.smooth: true
                                    layer.mipmap: true
                                    layer.textureSize: Qt.size(
                                        Math.max(1, Math.round(width * WidgetStore.qtScale)),
                                        Math.max(1, Math.round(height * WidgetStore.qtScale))
                                    )
                                    tileId: tileLoader.tileId
                                    active: root.active && !tileLoader.isDragged
                                    interactive: false
                                    notchRoot: root.notchRoot
                                }
                            }

                            // Subtle Top-Right Status Badge (+ on hover / check when pinned)
                            Rectangle {
                                anchors { top: parent.top; right: parent.right; margins: 7 }
                                width: 22
                                height: 22
                                radius: 11
                                visible: tileLoader.placed || tileMouse.containsMouse
                                color: tileLoader.placed ? root.colPrimary : Qt.alpha(root.colSurface, 0.85)

                                WIcon {
                                    anchors.centerIn: parent
                                    text: tileLoader.placed ? "check" : "add"
                                    font.pixelSize: 14
                                    filled: true
                                    color: tileLoader.placed ? root.colOnPrimary : root.colText
                                }
                            }

                            // Pointer & Drag-Up-to-Desktop Interaction
                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                hoverEnabled: true
                                cursorShape: tileLoader.isDragged ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                property point pressAt: Qt.point(0, 0)
                                property string gesture: ""
                                preventStealing: gesture === "pull"

                                onPressed: (mouse) => {
                                    root.menuTileId = "";
                                    pressAt = Qt.point(mouse.x, mouse.y);
                                    gesture = "";
                                }

                                onPositionChanged: (mouse) => {
                                    if (!pressed || !(pressedButtons & Qt.LeftButton) || slotRoot.isDivider) return;
                                    const dx = mouse.x - pressAt.x;
                                    const dy = mouse.y - pressAt.y;

                                    if (gesture === "") {
                                        // Pulling upward (out of bottom shelf) starts live desktop drag placement
                                        if (dy < -10 && Math.abs(dy) >= Math.abs(dx) * 0.65) {
                                            if (!WidgetDragSession.active && WidgetDragSession.begin(tileLoader.tileId, plate, plate.width / 2, plate.height / 2)) {
                                                gesture = "pull";
                                                root.draggingTileId = tileLoader.tileId;
                                            } else {
                                                gesture = "scroll";
                                            }
                                        } else if (Math.abs(dx) > 12) {
                                            gesture = "scroll";
                                        }
                                    }

                                    if (gesture === "pull" && tileLoader.isDragged) {
                                        const winPt = plate.mapToItem(null, mouse.x, mouse.y);
                                        const insideTray = root.sidebarContainsWindowPoint(winPt.x, winPt.y);
                                        const hostPt = WidgetDragSession.mapItemPoint(root.screenName, plate, mouse.x, mouse.y);
                                        const host = WidgetDragSession.hostFor(root.screenName);
                                        if (!insideTray && hostPt && host) {
                                            if (!WidgetDragSession.presentationActive) {
                                                const realSz = WidgetStore.cardSize(tileLoader.tileId);
                                                WidgetDragSession.promoteToDesktop(
                                                    root.screenName, hostPt.x, hostPt.y,
                                                    realSz.width / 2, realSz.height / 2,
                                                    realSz.width, realSz.height,
                                                    host.width, host.height
                                                );
                                            } else {
                                                WidgetDragSession.update(hostPt.x, hostPt.y);
                                            }
                                        }
                                    }
                                }

                                onReleased: (mouse) => {
                                    if (gesture === "pull" && tileLoader.isDragged) {
                                        const winPt = plate.mapToItem(null, mouse.x, mouse.y);
                                        const insideTray = root.sidebarContainsWindowPoint(winPt.x, winPt.y);
                                        if (!insideTray && WidgetDragSession.presentationActive) {
                                            const hostW = WidgetDragSession.hostWidth;
                                            const hostH = WidgetDragSession.hostHeight;
                                            const size = WidgetStore.cardSize(tileLoader.tileId);
                                            const topInset = 46;
                                            let gx = Math.max(0, Math.min(Math.max(0, hostW - size.width), WidgetDragSession.ghostX));
                                            let gy = Math.max(topInset, Math.min(Math.max(topInset, hostH - size.height), WidgetDragSession.ghostY));
                                            if (WidgetStore.gridSnapEnabled) {
                                                const sp = DesktopLayout.snapPoint(gx, gy, size.width, size.height, hostW, hostH, topInset, WidgetStore.s(Catalog.cardGridStep));
                                                gx = sp.x;
                                                gy = sp.y;
                                            }
                                            const norm = State.normalizedPosition(gx, gy, hostW, hostH);
                                            const resolvedRects = WidgetDragSession.resolveDesktopDrop(root.screenName, tileLoader.tileId, gx, gy, size.width, size.height);
                                            const positions = [];
                                            if (Array.isArray(resolvedRects)) {
                                                resolvedRects.forEach(r => {
                                                    if (!r || !r.id) return;
                                                    const p = State.normalizedPosition(r.x, r.y, hostW, hostH);
                                                    positions.push({ id: String(r.id), xNorm: p.xNorm, yNorm: p.yNorm });
                                                });
                                            }
                                            WidgetDragSession.commitDrop(gx, gy);
                                            WidgetStore.setContainer(tileLoader.tileId, "desktop", root.screenName, norm.xNorm, norm.yNorm);
                                            if (positions.length > 0) WidgetStore.setDesktopPositions(positions);
                                            WidgetDragSession.requestHandoffCheck(tileLoader.tileId);
                                        } else {
                                            WidgetDragSession.cancel();
                                        }
                                        root.draggingTileId = "";
                                    }
                                }

                                onCanceled: {
                                    if (tileLoader.isDragged) {
                                        WidgetDragSession.cancel();
                                        root.draggingTileId = "";
                                    }
                                    gesture = "";
                                }

                                onClicked: (mouse) => {
                                    if (slotRoot.isDivider || gesture !== "") return;
                                    if (mouse.button === Qt.RightButton) {
                                        const winPt = plate.mapToItem(null, mouse.x, mouse.y);
                                        root.openContextMenu(tileLoader.tileId, winPt.x, winPt.y);
                                        return;
                                    }
                                    if (mouse.button === Qt.LeftButton) {
                                        WidgetStore.togglePin(tileLoader.tileId, root.screenName);
                                    }
                                }
                            }
                        }

                        // Clean Legible Label + Subtle Span Text Underneath Preview
                        Row {
                            id: titleRow
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: root.plateHeight + root.labelGap
                            spacing: 5

                            WLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tileLoader.title
                                color: tileLoader.placed ? root.colPrimary : root.colText
                                font.pixelSize: 12
                                weightAxis: tileLoader.placed ? 480 : 440
                            }

                            WLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "· " + tileLoader.cardSpan.rowSpan + "×" + tileLoader.cardSpan.columnSpan
                                color: root.colTextMuted
                                font.pixelSize: 11
                                weightAxis: 420
                                tabular: true
                            }
                        }
                    }
                }
            }
        }
    }

    // Subtle Horizontal Edge Fade Gradients over scroll edges
    Rectangle {
        visible: shelfFlick.contentX > 4
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 48
        z: 15
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: root.colSurface }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    Rectangle {
        visible: shelfFlick.contentWidth > shelfFlick.width + 8 && shelfFlick.contentX < Math.max(0, shelfFlick.contentWidth - shelfFlick.width - 4)
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: 48
        z: 15
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: root.colSurface }
        }
    }

    // Left / Right Shelf Scroll Buttons
    Repeater {
        model: [
            { dir: -1, icon: "chevron_left", can: shelfFlick.contentX > 4 },
            { dir: 1, icon: "chevron_right", can: shelfFlick.contentX < Math.max(0, shelfFlick.contentWidth - shelfFlick.width - 4) }
        ]

        delegate: Rectangle {
            required property var modelData
            visible: shelfFlick.contentWidth > shelfFlick.width + 8 && modelData.can
            x: modelData.dir < 0 ? 2 : root.width - width - 2
            y: Math.round(6 + (root.plateHeight - height) / 2)
            width: 32
            height: 32
            radius: 16
            color: navMa.containsMouse ? root.colTileHover : root.colTileBg
            scale: navMa.pressed ? 0.93 : (navMa.containsMouse ? 1.05 : 1.0)
            z: 20

            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

            WIcon {
                anchors.centerIn: parent
                text: modelData.icon
                font.pixelSize: 20
                color: navMa.containsMouse ? root.colPrimary : root.colText
            }

            MouseArea {
                id: navMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.scrollBy(modelData.dir * Math.round(shelfFlick.width * 0.65))
            }
        }
    }

    // Floating Borderless Options Menu (hosted in overlayHost)
    Rectangle {
        id: contextMenu
        parent: root.overlayHost || root
        visible: root.menuTileId !== ""
        x: root.menuX
        y: root.menuY
        width: 248
        height: menuCol.implicitHeight + 16
        z: 400
        radius: 20
        color: root.colSurface

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.colSurface
            z: -1
            layer.enabled: contextMenu.visible && width > 1 && height > 1
            layer.smooth: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.55)
                shadowBlur: 0.72
                shadowVerticalOffset: 6
                autoPaddingEnabled: true
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Column {
            id: menuCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 2

            MenuRow {
                icon: WidgetStore.isPinned(root.menuTileId) ? "dock_to_left" : "pin_drop"
                label: WidgetStore.isPinned(root.menuTileId) ? "Unpin from desktop" : "Pin to desktop"
                onTriggered: {
                    const id = root.menuTileId;
                    root.menuTileId = "";
                    WidgetStore.togglePin(id, root.screenName);
                }
            }

            MenuRow {
                visible: root.menuTileId === "time"
                icon: "schedule"
                label: WidgetStore.clockStyle === "cookie" ? "Use Digital Clock" : "Use Cookie Clock"
                onTriggered: {
                    root.menuTileId = "";
                    WidgetStore.toggleClockStyle();
                }
            }

            MenuRow {
                visible: root.menuTileId === "music"
                icon: "music_note"
                label: WidgetStore.musicStyle === "sticker" ? "Desktop: Use Card" : "Desktop: Use Sticker"
                onTriggered: {
                    root.menuTileId = "";
                    WidgetStore.toggleMusicStyle();
                }
            }

            MenuRow {
                readonly property var def: root.menuTileId !== "" ? Catalog.definitionFor(root.menuTileId) : null
                readonly property var modes: (def && Array.isArray(def.sizeModes)) ? def.sizeModes : []
                visible: modes.length > 0
                icon: "aspect_ratio"
                label: {
                    if (modes.length === 0) return "";
                    const cur = String(WidgetStore.cardOption(root.menuTileId, "sizeMode", modes[0]));
                    return root.menuTileId === "end4Resources"
                        ? ("Layout: " + (cur === "3x1" ? "Vertical" : "Horizontal"))
                        : ("Cycle Size (" + cur.replace("x", "×") + ")");
                }
                onTriggered: {
                    const idx = modes.indexOf(String(WidgetStore.cardOption(root.menuTileId, "sizeMode", modes[0])));
                    const next = modes[(idx + 1) % modes.length];
                    WidgetStore.setCardOption(root.menuTileId, "sizeMode", next);
                }
            }

            MenuRow {
                visible: root.menuTileId === "weather" || root.menuTileId === "end4Weather"
                icon: "thermostat"
                label: {
                    const u = String(WidgetStore.cardOption(root.menuTileId, "unitMode", "auto"));
                    return "Units: " + (u === "c" ? "°C" : (u === "f" ? "°F" : "Auto"));
                }
                onTriggered: {
                    const order = ["auto", "c", "f"];
                    const cur = String(WidgetStore.cardOption(root.menuTileId, "unitMode", "auto"));
                    WidgetStore.setCardOption(root.menuTileId, "unitMode", order[(order.indexOf(cur) + 1) % order.length]);
                }
            }

            MenuRow {
                visible: root.menuTileId === "bgVisualiser"
                icon: "graphic_eq"
                label: {
                    const s = String(WidgetStore.cardOption("bgVisualiser", "visStyle", "wave_outlined"));
                    return "Style: " + (s === "wave_outlined" ? "Outlined Wave" : (s === "wave" ? "Pure Wave" : "Bars"));
                }
                onTriggered: {
                    const order = ["wave_outlined", "wave", "bars"];
                    const cur = String(WidgetStore.cardOption("bgVisualiser", "visStyle", "wave_outlined"));
                    WidgetStore.setCardOption("bgVisualiser", "visStyle", order[(order.indexOf(cur) + 1) % order.length]);
                }
            }

            MenuRow {
                visible: root.menuTileId === "bgVisualiser"
                icon: "visibility"
                label: WidgetStore.cardOption("bgVisualiser", "alwaysVisible", false) ? "Demo Wave: On" : "Auto-Hide on Silence"
                onTriggered: WidgetStore.setCardOption("bgVisualiser", "alwaysVisible", !WidgetStore.cardOption("bgVisualiser", "alwaysVisible", false))
            }

            MenuRow {
                visible: root.menuTileId === "resources"
                icon: "waves"
                label: {
                    const f = String(WidgetStore.cardOption("resources", "fillMode", "wave"));
                    return "Fill: " + (f === "wave" ? "Wave" : (f === "linear" ? "Linear" : "Shape"));
                }
                onTriggered: {
                    const order = ["wave", "linear", "shape"];
                    const cur = String(WidgetStore.cardOption("resources", "fillMode", "wave"));
                    WidgetStore.setCardOption("resources", "fillMode", order[(order.indexOf(cur) + 1) % order.length]);
                }
            }

            MenuRow {
                visible: root.menuTileId === "github"
                icon: "palette"
                label: String(WidgetStore.cardOption("github", "colorMode", "accent")) === "github"
                    ? "Palette: GitHub Green"
                    : "Palette: Shell Accent"
                onTriggered: {
                    const cur = String(WidgetStore.cardOption("github", "colorMode", "accent"));
                    WidgetStore.setCardOption("github", "colorMode", cur === "github" ? "accent" : "github");
                }
            }

            MenuRow {
                visible: root.menuTileId === "end4Media"
                icon: "lyrics"
                label: WidgetStore.cardOption("end4Media", "showLyrics", false) ? "Lyrics Drawer: On" : "Lyrics Drawer: Off"
                onTriggered: WidgetStore.setCardOption("end4Media", "showLyrics", !WidgetStore.cardOption("end4Media", "showLyrics", false))
            }

            MenuRow {
                visible: root.menuTileId === "image"
                icon: "subtitles"
                label: WidgetStore.cardOption("image", "showCaption", true) ? "Caption: Shown" : "Caption: Hidden"
                onTriggered: WidgetStore.setCardOption("image", "showCaption", !WidgetStore.cardOption("image", "showCaption", true))
            }

            MenuRow {
                visible: root.menuTileId === "network" && (WidgetTelemetry.netInterfaces || []).length > 0
                icon: "swap_horiz"
                label: "Cycle Interface"
                onTriggered: {
                    const list = (WidgetTelemetry.netInterfaces || []).map(i => i.name);
                    list.push("__all__");
                    const cur = WidgetStore.preferredNetInterface || WidgetTelemetry.defaultInterface || list[0];
                    const idx = list.indexOf(cur);
                    WidgetStore.setPreferredNetInterface(list[(idx + 1) % list.length]);
                    root.menuTileId = "";
                }
            }

            MenuRow {
                visible: root.menuTileId === "storage" && (WidgetTelemetry.disks || []).length > 1
                icon: "hard_drive"
                label: "Cycle Disk Device"
                onTriggered: {
                    const devs = (WidgetTelemetry.disks || []).map(d => d.device);
                    const cur = WidgetStore.preferredDiskDevice || devs[0];
                    const idx = devs.indexOf(cur);
                    WidgetStore.setPreferredDiskDevice(devs[(idx + 1) % devs.length]);
                    root.menuTileId = "";
                }
            }
        }
    }

    component MenuRow: Rectangle {
        property string icon: ""
        property string label: ""
        signal triggered()

        width: parent.width
        height: visible ? 36 : 0
        radius: 13
        clip: true
        color: rowMouse.containsMouse ? root.colLayerHover : "transparent"

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Matus.MatusRipple {
            id: menuRowRipple
            anchors.fill: parent
            cornerRadius: parent.radius
            rippleColor: root.colPrimary
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            spacing: 9
            z: 2

            WIcon {
                text: icon
                font.pixelSize: 17
                filled: rowMouse.containsMouse
                color: rowMouse.containsMouse ? root.colPrimary : root.colTextMuted
            }
            WLabel {
                Layout.fillWidth: true
                text: label
                color: root.colText
                font.pixelSize: 13
                weightAxis: rowMouse.containsMouse ? 460 : 420
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => menuRowRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: triggered()
        }
    }
}
