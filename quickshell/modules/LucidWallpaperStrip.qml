import QtQuick
import QtQuick.Window
import Quickshell.Widgets
import "../"
import "matusnip" as Matus

Item {
    id: strip

    property var model: null
    property int heroW: 376
    property int heroH: 212
    property int midW: 192
    property int midH: 118
    property int smallW: 132
    property int smallH: 82
    property int tinyW: 90
    property int tinyH: 56
    property int itemGap: 14
    property int hoveredIndex: -1
    readonly property int hoverGrow: 6
    property int currentIndex: -1
    property string appliedPath: ""
    property bool live: false
    property bool showCaption: false
    property color edgeFadeColor: Matus.Theming.surface
    property real stableHeight: height
    readonly property real rowHeight: strip.heroH + 16
    readonly property size decodeSize: Qt.size(
        Math.ceil(strip.heroW * Math.max(1, Screen.devicePixelRatio)),
        Math.ceil(strip.heroH * Math.max(1, Screen.devicePixelRatio))
    )
    readonly property int sides: 2

    readonly property int displayIndex: strip.hoveredIndex >= 0 ? strip.hoveredIndex : strip.currentIndex
    readonly property var activeEntry: (strip.model && strip.displayIndex >= 0 && strip.displayIndex < strip.model.count)
        ? strip.model.get(strip.displayIndex)
        : null

    property int previewInterval: 300
    property string pendingPreviewPath: ""
    property bool syncing: false

    property real originX: -1
    property real originY: -1

    signal interacted()
    signal chosen(string path)
    signal previewed(string path)

    function noteOrigin(card) {
        if (!card || strip.Window.width <= 0 || strip.Window.height <= 0) {
            strip.originX = -1;
            strip.originY = -1;
            return;
        }
        var p = card.mapToItem(null, card.width / 2, card.height / 2);
        strip.originX = p.x / strip.Window.width;
        strip.originY = p.y / strip.Window.height;
    }

    function step(d) {
        strip.interacted();
        if (view.count > 0) {
            const from = view.moving ? Math.round(view.centerIndex) : strip.currentIndex;
            selectIndex(Math.max(0, Math.min(view.count - 1, from + d)));
        }
    }

    function stepVertical(d) {
    }

    function activateCurrent() {
        if (strip.currentIndex < 0 || !strip.model)
            return;

        var item = strip.model.get(strip.currentIndex);
        if (item) {
            strip.noteOrigin(view.itemAtIndex(strip.currentIndex)?.visualCard);
            strip.chosen(item.path);
        }
    }

    function selectIndex(index: int): void {
        view.cancelFlick();
        strip.currentIndex = index;
        view.centerOnSelection(true);
    }

    function setIndexImmediate(index: int): void {
        strip.syncing = true;
        previewThrottle.stop();
        strip.pendingPreviewPath = "";
        view.cancelFlick();
        strip.currentIndex = index;
        if (index >= 0 && index < view.count) {
            view.positionViewAtIndex(index, ListView.Center);
        }
        view.forceLayout();
        view.centerOnSelection(false);
        strip.syncing = false;
    }

    onCurrentIndexChanged: {
        strip.hoveredIndex = -1;
        if (strip.syncing || strip.currentIndex < 0 || strip.currentIndex >= view.count)
            return;

        strip.pendingPreviewPath = strip.model.get(strip.currentIndex).path;
        previewThrottle.restart();
    }

    function tierValue(values: var, distance: real): real {
        const tier = Math.min(strip.sides, distance);
        const lower = Math.floor(tier);
        const upper = Math.ceil(tier);
        return values[lower] + (values[upper] - values[lower]) * (tier - lower);
    }

    function restingOffset(delta: int): real {
        if (delta === 0) return 0;
        const distance = Math.abs(delta);
        const widths = strip.cardWidths;
        const tier = Math.min(distance, strip.sides);
        let offset = strip.heroW / 2 + distance * strip.itemGap + widths[tier] / 2;
        for (let i = 1; i < tier; ++i) offset += widths[i];
        offset += Math.max(0, distance - tier) * widths[tier];
        return delta < 0 ? -offset : offset;
    }

    readonly property var cardWidths: [heroW, midW, smallW, tinyW]
    readonly property var cardHeights: [heroH, midH, smallH, tinyH]
    readonly property var cardRadii: [14, 12, 10, 8]
    readonly property var cardOpacities: [1, 0.78, 0.0, 0.0]

    function emitPreview() {
        if (strip.pendingPreviewPath === "")
            return;

        strip.noteOrigin(view.itemAtIndex(strip.currentIndex)?.visualCard);
        strip.previewed(strip.pendingPreviewPath);
        strip.pendingPreviewPath = "";
    }

    Timer {
        id: previewThrottle
        interval: strip.previewInterval
        onTriggered: strip.emitPreview()
    }

    ListView {
        id: view

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: strip.heroH + 16
        orientation: ListView.Horizontal
        spacing: strip.itemGap
        clip: true
        interactive: true
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        model: strip.model
        currentIndex: -1

        readonly property real pitch: strip.midW + spacing
        readonly property real sideInset: Math.max(0, (width - strip.midW) / 2)
        readonly property real centerIndex: Math.max(0, Math.min(Math.max(0, count - 1),
            (contentX - originX + sideInset) / pitch))
        readonly property int leftIndex: Math.floor(centerIndex)
        readonly property real progress: centerIndex - leftIndex

        leftMargin: sideInset
        rightMargin: sideInset
        flickDeceleration: 3000
        visible: count > 0
        cacheBuffer: strip.heroW * 3

        function centerOnSelection(animated: bool): void {
            if (strip.currentIndex < 0 || strip.currentIndex >= count) {
                scrollAnimation.stop();
                return;
            }
            const destination = Math.round(originX + strip.currentIndex * pitch - sideInset);
            if (animated && scrollAnimation.running && scrollAnimation.to === destination)
                return;
            scrollAnimation.stop();
            if (!animated || Math.abs(contentX - destination) < 0.5) {
                contentX = destination;
                return;
            }
            scrollAnimation.to = destination;
            scrollAnimation.start();
        }

        onWidthChanged: centerOnSelection(false)
        onMovementStarted: scrollAnimation.stop()
        onMovementEnded: {
            if (!strip.syncing && count > 0) {
                strip.currentIndex = Math.round(centerIndex);
                centerOnSelection(true);
            }
        }

        NumberAnimation {
            id: scrollAnimation
            target: view
            property: "contentX"
            duration: 210
            easing.type: Easing.OutCubic
        }

        delegate: Item {
            id: slot

            required property string path
            required property string name
            required property string thumb
            required property bool temp
            required property int index
            readonly property Item visualCard: cardFrame
            readonly property string slotPath: slot.path
            onSlotPathChanged: img.fallbackTried = false

            readonly property bool isCurrent: strip.currentIndex === slot.index
            readonly property bool isApplied: strip.appliedPath !== "" && strip.appliedPath === slot.path
            readonly property bool isVideo: /\.(mp4|webm|mkv|mov|m4v)$/i.test(slot.path)
            readonly property bool hovered: cardHover.hovered && stripHover.hovered
            readonly property bool pressed: cardTap.pressed && slot.hovered

            onHoveredChanged: {
                if (slot.hovered)
                    strip.hoveredIndex = slot.index;
                else if (strip.hoveredIndex === slot.index)
                    strip.hoveredIndex = -1;
            }

            readonly property real distance: Math.abs(slot.index - view.centerIndex)
            readonly property real leftOffset: strip.restingOffset(slot.index - view.leftIndex)
            readonly property real rightOffset: strip.restingOffset(slot.index - view.leftIndex - 1)
            readonly property real cardCenter: view.width / 2
                + slot.leftOffset + (slot.rightOffset - slot.leftOffset) * view.progress

            width: strip.midW
            height: view.height
            z: -slot.distance

            Item {
                id: cardFrame

                x: view.contentX + slot.cardCenter - slot.x - width / 2
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: slot.hovered ? -3 : 0
                scale: slot.pressed ? 1 - 4 / Math.max(1, width) : (slot.hovered ? 1 + strip.hoverGrow / Math.max(1, width) : 1)
                width: strip.tierValue(strip.cardWidths, slot.distance)
                height: strip.tierValue(strip.cardHeights, slot.distance)

                HoverHandler {
                    id: cardHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: cardTap
                    onTapped: {
                        strip.interacted();
                        if (slot.isCurrent) {
                            strip.noteOrigin(cardFrame);
                            strip.chosen(slot.path);
                        } else {
                            strip.selectIndex(slot.index);
                        }
                    }
                }

                Behavior on anchors.verticalCenterOffset {
                    enabled: !strip.syncing
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }

                Behavior on scale {
                    enabled: !strip.syncing
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }

                ClippingRectangle {
                    id: card
                    anchors.fill: parent
                    radius: strip.tierValue(strip.cardRadii, slot.distance)
                    color: Matus.Theming.surfaceContainerLowest
                    opacity: slot.hovered ? 1 : strip.tierValue(strip.cardOpacities, slot.distance)

                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        visible: img.status !== Image.Ready
                        text: slot.isVideo ? "movie" : "wallpaper"
                        font.pixelSize: Math.round(card.height * 0.22)
                        color: Qt.alpha(Theme.text, 0.22)
                    }

                    Image {
                        id: img
                        property bool fallbackTried: false
                        anchors.fill: parent
                        source: {
                            if (!fallbackTried && slot.thumb !== "")
                                return "file://" + slot.thumb;
                            return slot.isVideo ? "" : "file://" + slot.path;
                        }
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        sourceSize: strip.decodeSize
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        onStatusChanged: {
                            if (status === Image.Error && !fallbackTried && !slot.isVideo && slot.thumb !== "") {
                                fallbackTried = true;
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        width: liveLbl.implicitWidth + 12
                        height: 20
                        radius: 10
                        color: Matus.Theming.primaryContainer
                        visible: slot.isVideo

                        Text {
                            id: liveLbl
                            anchors.centerIn: parent
                            text: "LIVE"
                            color: Matus.Theming.primaryContainerOn
                            font.family: "Google Sans Flex"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.variableAxes: ({ "wght": 520, "wdth": 100 })
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.text
                        opacity: slot.pressed ? 0.12 : (slot.hovered ? 0.06 : 0)
                        Behavior on opacity { NumberAnimation { duration: 110 } }
                    }
                }

                // Subtle specular frame on hero card, accent ring when currently applied
                Rectangle {
                    anchors.fill: parent
                    radius: card.radius
                    color: "transparent"
                    border.width: slot.isApplied ? 2 : 1
                    border.color: slot.isApplied ? Theme.accent : Qt.alpha(Theme.text, 0.14)
                    opacity: Math.max(0, 1 - slot.distance)
                    visible: opacity > 0.01
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    width: 26
                    height: 26
                    radius: 13
                    color: Theme.accent
                    scale: slot.isApplied ? 1 : 0.4
                    opacity: slot.isApplied ? 1 : 0
                    visible: opacity > 0.01

                    Behavior on scale {
                        enabled: !strip.syncing
                        Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
                    }
                    Behavior on opacity {
                        enabled: !strip.syncing
                        NumberAnimation { duration: 130 }
                    }

                    Matus.MatusIcon {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "check"
                        font.pixelSize: 15
                        color: Theme.onAccent
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: 10
                    width: 26
                    height: 26
                    radius: 13
                    color: Matus.Theming.primaryContainer
                    visible: slot.temp

                    Matus.MatusIcon {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "hourglass_top"
                        fill: 1
                        font.pixelSize: 15
                        color: Matus.Theming.primaryContainerOn
                    }
                }
            }
        }
    }

    HoverHandler {
        id: stripHover
    }

    WheelHandler {
        property real accum: 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const delta = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y)
                ? event.angleDelta.x
                : event.angleDelta.y;
            accum += delta;
            if (Math.abs(accum) >= 60) {
                strip.step(accum < 0 ? 1 : -1);
                accum = 0;
            }
            event.accepted = true;
        }
    }

    // Subtle edge gradient fade matching the canvas background
    Rectangle {
        anchors.left: parent.left
        anchors.top: view.top
        anchors.bottom: view.bottom
        width: 28
        visible: view.visible
        z: 10
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: strip.edgeFadeColor }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.top: view.top
        anchors.bottom: view.bottom
        width: 28
        visible: view.visible
        z: 10
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: strip.edgeFadeColor }
        }
    }

    Column {
        id: emptyState
        anchors.centerIn: parent
        spacing: 10
        visible: !strip.model || strip.model.count === 0

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 48
            height: 48
            radius: 24
            color: Matus.Theming.surfaceContainerHigh

            Matus.MatusIcon {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: strip.live ? "movie" : "wallpaper"
                font.pixelSize: 22
                color: Theme.accent
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: strip.live ? "No live wallpapers found" : "No wallpapers match"
            font.family: "Google Sans Flex"
            font.pixelSize: 14
            font.weight: Font.Medium
            color: Theme.text
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: strip.live
                ? "Try switching to All or adding mp4 / webm files"
                : "Try a different search or folder"
            font.family: "Google Sans Flex"
            font.pixelSize: 12
            color: Matus.Theming.surfaceVariantOn
        }
    }
}
