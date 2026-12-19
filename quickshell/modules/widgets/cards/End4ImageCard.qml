import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell.Io
import Quickshell.Widgets
import "../../../"
import "../../../modules/common"
import "../../"
import "../"

// Authentic end-4pc M3 Image Card + CustomImage widget:
// Supports 1x1, 1x2, 1x3, 2x2, 2x3 + custom file/GIF/drop + M3 shape mask (rounded, cookie4, cookie12, gem, circle) + fit/fill + opacity + shadow.
Item {
    id: root
    property bool nativeBackground: true

    property bool active: true
    property bool interactive: true
    property bool onDesktop: false
    property string tileId: "end4Image"

    readonly property var opts: WidgetStore.cardOptions(root.tileId)
    readonly property string sizeMode: String(opts.sizeMode || "1x2")
    readonly property string customPath: String(opts.customPath || "")
    readonly property string shapeMode: String(opts.shapeMode || "rounded")
    readonly property string fitMode: String(opts.fitMode || "fill")
    readonly property real opacityLevel: Math.max(0.2, Math.min(1.0, Number(opts.opacityLevel !== undefined ? opts.opacityLevel : 1.0)))
    readonly property bool showShadow: opts.showShadow !== false
    readonly property bool resizing: resizeHandle.resizing

    property bool dropHover: false
    readonly property string wallpaperPath: (typeof WidgetTelemetry !== "undefined") ? WidgetTelemetry.wallpaperPath : ""

    readonly property string configuredWallpaper: {
        const bg = (Config.options && Config.options.background && Config.options.background.wallpaperPath)
            ? String(Config.options.background.wallpaperPath)
            : "";
        if (bg === "" || /\.(mp4|webm|mkv|avi|mov)$/i.test(bg)) return "";
        return bg;
    }

    readonly property string effectivePath: customPath !== ""
        ? customPath
        : (wallpaperPath !== "" ? wallpaperPath : configuredWallpaper)
    readonly property bool isAnimatedGif: /\.gif$/i.test(effectivePath)
    readonly property string sourceUri: effectivePath !== "" ? ("file://" + encodeURI(effectivePath)) : ""

    onActiveChanged: {
        if (active && typeof WidgetTelemetry !== "undefined" && WidgetTelemetry.wallpaperPath === "") {
            WidgetTelemetry.refreshEnvironment();
        }
    }

    function acceptDrop(drop) {
        if (drop.hasUrls && drop.urls.length > 0) {
            const cleanPath = decodeURIComponent(String(drop.urls[0]).replace(/^file:\/\//, ""));
            const ext = cleanPath.split(".").pop().toLowerCase();
            if (["png", "jpg", "jpeg", "webp", "avif", "bmp", "gif", "tiff", "tif", "svg"].indexOf(ext) !== -1) {
                WidgetStore.setCardOption(root.tileId, "customPath", cleanPath);
            }
        }
        root.dropHover = false;
    }

    HoverHandler { id: cardHover }

    // Shadow layer (follows rounded rectangle or ExpressiveShape!)
    Item {
        id: shadowSource
        anchors.fill: parent
        visible: false
        opacity: root.opacityLevel

        Rectangle {
            anchors.fill: parent
            radius: root.shapeMode === "circle" ? Math.min(width, height) / 2 : WidgetStore.s(28)
            color: Theme.m3.primary_container ?? Theme.colors.card_bg
            visible: root.shapeMode === "rounded" || root.shapeMode === "circle"
        }

        ExpressiveShape {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            shape: root.shapeMode
            color: Theme.m3.primary_container ?? Theme.colors.card_bg
            visible: root.shapeMode !== "rounded" && root.shapeMode !== "circle"
        }
    }

    MultiEffect {
        anchors.fill: shadowSource
        source: shadowSource
        visible: root.nativeBackground && root.onDesktop && root.showShadow && root.visible && width > 1 && height > 1
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, 0.45)
        shadowBlur: 0.72
        shadowVerticalOffset: WidgetStore.s(4)
        autoPaddingEnabled: true
    }

    // Shaped container & background fill
    Item {
        id: photoClip
        anchors.fill: parent
        opacity: root.opacityLevel
        readonly property bool needsPolygonMask: root.shapeMode !== "rounded" && root.shapeMode !== "circle"

        layer.enabled: needsPolygonMask && width > 1 && height > 1
        layer.smooth: true
        layer.textureSize: Qt.size(
            Math.max(1, Math.round(width * WidgetStore.qtScale)),
            Math.max(1, Math.round(height * WidgetStore.qtScale))
        )
        layer.effect: OpacityMask {
            maskSource: Item {
                width: photoClip.width
                height: photoClip.height

                ExpressiveShape {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, parent.height)
                    height: width
                    shape: root.shapeMode
                    color: "#ffffff"
                    visible: photoClip.needsPolygonMask
                }
            }
        }

        Rectangle {
            id: photoContentBox
            anchors.fill: parent
            radius: root.shapeMode === "circle" ? Math.min(width, height) / 2 : (root.shapeMode === "rounded" ? WidgetStore.s(28) : 0)
            color: root.nativeBackground ? (Theme.m3.primary_container ?? Theme.colors.card_bg) : "transparent"
            clip: !photoClip.needsPolygonMask
        }

        Image {
            id: photoImg
            anchors.fill: parent
            source: (photoClip.needsPolygonMask && !root.isAnimatedGif) ? root.sourceUri : ""
            fillMode: root.fitMode === "fit" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            sourceSize: Qt.size(
                Math.min(480, Math.max(96, Math.round(width * WidgetStore.qtScale))),
                Math.min(480, Math.max(64, Math.round(height * WidgetStore.qtScale)))
            )
            visible: !root.isAnimatedGif && status === Image.Ready && photoClip.needsPolygonMask
        }

        Loader {
            id: clippedPhotoLoader
            anchors.fill: parent
            active: !photoClip.needsPolygonMask && !root.isAnimatedGif && root.sourceUri !== ""
            sourceComponent: Component {
                ClippingRectangle {
                    anchors.fill: parent
                    radius: photoContentBox.radius
                    color: "transparent"
                    readonly property int imgStatus: clippedPhoto.status
                    Image {
                        id: clippedPhoto
                        anchors.fill: parent
                        source: root.sourceUri
                        fillMode: root.fitMode === "fit" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        smooth: true
                        sourceSize: photoImg.sourceSize
                    }
                }
            }
        }

        AnimatedImage {
            id: animImg
            anchors.fill: parent
            source: root.isAnimatedGif ? root.sourceUri : ""
            fillMode: root.fitMode === "fit" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            playing: root.active && root.isAnimatedGif
            paused: !root.active
            visible: root.isAnimatedGif && status === AnimatedImage.Ready
        }

        MaterialSymbol {
            anchors.centerIn: parent
            iconSize: WidgetStore.si(42)
            text: root.dropHover ? "download" : "image"
            fill: root.dropHover ? 1 : 0
            color: root.dropHover
                ? (Theme.m3.primary ?? Theme.accent)
                : (Theme.m3.on_primary_container ?? Theme.colors.text_primary)
            visible: (root.isAnimatedGif
                ? animImg.status !== AnimatedImage.Ready
                : (photoClip.needsPolygonMask
                    ? photoImg.status !== Image.Ready
                    : (!clippedPhotoLoader.item || clippedPhotoLoader.item.imgStatus !== Image.Ready))) || root.dropHover
        }

        DropArea {
            anchors.fill: parent
            keys: ["text/uri-list"]
            onEntered: (drag) => {
                drag.accept(Qt.CopyAction);
                root.dropHover = true;
            }
            onExited: root.dropHover = false
            onDropped: (drop) => root.acceptDrop(drop)
        }
    }

    End4ResizeHandle {
        id: resizeHandle
        tileId: root.tileId
        hoverActive: cardHover.hovered
        enabledHandle: root.onDesktop && root.interactive
        currentMode: root.sizeMode
        snapModes: ["1x1", "1x2", "1x3", "2x2", "2x3"]
        strokeColor: "#ffffff"
    }
}
