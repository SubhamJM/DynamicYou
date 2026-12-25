pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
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

    function focusPassword(): void {
        Qt.callLater(() => stage.focusPassword());
    }

    function submit(): void {
        if (root.context.currentText.length > 0 && !root.context.unlockInProgress) {
            root.context.tryUnlock();
        }
    }

    Component.onCompleted: {
        WeatherSource.ensure();
        root.presence = Qt.binding(() => root.presenceTarget);
        root.focusPassword();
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

    Rectangle {
        anchors.fill: parent
        color: "#211f2a"
    }
    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("mountain-dusk.jpg")
        sourceSize.width: 1440
        fillMode: Image.PreserveAspectCrop
        scale: 1.1 + 0.035 * (1 - root.arrival)
        asynchronous: true
        cache: false
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.8
            blurMax: 32
            autoPaddingEnabled: false
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint("#490f0e18", Qt.alpha(LockPalette.sky, 0.08)) }
            GradientStop { position: 0.46; color: "#690f0e18" }
            GradientStop { position: 1; color: "#bc0b0b12" }
        }
    }

    // Clicking empty backdrop returns focus straight to the password capsule
    MouseArea {
        anchors.fill: parent
        onClicked: root.focusPassword()
    }

    LockCardsStage {
        id: stage
        anchors.fill: parent
        opacity: root.arrival
        scale: 0.972 + 0.028 * root.arrival
        transform: Translate { y: (root.leaving ? -18 : 10) * (1 - root.arrival) }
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
