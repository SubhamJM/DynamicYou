pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import qs

Item {
    id: root

    required property var context
    property bool previewMode: false
    property string screenName: ""
    property bool leaving: false
    property bool recordingActive: false
    property var notifModel: null
    property bool dndEnabled: false

    signal toggleDndRequested()
    signal dismissNotificationRequested(int index, var notifObj)
    signal clearNotificationsRequested()
    signal closePreviewRequested()

    readonly property int recedeDuration: 160
    readonly property int settleDuration: 170

    property real presence: 0
    readonly property real arrival: presence
    readonly property int presenceTarget: root.leaving ? 0 : 1

    Behavior on presence {
        NumberAnimation {
            duration: root.presenceTarget > 0 ? root.settleDuration : root.recedeDuration
            easing.type: root.presenceTarget > 0 ? Easing.OutCubic : Easing.InCubic
        }
    }

    readonly property string wallpaperPath: LockConfig.desktopWallpaper
    readonly property bool videoWallpaper: /\.(mp4|webm|mkv|mov)$/i.test(root.wallpaperPath)
    readonly property bool gifWallpaper: /\.gif$/i.test(root.wallpaperPath)
    readonly property string wallpaperSource: {
        const p = root.wallpaperPath;
        if (!p) return "";
        return (p.startsWith("file://") || p.startsWith("/")) ? (p.startsWith("file://") ? p : "file://" + p) : p;
    }
    readonly property bool hasWallpaper: root.wallpaperSource !== ""
    readonly property bool playsVideo: root.hasWallpaper && root.videoWallpaper
    readonly property bool playsGif: root.hasWallpaper && root.gifWallpaper
    readonly property bool wallpaperReady: playsVideo || playsGif || wallpaper.status === Image.Ready

    function focusPassword(): void {
        Qt.callLater(() => stage.focusPassword());
    }

    function submit(): void {
        if (root.context.currentText.length > 0 && !root.context.unlockInProgress) {
            root.context.tryUnlock();
        }
    }

    Component.onCompleted: {
        Sys.hold("lockscreen", true, 1200);
        WeatherSource.ensure();
        root.presence = Qt.binding(() => root.presenceTarget);
        root.focusPassword();
    }

    Component.onDestruction: {
        Sys.hold("lockscreen", false, 0);
    }

    Connections {
        target: root.context
        function onShouldReFocus(): void { root.focusPassword(); }
    }

    focus: true

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (root.context.currentText.length > 0) {
                root.context.clearText();
            } else if (root.previewMode) {
                root.closePreviewRequested();
            }
            event.accepted = true;
        }
    }

    // Immediate guaranteed-opaque deep base (zero desktop bleed-through)
    Rectangle {
        anchors.fill: parent
        color: LockPalette.base
    }

    // Downscaled async wallpaper decode (prevents multi-second stalls on huge PNGs)
    Item {
        id: scenery
        anchors.fill: parent
        opacity: root.wallpaperReady ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 240 } }

        Image {
            id: wallpaper
            anchors.fill: parent
            visible: !root.playsVideo && !root.playsGif
            source: root.hasWallpaper && !root.playsVideo && !root.playsGif ? root.wallpaperSource : ""
            sourceSize.width: Math.min(2560, Math.ceil(root.width * Screen.devicePixelRatio))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
        }

        Loader {
            anchors.fill: parent
            active: root.playsGif
            sourceComponent: AnimatedImage {
                source: root.wallpaperSource
                fillMode: Image.PreserveAspectCrop
                cache: true
                playing: true
            }
        }

        Loader {
            id: videoBackdropLoader
            anchors.fill: parent
            active: root.playsVideo
            source: root.playsVideo ? Qt.resolvedUrl("IrisVideoBackdrop.qml") : ""
            onLoaded: if (item) item.videoSource = root.wallpaperSource
        }
        Binding {
            when: videoBackdropLoader.item !== null
            target: videoBackdropLoader.item
            property: "videoSource"
            value: root.wallpaperSource
        }
    }

    // Fast lightweight scrim + soft depth gradient
    Rectangle {
        anchors.fill: parent
        opacity: root.presence
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(LockPalette.base, 0.22) }
            GradientStop { position: 0.5; color: Qt.alpha(LockPalette.surface, 0.36) }
            GradientStop { position: 1.0; color: Qt.alpha(LockPalette.base, 0.62) }
        }
    }

    // Clicking empty backdrop returns focus straight to the password capsule
    MouseArea {
        anchors.fill: parent
        onClicked: root.focusPassword()
    }

    // Caelestia 3-Column Bento Cards Stage (appears immediately)
    LockCardsStage {
        id: stage
        anchors.fill: parent
        opacity: root.arrival
        transform: Translate { y: Math.round(8 * (1 - root.arrival)) }
        context: root.context
        previewMode: root.previewMode
        recordingActive: root.recordingActive
        notifModel: root.notifModel
        dndEnabled: root.dndEnabled
        onSubmitted: root.submit()
        onToggleDndRequested: root.toggleDndRequested()
        onDismissNotificationRequested: (index, notifObj) => root.dismissNotificationRequested(index, notifObj)
        onClearNotificationsRequested: root.clearNotificationsRequested()
        onClosePreviewRequested: root.closePreviewRequested()
    }
}
