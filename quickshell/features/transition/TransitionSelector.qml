pragma ComponentBehavior: Bound

import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl
import "../../modules/SkwdTransitions.js" as Skwd

FocusScope {
    id: transModule
    focus: true
    Layout.fillWidth: true
    Layout.fillHeight: true

    readonly property var catalog: (Theme.skwdCatalog && Theme.skwdCatalog.length > 0)
        ? Theme.skwdCatalog
        : Skwd.families
    readonly property string currentShader: Prefs.wallTransitionShader || Theme.activeTransition || "crossfade"
    readonly property string currentFamily: Skwd.familyFor(currentShader, catalog)
    readonly property var activeFamilyObj: Skwd.familyItem(currentFamily, catalog)
    readonly property var familyShaders: activeFamilyObj && activeFamilyObj.shaders ? activeFamilyObj.shaders : []
    readonly property int studioPresetMs: Skwd.shaderDurationMs(currentShader, catalog)

    readonly property color cAccent: Theme.accent
    readonly property color cOnAccent: Theme.onAccent
    readonly property color cText: Theme.colors.text_primary ?? Theme.text
    readonly property color cSubtext: Matus.Theming.surfaceVariantOn
    readonly property color cCard: Theme.glassLow
    readonly property color cCardHover: Theme.glassHigh
    readonly property color cSelected: Qt.alpha(Theme.accent, 0.20)

    Component.onCompleted: Theme.refreshSkwdCatalog()

    function selectFamily(key: string): void {
        if (key === "random") {
            Theme.setWallpaperTransition("random")
            return
        }
        if (transModule.currentFamily === key) return
        const fam = Skwd.familyItem(key, transModule.catalog)
        const defId = (fam && fam.shaders && fam.shaders.length > 0) ? fam.shaders[0].id : "crossfade"
        Theme.setWallpaperTransition(defId)
    }

    function stepFamily(delta: int): void {
        const list = transModule.catalog
        if (!list || list.length === 0) return
        let idx = 0
        for (let i = 0; i < list.length; i++) {
            if (list[i].key === transModule.currentFamily) { idx = i; break }
        }
        const next = (idx + delta + list.length) % list.length
        transModule.selectFamily(list[next].key)
    }

    Keys.onEscapePressed: event => {
        if (typeof root !== "undefined") {
            if (root.canNavigateBack) root.navigateBack()
            else root.openUtility("settings", false, true)
        }
        event.accepted = true
    }
    Keys.onLeftPressed: event => { transModule.stepFamily(-1); event.accepted = true }
    Keys.onRightPressed: event => { transModule.stepFamily(1); event.accepted = true }
    Keys.onReturnPressed: event => {
        if (Prefs.wallTransitionEnabled) {
            Theme.testWallpaperTransition(transModule.currentShader)
            if (typeof root !== "undefined") root.collapseToIdle()
        }
        event.accepted = true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 10
        anchors.bottomMargin: 12
        spacing: 10

        // Header Row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    text: "Skwd Transitions"
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    font.hintingPreference: Font.PreferNoHinting
                    renderType: Text.QtRendering
                    color: transModule.cText
                }

                Text {
                    text: Prefs.wallTransitionEnabled
                        ? (Skwd.shaderLabel(transModule.currentShader, transModule.catalog)
                            + " · " + ((Prefs.wallTransitionPresetTiming && transModule.studioPresetMs > 0)
                                ? (transModule.studioPresetMs + " ms preset")
                                : (Prefs.wallTransitionDurationMs + " ms"))
                            + " · " + Prefs.wallTransitionFps + " FPS")
                        : "Transitions disabled (instant swap)"
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 11
                    font.hintingPreference: Font.PreferNoHinting
                    renderType: Text.QtRendering
                    color: transModule.cSubtext
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            // Enable/Disable toggle pill (32dp)
            Rectangle {
                Layout.preferredWidth: toggleRow.implicitWidth + 18
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, togglePointer.containsPress, Prefs.wallTransitionEnabled)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: Prefs.wallTransitionEnabled ? transModule.cSelected : transModule.cCard
                border.width: 1
                border.color: Prefs.wallTransitionEnabled ? transModule.cAccent : Qt.alpha(transModule.cText, 0.10)

                RowLayout {
                    id: toggleRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: Prefs.wallTransitionEnabled ? "animation" : "block"
                        font.family: Matus.Theming.fontFamilyIcon
                        font.pixelSize: 15
                        renderType: Text.NativeRendering
                        color: Prefs.wallTransitionEnabled ? transModule.cAccent : transModule.cSubtext
                    }
                    Text {
                        text: Prefs.wallTransitionEnabled ? "On" : "Off"
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.hintingPreference: Font.PreferNoHinting
                        renderType: Text.QtRendering
                        color: Prefs.wallTransitionEnabled ? transModule.cAccent : transModule.cSubtext
                    }
                }
                MouseArea {
                    id: togglePointer
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Prefs.wallTransitionEnabled = !Prefs.wallTransitionEnabled
                }
            }

            // Test live transition button (32dp, high-contrast primary)
            Rectangle {
                Layout.preferredWidth: testRow.implicitWidth + 20
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, testMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: Prefs.wallTransitionEnabled
                    ? (testMa.containsMouse ? Qt.lighter(transModule.cAccent, 1.08) : transModule.cAccent)
                    : transModule.cCard
                opacity: Prefs.wallTransitionEnabled ? 1.0 : 0.45

                RowLayout {
                    id: testRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: "play_arrow"
                        font.family: Matus.Theming.fontFamilyIcon
                        font.pixelSize: 16
                        font.variableAxes: ({ "FILL": 1 })
                        renderType: Text.NativeRendering
                        color: Prefs.wallTransitionEnabled ? transModule.cOnAccent : transModule.cSubtext
                    }
                    Text {
                        text: "Test"
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.hintingPreference: Font.PreferNoHinting
                        renderType: Text.QtRendering
                        color: Prefs.wallTransitionEnabled ? transModule.cOnAccent : transModule.cSubtext
                    }
                }
                MouseArea {
                    id: testMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: Prefs.wallTransitionEnabled
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Theme.testWallpaperTransition(transModule.currentShader)
                        if (typeof root !== "undefined") root.collapseToIdle()
                    }
                }
            }

            // Settings jump button (32dp circle)
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, settingsMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: settingsMa.containsMouse ? transModule.cCardHover : transModule.cCard
                Text {
                    anchors.centerIn: parent
                    text: "tune"
                    font.family: Matus.Theming.fontFamilyIcon
                    font.pixelSize: 16
                    renderType: Text.NativeRendering
                    color: transModule.cText
                }
                MouseArea {
                    id: settingsMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (typeof root !== "undefined") {
                            if (root.canNavigateBack) root.navigateBack()
                            else if (typeof root.openUtility === "function") root.openUtility("settings", false, true)
                        }
                    }
                }
            }
        }

        // Tier 1: 7 Skwd Transition Families + Instant (balanced 4x2 grid)
        GridLayout {
            id: familyGrid
            Layout.fillWidth: true
            columns: 4
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: transModule.catalog.concat([{
                    key: "none",
                    label: "Instant",
                    icon: "block",
                    description: "Switch immediately with no animation.",
                    shaders: []
                }])
                delegate: Rectangle {
                    id: famTile
                    required property var modelData
                    readonly property bool isNone: modelData.key === "none"
                    readonly property bool active: isNone
                        ? !Prefs.wallTransitionEnabled
                        : (Prefs.wallTransitionEnabled && transModule.currentFamily === modelData.key)
                    readonly property int count: modelData.shaders ? modelData.shaders.length : 0

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 58
                    radius: 12
                    color: famTile.active
                        ? transModule.cSelected
                        : (famMa.containsMouse ? transModule.cCardHover : transModule.cCard)
                    border.width: famTile.active ? 1.5 : 1
                    border.color: famTile.active ? transModule.cAccent : Qt.alpha(transModule.cText, 0.08)

                    Behavior on color { ColorAnimation { duration: 130 } }
                    Behavior on border.color { ColorAnimation { duration: 130 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 9
                            color: famTile.active ? transModule.cAccent : Qt.alpha(transModule.cAccent, 0.14)

                            Text {
                                anchors.centerIn: parent
                                text: famTile.modelData.icon || Skwd.familyIcon(famTile.modelData.key)
                                font.family: Matus.Theming.fontFamilyIcon
                                font.pixelSize: 16
                                font.variableAxes: famTile.active ? ({ "FILL": 1 }) : ({})
                                renderType: Text.NativeRendering
                                color: famTile.active ? transModule.cOnAccent : transModule.cAccent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                text: famTile.modelData.label || famTile.modelData.key
                                font.family: Matus.Theming.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                font.hintingPreference: Font.PreferNoHinting
                                renderType: Text.QtRendering
                                color: famTile.active ? transModule.cAccent : transModule.cText
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: famTile.isNone ? "No animation" : (famTile.count === 1 ? "Auto pick" : (famTile.count + " presets"))
                                font.family: Matus.Theming.fontFamily
                                font.pixelSize: 10
                                font.hintingPreference: Font.PreferNoHinting
                                renderType: Text.QtRendering
                                color: transModule.cSubtext
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    MouseArea {
                        id: famMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (famTile.isNone) {
                                Prefs.wallTransitionEnabled = false
                            } else {
                                Prefs.wallTransitionEnabled = true
                                transModule.selectFamily(famTile.modelData.key)
                            }
                        }
                    }
                }
            }
        }

        // Tier 2: Shader Presets within Selected Family
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: transModule.cCard
            border.width: 1
            border.color: Qt.alpha(transModule.cText, 0.08)
            clip: true
            opacity: Prefs.wallTransitionEnabled ? 1.0 : 0.45

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: (transModule.activeFamilyObj?.label || transModule.currentFamily) + " shaders"
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.hintingPreference: Font.PreferNoHinting
                        renderType: Text.QtRendering
                        color: transModule.cText
                    }
                    Text {
                        text: transModule.activeFamilyObj?.description || ""
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 11
                        font.hintingPreference: Font.PreferNoHinting
                        renderType: Text.QtRendering
                        color: transModule.cSubtext
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: shaderFlow.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Flow {
                        id: shaderFlow
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: transModule.familyShaders
                            delegate: Rectangle {
                                id: chip
                                required property var modelData
                                readonly property bool selected: transModule.currentShader === modelData.id
                                implicitWidth: chipLabel.implicitWidth + 20
                                height: 30
                                radius: ButtonShape.radius(height, chipMa.containsPress, chip.selected)
                                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                color: chip.selected
                                    ? transModule.cAccent
                                    : (chipMa.containsMouse ? transModule.cCardHover : Qt.alpha(transModule.cText, 0.06))

                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: chipLabel
                                    anchors.centerIn: parent
                                    text: chip.modelData.duration_ms > 0
                                        ? (chip.modelData.label + " · " + (chip.modelData.duration_ms / 1000).toFixed(1) + "s")
                                        : chip.modelData.label
                                    font.family: Matus.Theming.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    font.hintingPreference: Font.PreferNoHinting
                                    renderType: Text.QtRendering
                                    color: chip.selected ? transModule.cOnAccent : transModule.cText
                                }

                                MouseArea {
                                    id: chipMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Prefs.wallTransitionEnabled = true
                                        Theme.setWallpaperTransition(chip.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom Tuning Strip: Duration + FPS + Studio Timing
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 10
            opacity: Prefs.wallTransitionEnabled ? 1.0 : 0.45

            Text {
                text: "Duration"
                font.family: Matus.Theming.fontFamily
                font.pixelSize: 12
                font.hintingPreference: Font.PreferNoHinting
                renderType: Text.QtRendering
                color: transModule.cSubtext
            }

            MatusCtrl.MatusSlider {
                Layout.fillWidth: true
                trackHeight: 16
                handleHeight: 24
                iconClickable: false
                icon: ""
                value: Math.max(0, Math.min(1, (Prefs.wallTransitionDurationMs - 200) / (2500 - 200)))
                onMoved: val => {
                    Prefs.wallTransitionDurationMs = Math.round((200 + val * (2500 - 200)) / 50) * 50
                }
            }

            Text {
                Layout.preferredWidth: 50
                horizontalAlignment: Text.AlignRight
                text: Prefs.wallTransitionDurationMs + "ms"
                font.family: Matus.Theming.fontFamilyMono
                font.pixelSize: 11
                renderType: Text.QtRendering
                color: transModule.cText
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 16
                color: Qt.alpha(transModule.cText, 0.14)
            }

            Row {
                spacing: 4
                Repeater {
                    model: [60, 120, 144]
                    delegate: Rectangle {
                        required property int modelData
                        readonly property bool activeFps: Prefs.wallTransitionFps === modelData
                        width: 38
                        height: 30
                        radius: 10
                        color: activeFps ? transModule.cAccent : transModule.cCard
                        Text {
                            anchors.centerIn: parent
                            text: String(parent.modelData)
                            font.family: Matus.Theming.fontFamilyMono
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            renderType: Text.QtRendering
                            color: parent.activeFps ? transModule.cOnAccent : transModule.cText
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Prefs.wallTransitionFps = parent.modelData
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: studioTimingLbl.implicitWidth + 16
                Layout.preferredHeight: 30
                radius: 10
                color: Prefs.wallTransitionPresetTiming ? transModule.cSelected : transModule.cCard
                border.width: 1
                border.color: Prefs.wallTransitionPresetTiming ? transModule.cAccent : Qt.alpha(transModule.cText, 0.08)
                Text {
                    id: studioTimingLbl
                    anchors.centerIn: parent
                    text: "Studio timing"
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.hintingPreference: Font.PreferNoHinting
                    renderType: Text.QtRendering
                    color: Prefs.wallTransitionPresetTiming ? transModule.cAccent : transModule.cSubtext
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Prefs.wallTransitionPresetTiming = !Prefs.wallTransitionPresetTiming
                }
            }
        }
    }
}
