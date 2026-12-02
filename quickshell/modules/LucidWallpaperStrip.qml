import QtQuick
import QtQuick.Window
import qs.luciddocks
import Quickshell.Widgets
import qs
import qs.lucidui

Item {
    id: strip

    property var model: null
    property int heroW: Theme.dp(340)
    property int heroH: Theme.dp(211)
    property int midW: Theme.dp(238)
    property int midH: Theme.dp(148)
    property int smallW: Theme.dp(150)
    property int smallH: Theme.dp(93)
    property int tinyW: Theme.dp(100)
    property int tinyH: Theme.dp(62)
    property int itemGap: Theme.dp(10)
    property int hoveredIndex: -1
    readonly property int hoverGrow: Theme.dp(6)
    property int currentIndex: -1
    // the wallpaper actually in use
    property string appliedPath: ""
    // the Live tab: the same picker over the videos
    property bool live: false
    property real stableHeight: height
    readonly property real rowHeight: strip.heroH + Theme.dp(62)
    // the hero card at the screen's own density: every tier is drawn from it
    readonly property size decodeSize: Qt.size(Math.ceil(strip.heroW * Math.max(1, Screen.devicePixelRatio)), Math.ceil(strip.heroH * Math.max(1, Screen.devicePixelRatio)))
    // Settings -> Theme -> Strip: neighbours shown on each side
    readonly property int sides: Prefs.wallpaperStripSides === 3 ? 3 : 2

    property int previewInterval: 300
    property string pendingPreviewPath: ""
    property bool syncing: false

    // where the card the user picked sits, as fractions of the window (-1 when
    // it is not known); the "from the chosen card" transition grows from there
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

    // arrow keys: one card along, and (for the styles laid out in rows) one row over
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

    // Resting card centers, measured from the hero. Interpolating between
    // adjacent layouts keeps every gap steady while both cards change size.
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
    readonly property var cardRadii: [Theme.shapeXl, Theme.shapeLg, Theme.shapeMd, Theme.shapeSm]
    readonly property var cardOpacities: [1, 0.64, 0.36, 0.22]

    function emitPreview() {
        if (strip.pendingPreviewPath === "")
            return;

        // the transition can grow from the card being previewed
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
        anchors.top: parent.top
        anchors.topMargin: Math.max(0, (strip.stableHeight - strip.rowHeight) / 2)
        height: strip.heroH + Theme.dp(24)
        orientation: ListView.Horizontal
        spacing: strip.itemGap
        clip: true
        interactive: true
        boundsBehavior: Flickable.StopAtBounds
        model: strip.model
        currentIndex: -1
        readonly property real pitch: strip.midW + spacing
        readonly property real sideInset: Math.max(0, (width - strip.midW) / 2)
        readonly property real centerIndex: Math.max(0, Math.min(count - 1,
            (contentX - originX + sideInset) / pitch))
        readonly property int leftIndex: Math.floor(centerIndex)
        readonly property real progress: centerIndex - leftIndex

        leftMargin: sideInset
        rightMargin: sideInset
        flickDeceleration: 3000
        visible: count > 0
        cacheBuffer: strip.heroW * 6

        function centerOnSelection(animated: bool): void {
            if (strip.currentIndex < 0 || strip.currentIndex >= count) {
                scrollAnimation.stop();
                return;
            }
            const destination = originX + strip.currentIndex * pitch - sideInset;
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
            duration: Theme.ms(230)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.easeEmphasizedDecel
        }

        delegate: Item {
            id: slot

            required property string path
            required property string name
            required property string thumb
            required property bool temp
            required property int index
            readonly property Item visualCard: cardFrame

            readonly property bool isCurrent: strip.currentIndex === slot.index
            readonly property bool isApplied: strip.appliedPath !== "" && strip.appliedPath === slot.path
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

            // Keep ListView's layout fixed. Only the card inside each slot moves.
            width: strip.midW
            height: view.height
            z: -slot.distance

            Item {
                id: cardFrame

                x: view.contentX + slot.cardCenter - slot.x - width / 2
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: slot.hovered ? -Theme.dp(4) : 0
                scale: slot.pressed ? 1 - 4 / width : (slot.hovered ? 1 + strip.hoverGrow / width : 1)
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
                    NumberAnimation {
                        duration: Theme.durShort
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on scale {
                    enabled: !strip.syncing
                    NumberAnimation {
                        duration: Theme.durShort
                        easing.type: Easing.OutCubic
                    }
                }

                ClippingRectangle {
                    id: card

                    anchors.fill: parent
                    radius: strip.tierValue(strip.cardRadii, slot.distance)
                    color: Theme.bgTile
                    opacity: slot.hovered ? 1 : strip.tierValue(strip.cardOpacities, slot.distance)

                    // the small copy decodes in a millisecond, so it is read in step and
                    // is up on the card's first frame; an original still waiting for
                    // one stays off the gui thread
                    Image {
                        anchors.fill: parent
                        // a video has no picture of its own until its thumbnail is cut; asked of
                        // the file, since the model can change tab a moment before strip.live does
                        source: slot.thumb !== "" ? "file://" + slot.thumb : /\.(mp4|webm|mkv|mov|m4v)$/i.test(slot.path) ? "" : "file://" + slot.path
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: slot.thumb === ""
                        cache: true
                        sourceSize: strip.decodeSize
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: Theme.dp(8)
                        width: Theme.dp(50)
                        height: Theme.dp(22)
                        radius: height / 2
                        color: Theme.accent
                        visible: /\.(mp4|webm|mkv|mov|m4v)$/i.test(slot.path)

                        Text {
                            anchors.centerIn: parent
                            text: "LIVE"
                            color: Theme.onAccent
                            font.family: "Google Sans Flex"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.variableAxes: ({ "wght": 480, "wdth": 100 })
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.text
                        opacity: slot.pressed ? Theme.statePressed : (slot.hovered ? Theme.stateHover : 0)

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durShort
                            }

                        }

                    }

                }

                // Subtle accent outline locked 1:1 to cardFrame geometry, offset, and hover scale
                Rectangle {
                    anchors.fill: parent
                    radius: card.radius
                    color: "transparent"
                    border.width: 1.5
                    border.color: slot.isApplied ? Theme.accent : Qt.alpha(Theme.text, 0.22)
                    opacity: Math.max(0, 1 - slot.distance)
                    visible: opacity > 0
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Theme.dp(10)
                    width: Theme.dp(26)
                    height: Theme.dp(26)
                    radius: width / 2
                    color: Theme.accent
                    scale: slot.isApplied ? 1 : 0.4

                    Behavior on scale {
                        enabled: !strip.syncing
                        NumberAnimation {
                            duration: Theme.durFastSpatial
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.curveDefaultSpatial
                        }
                    }
                    opacity: slot.isApplied ? 1 : 0
                    visible: opacity > 0.01

                    Text {
                        anchors.centerIn: parent
                        text: "check"
                        color: Theme.onAccent
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        font.hintingPreference: Font.PreferNoHinting
                        font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        antialiasing: true
                        smooth: true
                    }

                    Behavior on opacity {
                        enabled: !strip.syncing
                        NumberAnimation {
                            duration: Theme.durShort
                        }
                    }
                }

                // set from outside the folder, from lumen say: in the strip only while
                // it is the wallpaper, and this says so
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: Theme.dp(10)
                    width: Theme.dp(26)
                    height: Theme.dp(26)
                    radius: width / 2
                    color: Theme.secondaryContainer
                    visible: slot.temp

                    Icon {
                        anchors.centerIn: parent
                        name: "hourglass_top"
                        size: Theme.dp(16)
                        fill: 1
                        color: Theme.fgSecondaryContainer
                    }

                }
            }


        }

    }

    HoverHandler {
        id: stripHover
    }

    Item {
        id: caption

        anchors.top: view.bottom
        anchors.topMargin: Theme.dp(12)
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.dp(26)
        visible: view.visible

        Row {
            id: capRow

            readonly property int at: strip.hoveredIndex >= 0 ? strip.hoveredIndex : strip.currentIndex
            readonly property var entry: strip.model && capRow.at >= 0 && capRow.at < strip.model.count ? strip.model.get(capRow.at) : null

            anchors.centerIn: parent
            spacing: Theme.dp(10)

            Text {
                id: capName

                anchors.verticalCenter: parent.verticalCenter
                text: capRow.entry ? capRow.entry.name : ""
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Medium
                font.variableAxes: ({ "wght": 460, "wdth": 100 })
                font.hintingPreference: Font.PreferNoHinting
                renderType: Text.QtRendering
                antialiasing: true
                smooth: true
                elide: Text.ElideRight
                width: Math.min(capMetrics.width + Theme.dp(4), Math.max(0, strip.width - Theme.dp(220)))

                TextMetrics {
                    id: capMetrics

                    font: capName.font
                    text: capName.text
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: appliedLabel.implicitWidth + Theme.dp(16)
                height: Theme.dp(22)
                radius: Theme.shapeFull
                color: Theme.accent
                visible: capRow.entry !== null && strip.appliedPath !== "" && strip.appliedPath === capRow.entry.path

                Text {
                    id: appliedLabel

                    anchors.centerIn: parent
                    text: I18n.tr("On the desktop")
                    color: Theme.onAccent
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.variableAxes: ({ "wght": 460, "wdth": 100 })
                    font.hintingPreference: Font.PreferNoHinting
                    renderType: Text.QtRendering
                    antialiasing: true
                    smooth: true
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: strip.model && strip.model.count > 0 ? (capRow.at + 1) + " / " + strip.model.count : ""
                color: Theme.subtextDim
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                font.weight: Font.Medium
                font.variableAxes: ({ "wght": 500, "wdth": 100 })
                font.features: ({ "tnum": 1 })
                font.hintingPreference: Font.PreferNoHinting
                renderType: Text.QtRendering
                antialiasing: true
                smooth: true
            }

        }

    }

    Column {
        id: emptyState

        anchors.top: parent.top
        anchors.topMargin: Math.max(0, (strip.stableHeight - emptyState.implicitHeight) / 2)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.dp(12)
        visible: !strip.model || strip.model.count === 0

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Theme.dp(58)
            height: Theme.dp(58)
            radius: Theme.shapeXl
            color: Theme.withBlur(Theme.surfaceHigh)

            Icon {
                anchors.centerIn: parent
                name: strip.live ? "movie" : "wallpaper"
                size: Theme.dp(28)
                color: Theme.primary
            }

        }

        LText {
            anchors.horizontalCenter: parent.horizontalCenter
            role: "titleMedium"
            text: strip.live ? I18n.tr("No videos in this folder") : I18n.tr("No wallpapers in this folder")
            color: Theme.text
        }

        LText {
            anchors.horizontalCenter: parent.horizontalCenter
            role: "bodyMedium"
            text: strip.live ? I18n.tr("Drop mp4, webm or mkv files into the theme's wallpaper folder and they show up here.") : I18n.tr("Drop images into the theme's wallpaper folder and they show up here.")
            color: Theme.subtextDim
        }

    }

}
