import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../"
import "../"
import "../matusnip" as Matus
import "WidgetCatalog.js" as Catalog

// Borderless Matushell + Zenith Floating Horizontal Widget Shelf
PanelWindow {
    id: root

    property var notchRoot: null
    readonly property bool requestedOpen: WidgetStore.sidebarOpen

    // Obsidian notch-matched palette (identical to Theme.colors.bg / notch shell)
    readonly property color colSurface: Theme.colors.bg
    readonly property color colTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color colTrackBg: Qt.alpha(Theme.text, 0.055)
    readonly property color colTrackFocus: Qt.alpha(Theme.text, 0.085)
    readonly property color colHoverBg: Qt.alpha(Theme.text, 0.09)
    readonly property color colSelection: Qt.alpha(Theme.accent, 0.16)
    readonly property color colText: Theme.text
    readonly property color colTextMuted: Theme.subtext
    readonly property color colPrimary: Theme.accent
    readonly property color colOnPrimary: Theme.onAccent
    readonly property color colDanger: Theme.error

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

    readonly property real edgeMargin: 16
    readonly property real shelfWidth: Math.round(Math.min(1260, Math.max(680, width - edgeMargin * 2)))
    readonly property real shelfHeight: 284

    property bool panelPresented: false
    property bool presentationOpen: false
    property real revealProgress: 0
    property string retainedScreenName: ""
    property string activeSource: "all"
    property string searchQuery: ""

    readonly property var targetScreen: {
        const focusedName = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor)
            ? String(Hyprland.focusedMonitor.name || "")
            : "";
        const want = retainedScreenName || focusedName;
        for (let i = 0; i < Quickshell.screens.length; i++) {
            if (String(Quickshell.screens[i].name) === want) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function animateReveal() {
        revealAnim.stop();
        const target = presentationOpen ? 1 : 0;
        if (revealProgress === target) {
            if (!presentationOpen) finishClosing();
            return;
        }
        revealAnim.from = revealProgress;
        revealAnim.to = target;
        revealAnim.duration = Math.round((presentationOpen ? 260 : 190) * Math.abs(target - revealProgress));
        revealAnim.easing.bezierCurve = presentationOpen
            ? [0.16, 1.0, 0.3, 1.0, 1, 1]
            : [0.25, 0.85, 0.35, 1.0, 1, 1];
        revealAnim.start();
    }

    function openPresentation() {
        if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor) {
            retainedScreenName = String(Hyprland.focusedMonitor.name || "");
        } else if (Quickshell.screens.length > 0) {
            retainedScreenName = String(Quickshell.screens[0].name || "");
        }
        panelPresented = true;
        presentationOpen = true;
        animateReveal();
    }

    function beginClosing() {
        if (WidgetDragSession.active) WidgetDragSession.cancel();
        if (drawerLoader.item && typeof drawerLoader.item.closeContextMenu === "function") {
            drawerLoader.item.closeContextMenu();
        }
        presentationOpen = false;
        animateReveal();
    }

    function finishClosing() {
        if (requestedOpen) return;
        revealAnim.stop();
        revealProgress = 0;
        panelPresented = false;
        root.searchQuery = "";
        if (typeof searchBox !== "undefined") searchBox.text = "";
    }

    function containsWindowPoint(winX, winY) {
        if (!panelPresented || revealProgress <= 0.02) return false;
        const topEdge = shelfFrame.y + shelfTranslate.y;
        return winX >= shelfFrame.x
            && winX <= shelfFrame.x + shelfFrame.width
            && winY >= topEdge
            && winY <= topEdge + shelfFrame.height;
    }

    function scrollDrawer(fraction) {
        if (drawerLoader.item) drawerLoader.item.scrollToFraction(fraction);
        return "OK";
    }

    onRequestedOpenChanged: {
        if (requestedOpen) openPresentation();
        else beginClosing();
    }

    Connections {
        target: WidgetDragSession
        function onPresentationActiveChanged() {
            if (WidgetDragSession.presentationActive && root.requestedOpen) {
                WidgetStore.closeSidebar();
            }
        }
    }

    Component.onCompleted: {
        if (requestedOpen) openPresentation();
    }

    visible: root.panelPresented
    screen: targetScreen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-widget-sidebar"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: requestedOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Item { id: emptyMask; width: 0; height: 0 }

    mask: Region {
        item: root.panelPresented ? interactionItem : emptyMask
    }

    NumberAnimation {
        id: revealAnim
        target: root
        property: "revealProgress"
        easing.type: Easing.BezierSpline
        onFinished: {
            if (!root.presentationOpen) root.finishClosing();
        }
    }

    Item {
        id: interactionItem
        anchors.fill: parent
        visible: root.panelPresented
        focus: root.requestedOpen

        Keys.onEscapePressed: {
            if (drawerLoader.item && drawerLoader.item.menuTileId !== "") {
                drawerLoader.item.closeContextMenu();
            } else if (root.searchQuery !== "") {
                root.searchQuery = "";
                searchBox.text = "";
            } else if (WidgetDragSession.active) {
                WidgetDragSession.cancel();
            } else {
                WidgetStore.closeSidebar();
            }
        }
        Keys.onLeftPressed: { if (drawerLoader.item) drawerLoader.item.scrollBy(-240); }
        Keys.onRightPressed: { if (drawerLoader.item) drawerLoader.item.scrollBy(240); }

        // Click outside shelf dismisses it (or closes open tile menu first)
        MouseArea {
            anchors.fill: parent
            enabled: root.requestedOpen && !WidgetDragSession.active
            onClicked: {
                if (drawerLoader.item && drawerLoader.item.menuTileId !== "") {
                    drawerLoader.item.closeContextMenu();
                } else {
                    WidgetStore.closeSidebar();
                }
            }
        }

        // Bottom-Centered Floating Borderless Shelf Frame
        Item {
            id: shelfFrame
            x: Math.round((root.width - width) / 2)
            y: Math.round(root.height - height - 16)
            width: root.shelfWidth
            height: root.shelfHeight
            opacity: Math.max(0, Math.min(1, root.revealProgress * 1.6))

            transform: Translate {
                id: shelfTranslate
                y: Math.round((root.shelfHeight + 28) * (1.0 - root.revealProgress))
            }

            // Dedicated shadow layer (no text inside FBO)
            Rectangle {
                anchors.fill: parent
                radius: 18
                color: root.colSurface
                layer.enabled: root.panelPresented && width > 1 && height > 1
                layer.smooth: true
                layer.textureSize: Qt.size(
                    Math.max(1, Math.round(width * WidgetStore.qtScale)),
                    Math.max(1, Math.round(height * WidgetStore.qtScale))
                )
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.55)
                    shadowBlur: 0.72
                    shadowVerticalOffset: 6
                    autoPaddingEnabled: true
                }
            }

            Rectangle {
                id: shelfSurface
                anchors.fill: parent
                radius: 18
                color: root.colSurface

                // Prevent click-through to desktop backdrop
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 8

                    // --- Top Head Bar: Sliding Pill Category Tabs + Borderless Search Pill + Controls ---
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        spacing: 8

                        WLabel {
                            text: "Widget gallery"
                            font.pixelSize: 17
                            weightAxis: 500
                        }

                        Item { Layout.fillWidth: true }

                        // Borderless Search Pill
                        Rectangle {
                            Layout.preferredWidth: 248
                            Layout.preferredHeight: 32
                            radius: 9
                            color: searchBox.activeFocus ? root.colTrackFocus : root.colTrackBg
                            Behavior on color { ColorAnimation { duration: 120 } }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 13; rightMargin: 8 }
                                spacing: 7

                                WIcon {
                                    text: "search"
                                    font.pixelSize: 17
                                    filled: searchBox.activeFocus
                                    color: searchBox.activeFocus ? root.colPrimary : root.colTextMuted
                                }

                                TextInput {
                                    id: searchBox
                                    Layout.fillWidth: true
                                    color: root.colText
                                    selectionColor: root.colPrimary
                                    selectedTextColor: root.colOnPrimary
                                    font.family: "Google Sans Flex"
                                    font.pixelSize: 13
                                    font.weight: Font.Normal
                                    clip: true
                                    renderType: Text.QtRendering
                                    font.hintingPreference: Font.PreferNoHinting
                                    onTextChanged: root.searchQuery = text

                                    WLabel {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: searchBox.text === ""
                                        text: "Search widgets…"
                                        color: Qt.alpha(root.colText, 0.40)
                                        font.pixelSize: 13
                                        weightAxis: 420
                                    }
                                }

                                Matus.MatusIconButton {
                                    visible: searchBox.text !== ""
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    buttonSize: 24
                                    iconSize: 14
                                    iconName: "close"
                            Accessible.name: "Close gallery"
                            Controls.ToolTip.text: "Close gallery"
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.delay: 400
                                    flat: true
                                    iconColor: root.colTextMuted
                                    hoverIconColor: root.colText
                                    rippleColor: root.colPrimary
                                    onClicked: {
                                        searchBox.text = "";
                                        searchBox.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        // Borderless Pinned Counter Pill
                        Rectangle {
                            Layout.preferredHeight: 32
                            Layout.preferredWidth: countTxt.implicitWidth + 20
                            radius: 9
                            color: WidgetStore.desktopCardIds.length > 0
                                ? Qt.alpha(root.colPrimary, 0.14)
                                : root.colTrackBg

                            WLabel {
                                id: countTxt
                                anchors.centerIn: parent
                                text: WidgetStore.desktopCardIds.length + " pinned"
                                color: WidgetStore.desktopCardIds.length > 0 ? root.colPrimary : root.colTextMuted
                                font.pixelSize: 12
                                weightAxis: 450
                                tabular: true
                            }
                        }

                        // Circular Expressive Icon Actions (matching 36px top bar height)
                        Matus.MatusIconButton {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            buttonSize: 32
                            iconSize: 17
                            iconName: "grid_4x4"
                            Accessible.name: "Snap to grid"
                            Controls.ToolTip.text: "Snap to grid"
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.delay: 400
                            restShape: Matus.MaterialShape.Shape.Circle
                            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                            engage: Matus.MatusIconButton.Engage.Leap
                            bgColor: WidgetStore.gridSnapEnabled ? root.colPrimary : root.colTileBg
                            hoverColor: WidgetStore.gridSnapEnabled ? Qt.lighter(root.colPrimary, 1.08) : Qt.alpha(root.colPrimary, 0.20)
                            iconColor: WidgetStore.gridSnapEnabled ? root.colOnPrimary : Theme.alpha(root.colText, 0.85)
                            hoverIconColor: WidgetStore.gridSnapEnabled ? root.colOnPrimary : root.colText
                            rippleColor: WidgetStore.gridSnapEnabled ? root.colOnPrimary : root.colPrimary
                            onClicked: WidgetStore.toggleGridSnap()
                        }

                        Matus.MatusIconButton {
                            visible: WidgetStore.desktopCardIds.length > 0
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            buttonSize: 32
                            iconSize: 17
                            iconName: "layers_clear"
                            Accessible.name: "Return all widgets"
                            Controls.ToolTip.text: "Return all widgets"
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.delay: 400
                            restShape: Matus.MaterialShape.Shape.Circle
                            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                            engage: Matus.MatusIconButton.Engage.Leap
                            bgColor: Qt.alpha(root.colDanger, 0.14)
                            hoverColor: Qt.alpha(root.colDanger, 0.26)
                            iconColor: root.colDanger
                            hoverIconColor: root.colDanger
                            rippleColor: root.colDanger
                            onClicked: WidgetStore.returnAllToSidebar()
                        }

                        Matus.MatusIconButton {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            buttonSize: 32
                            iconSize: 17
                            iconName: "close"
                            restShape: Matus.MaterialShape.Shape.Circle
                            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                            engage: Matus.MatusIconButton.Engage.Leap
                            bgColor: root.colTileBg
                            hoverColor: Qt.alpha(root.colPrimary, 0.20)
                            iconColor: Theme.alpha(root.colText, 0.85)
                            hoverIconColor: root.colText
                            rippleColor: root.colPrimary
                            onClicked: WidgetStore.closeSidebar()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: tabsRow.implicitWidth + 6
                        Layout.maximumWidth: parent.width
                        Layout.preferredHeight: 38
                        radius: 11
                        color: root.colTrackBg
                        clip: true

                        Flickable {
                            id: tabsFlick
                            anchors.fill: parent
                            anchors.margins: 3
                            contentWidth: tabsRow.implicitWidth
                            contentHeight: height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            property real indX: 0
                            property real indW: 0

                            // Sliding solid accent indicator
                            Rectangle {
                                visible: tabsFlick.indW > 0
                                x: tabsFlick.indX
                                y: 0
                                width: tabsFlick.indW
                                height: tabsFlick.height
                                radius: 8
                                color: root.colPrimary

                                Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                                Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                            }

                            Row {
                                id: tabsRow
                                height: tabsFlick.height
                                spacing: 2

                                Repeater {
                                    id: tabsRep
                                    model: Catalog.sources()

                                    delegate: Item {
                                        id: tabChip
                                        required property var modelData
                                        readonly property bool selected: root.activeSource === modelData.id

                                        height: tabsFlick.height
                                        width: tabInner.implicitWidth + 22

                                        function syncIndicator() {
                                            if (selected) {
                                                tabsFlick.indX = x;
                                                tabsFlick.indW = width;
                                            }
                                        }
                                        Component.onCompleted: syncIndicator()
                                        onSelectedChanged: syncIndicator()
                                        onXChanged: syncIndicator()
                                        onWidthChanged: syncIndicator()

                                        Row {
                                            id: tabInner
                                            anchors.centerIn: parent
                                            spacing: 6

                                            WIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: tabChip.modelData.icon
                                                font.pixelSize: 15
                                                filled: tabChip.selected
                                                color: tabChip.selected
                                                    ? root.colOnPrimary
                                                    : (tabMa.containsMouse ? root.colText : root.colTextMuted)
                                                Behavior on color { ColorAnimation { duration: 110 } }
                                            }

                                            WLabel {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: tabChip.modelData.label
                                                color: tabChip.selected
                                                    ? root.colOnPrimary
                                                    : (tabMa.containsMouse ? root.colText : root.colTextMuted)
                                                font.pixelSize: 12
                                                weightAxis: tabChip.selected ? 480 : 420
                                                Behavior on color { ColorAnimation { duration: 110 } }
                                            }
                                        }

                                        MouseArea {
                                            id: tabMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.activeSource = tabChip.modelData.id
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Horizontal Showcase Strip
                    Loader {
                        id: drawerLoader
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        active: root.panelPresented
                        source: "WidgetDrawerView.qml"
                        onLoaded: {
                            item.screenName = Qt.binding(() => root.screen ? String(root.screen.name) : "");
                            item.active = Qt.binding(() => root.panelPresented);
                            item.sourceFilter = Qt.binding(() => root.activeSource);
                            item.searchQuery = Qt.binding(() => root.searchQuery);
                            item.notchRoot = Qt.binding(() => root.notchRoot);
                            item.sidebarContainsFn = (wx, wy) => root.containsWindowPoint(wx, wy);
                            item.overlayHost = interactionItem;
                        }
                    }
                }
            }
        }
    }
}
