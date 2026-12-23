import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls as Controls
import "../../"
import "../../services"
import "../"
import "../matusnip" as Matus
import "./cards"
import "WidgetCatalog.js" as Catalog

// Unified borderless Matushell + Zenith options panel for all widget sources
Item {
    id: root

    property string tileId: ""
    property bool onDesktop: true
    property string screenName: ""
    property var notchRoot: null
    property real availableHeight: WidgetStore.s(700)
    signal closed()
    readonly property int currentWorkspaceId: HyprlandData.activeWorkspace?.id ?? -1
    onCurrentWorkspaceIdChanged: root.closed()

    readonly property var def: root.tileId !== "" ? Catalog.definitionFor(root.tileId) : null
    readonly property string sourceTitle: def && def.source ? Catalog.sourceLabel(def.source) : "Widget"
    readonly property var opts: root.tileId !== "" ? WidgetStore.cardOptions(root.tileId) : ({})
    readonly property var sizeModes: (def && Array.isArray(def.sizeModes)) ? def.sizeModes : []
    readonly property string currentSize: String(opts.sizeMode || (sizeModes.length > 0 ? sizeModes[0] : ""))
    readonly property bool pinned: root.tileId !== "" && WidgetStore.isPinned(root.tileId)

    property string page: "Widget"
    onPageChanged: if (m3Flick) m3Flick.contentY = 0
    onTileIdChanged: { page = "Widget"; if (m3Flick) m3Flick.contentY = 0; }
    readonly property string family: def?.families?.[opts.family] ? String(opts.family) : "Iris"
    readonly property var faces: def?.families?.[family] || []
    readonly property string face: root.tileId === "inirPlayer" && family === "Iris" && currentSize === "1x1" && opts.face === "Vinyl"
        ? "Classic" : faces.includes(opts.face) ? opts.face : faces[0] || ""
    readonly property string material: String(opts.material || (def?.families ? "glass" : "original"))
    function set(key, value) { WidgetStore.setCardOption(tileId, key, value); }

    readonly property color colSurface: Theme.m3.surface_container ?? Theme.colors.card_bg
    readonly property color colTileBg: Theme.m3.surface_container_high ?? Theme.colors.hover_bg
    readonly property color colTileHover: Theme.m3.surface_container_highest ?? Theme.colors.hover_bg
    readonly property color colText: Theme.text
    readonly property color colTextMuted: Theme.subtext
    readonly property color colPrimary: Theme.accent
    readonly property color colOnPrimary: Theme.onAccent
    readonly property color colDanger: Theme.error

    component WIcon: Text {
        property bool filled: false
        property int weightAxis: 480
        font.family: Theme.fontFamilyIcon
        font.pixelSize: WidgetStore.si(15)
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
        font.pixelSize: WidgetStore.si(12)
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: root.colText
    }

    implicitWidth: WidgetStore.s(340)
    implicitHeight: Math.min(availableHeight, header.implicitHeight + m3Col.implicitHeight + actions.implicitHeight + WidgetStore.s(48))
    width: implicitWidth
    height: implicitHeight

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    function sizeLabel(mode) {
        if (root.tileId === "end4Resources") {
            return mode === "3x1" ? "Vertical" : "Horizontal";
        }
        if (root.def?.families) return ({"1x1":"Small", "1x2":"Medium", "2x2":"Large"})[mode] || mode;
        return mode.replace("x", "×");
    }

    Item {
        id: m3Card
        visible: root.tileId !== ""
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: WidgetStore.s(16)
            color: root.colSurface

            layer.enabled: m3Card.visible && width > 1 && height > 1
            layer.smooth: true
            layer.textureSize: Qt.size(
                Math.max(1, Math.round(width * 2 * WidgetStore.qtScale)),
                Math.max(1, Math.round(height * 2 * WidgetStore.qtScale))
            )
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.55)
                shadowBlur: 0.72
                shadowVerticalOffset: WidgetStore.s(6)
                autoPaddingEnabled: true
            }
        }

        ColumnLayout {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: WidgetStore.s(14)
            spacing: WidgetStore.s(8)
            RowLayout {
                Layout.fillWidth: true
                spacing: WidgetStore.s(10)

                WIcon {
                    text: root.def ? root.def.icon : "tune"
                    font.pixelSize: WidgetStore.si(20)
                    filled: true
                    color: root.colPrimary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    WLabel {
                        Layout.fillWidth: true
                        text: root.def ? root.def.name : "Widget"
                        color: root.colText
                        font.pixelSize: WidgetStore.si(14)
                        weightAxis: 480
                        elide: Text.ElideRight
                    }
                    WLabel {
                        Layout.fillWidth: true
                        text: root.def?.families ? [root.family === "Nihil" ? "NiHiL" : root.family, root.face, root.currentSize ? root.sizeLabel(root.currentSize) : ""].filter(Boolean).join(" · ") : root.sourceTitle
                        color: root.colTextMuted
                        font.pixelSize: WidgetStore.si(11)
                        weightAxis: 420
                    }
                }

                Matus.MatusIconButton {
                    Layout.preferredWidth: WidgetStore.s(32)
                    Layout.preferredHeight: WidgetStore.s(32)
                    buttonSize: WidgetStore.s(32)
                    Accessible.role: Accessible.Button
                    Accessible.name: "Reset widget settings"
                    iconSize: WidgetStore.si(15)
                    iconName: "restart_alt"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: root.colTileBg
                    hoverColor: Qt.alpha(root.colPrimary, 0.20)
                    iconColor: root.colTextMuted
                    hoverIconColor: root.colText
                    rippleColor: root.colPrimary
                    onClicked: WidgetStore.resetCardOptions(root.tileId)
                }
                Rectangle {
                    Layout.preferredWidth: WidgetStore.s(32)
                    Layout.preferredHeight: WidgetStore.s(32)
                    radius: height / 2
                    color: closeMouse.containsMouse ? root.colTileHover : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Close widget settings"
                    WIcon { anchors.centerIn: parent; text: "close" }
                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closed()
                    }
                }
            }

            M3ChipGroup {
                currentValue: root.page
                options: ["Widget", "Appearance"].map(id => ({id, label: id}))
                onPicked: val => root.page = val
            }
        }

        Flickable {
            id: m3Flick
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: header.bottom
            anchors.bottom: actions.top
            anchors.leftMargin: WidgetStore.s(14)
            anchors.rightMargin: WidgetStore.s(14)
            anchors.topMargin: WidgetStore.s(10)
            anchors.bottomMargin: WidgetStore.s(10)
            clip: true
            contentWidth: width
            contentHeight: m3Col.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }

            ColumnLayout {
                id: m3Col
                width: m3Flick.width
                spacing: WidgetStore.s(10)

                ColumnLayout {
                    visible: root.page === "Appearance"
                    Layout.fillWidth: true
                    spacing: WidgetStore.s(10)
                    ChoiceGrid {
                        title: "Background"
                        value: root.material
                        choices: (root.def?.families ? [] : ["original"]).concat(["glass","solid","tinted","blur","clear"])
                        onPicked: val => root.set("material", val)
                    }
                    ChoiceGrid {
                        visible: root.family === "Iris" && root.face === "Prism"
                        title: "Prism cut"; value: root.opts.prismCut || "Quiet"
                        choices: ["Quiet","Beam","Folder","Pocket","Archive","Smoked","Board"]
                        onPicked: val => root.set("prismCut", val)
                    }
                    ChoiceGrid {
                        visible: root.family === "Iris" && root.face === "Prism"
                        title: "Prism light"; value: root.opts.prismLight || "White"
                        choices: ["White","Spectrum"]
                        onPicked: val => root.set("prismLight", val)
                    }
                    ChoiceGrid {
                        visible: root.family === "Nihil" && root.material === "glass"
                        title: "Glass texture"; value: root.opts.texture || "Smoke"
                        choices: ["Smoke","Frost","Fluted","Prism"]
                        onPicked: val => root.set("texture", val)
                    }
                    ChoiceGrid {
                        visible: !!root.def?.families
                        title: "Text colour"; value: root.opts.inkMode || "Theme"
                        choices: ["Theme","Light","Dark"]
                        onPicked: val => root.set("inkMode", val)
                    }
                    ChoiceGrid {
                        visible: !["clear","original"].includes(root.material)
                        title: "Surface tone"; value: root.opts.tone || "Theme"
                        choices: ["Theme","Light","Dark"]
                        onPicked: val => root.set("tone", val)
                    }
                    Repeater {
                        model: [
                            {key:"grain",label:"Grain",min:0,max:200,step:5,fallback:100,shader:true},
                            {key:"shadow",label:"Shadow",min:0,max:100,step:5,fallback:0,shader:true},
                            {key:"widgetScale", label:"Size", min:50, max:200, step:5, fallback:100},
                            {key:"widgetOpacity", label:"Widget opacity", min:10,max:100,step:5,fallback:100},
                            {key:"backgroundOpacity",label:"Background opacity",min:0,max:100,step:5,fallback:100,plate:true},
                            {key:"blurStrength",label:"Blur strength",min:0,max:150,step:5,fallback:80,blur:true},
                            {key:"cornerRadius",label:"Corner radius",min:0,max:48,step:1,fallback:root.family==="Nihil"?14:22,plate:true},
                            {key:"borderWidth",label:"Outline width",min:0,max:8,step:1,fallback:root.face==="Prism"?0:1,plate:true},
                            {key:"borderOpacity",label:"Outline opacity",min:0,max:100,step:5,fallback:14,plate:true},
                            {key:"dim",label:"Dim background",min:0,max:100,step:5,fallback:0,plate:true}
                        ]
                        delegate: OptionRange {
                            required property var modelData
                            spec: modelData
                            visible: (!spec.shader || root.material !== "clear" && (root.family === "Nihil" && root.material === "glass" || root.face === "Prism")) && (!spec.plate || root.material !== "original") && (!spec.blur || ["glass","blur"].includes(root.material))
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.page === "Widget"
                    spacing: WidgetStore.s(8)
                    M3ChipGroup {
                        visible: !!root.def?.families
                        title: "Design"
                        currentValue: root.family
                        options: Object.keys(root.def?.families || {}).map(id => ({id, label: id === "Nihil" ? "NiHiL" : id}))
                        onPicked: val => WidgetStore.setCardFamily(root.tileId, val)
                    }
                    ChoiceGrid {
                        visible: root.faces.length > 1
                        title: "Form"
                        value: root.face
                        choices: root.tileId === "inirPlayer" && root.family === "Iris" && root.currentSize === "1x1"
                            ? root.faces.filter(name => name !== "Vinyl") : root.faces
                        onPicked: val => root.set("face",val)
                    }
                // Size Mode selector
                M3ChipGroup {
                    visible: root.sizeModes.length > 0
                    title: root.tileId === "end4Resources" ? "Layout" : "Widget size"
                    currentValue: root.currentSize
                    options: root.sizeModes.map(m => ({ id: m, label: root.sizeLabel(m) }))
                    onPicked: (val) => WidgetStore.setCardOption(root.tileId, "sizeMode", val)
                }

                    M3ToggleRow {
                        visible: root.tileId === "inirPlayer" && root.family === "Iris" && ["Prism","Classic"].includes(root.face)
                        icon: "lyrics"; label: "Synced lyrics"; checked: root.opts.syncedLyrics !== false
                        onToggled: root.set("syncedLyrics", !checked)
                    }
                    M3ToggleRow {
                        visible: root.tileId === "inirPlayer" && root.family === "Iris"
                        icon: "pause"
                        label: "Rest when paused"
                        checked: root.opts.restWhenPaused === true
                        onToggled: root.set("restWhenPaused", !checked)
                    }
                    Repeater {
                        model: root.tileId === "inirVitals" ? [
                            ["Cpu","Processor"],["Memory","Memory"],["Gpu","Graphics"],["Temp","CPU temperature"],["GpuTemp","GPU temperature"],["Disk","Disk"],["Labels","Labels"]
                        ] : []
                        delegate: M3ToggleRow {
                            required property var modelData
                            required property int index
                            visible: modelData[0] !== "Labels" || root.family === "Nihil"
                            icon: "monitoring"
                            label: modelData[1]
                            checked: root.opts["show"+modelData[0]] ?? (index < 3 || index === 6)
                            onToggled: root.set("show"+modelData[0], !checked)
                        }
                    }
                    ChoiceGrid {
                        visible: root.tileId === "inirVitals"
                        title: "Lead reading"
                        value: root.opts.lead || "Auto"
                        choices: ["Auto","Cpu","Memory","Gpu","Temp","GpuTemp","Disk"]
                        onPicked: val => root.set("lead", val)
                    }
                    Repeater {
                        model: root.tileId === "inirVitals" ? [
                            {key:"trackAlpha",label:"Track opacity",min:0,max:50,step:2,fallback:14},
                            {key:"fillOpacity",label:"Bar opacity",min:10,max:100,step:5,fallback:85},
                            {key:"graphFillOpacity",label:"Graph fill",min:0,max:100,step:5,fallback:30}
                        ] : []
                        delegate: OptionRange {
                            required property var modelData
                            spec: modelData
                            visible: spec.key === "graphFillOpacity" ? root.family === "Iris" && root.face === "Trend"
                                : root.family === "Nihil" || root.face === "Bars" || root.face === "Trend"
                        }
                    }
                    M3ChipGroup {
                        visible: root.tileId === "inirLyrics"
                        title: "Lyric lines"
                        currentValue: root.opts.lines || "two"
                        options: [{id:"one",label:"Current"},{id:"two",label:"Surrounding"}]
                        onPicked: val => root.set("lines",val)
                    }
                    M3ToggleRow {
                        visible: root.tileId === "inirLyrics"
                        icon: "contrast"; label: "Fade when paused"; checked: root.opts.idleFade !== false
                        onToggled: root.set("idleFade",!checked)
                    }
                    M3ToggleRow {
                        visible: root.tileId === "inirLyrics" && root.face === "Words"
                        icon: "format_color_text"; label: "Outline words"; checked: root.opts.outline !== false
                        onToggled: root.set("outline",!checked)
                    }
                // Weather & end4Weather options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "weather" || root.tileId === "end4Weather"
                    spacing: WidgetStore.s(6)

                    M3ChipGroup {
                        visible: root.tileId === "weather"
                        title: "Backdrop"
                        currentValue: String(root.opts.styleMode || "material")
                        options: [
                            { id: "material", label: "Material" },
                            { id: "glass", label: "Glass" },
                            { id: "blur", label: "Blur" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("weather", "styleMode", val)
                    }
                    M3ChipGroup {
                        title: "Units"
                        currentValue: String(root.opts.unitMode || "auto")
                        options: [
                            { id: "auto", label: "Auto" },
                            { id: "c", label: "°C" },
                            { id: "f", label: "°F" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption(root.tileId, "unitMode", val)
                    }
                }

                // Matushell Media options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "media"
                    spacing: WidgetStore.s(6)

                    M3ToggleRow {
                        icon: "album"
                        label: "Album Cover"
                        checked: root.opts.showArt !== false
                        onToggled: WidgetStore.setCardOption("media", "showArt", !(root.opts.showArt !== false))
                    }
                    M3ToggleRow {
                        icon: "radio_button_checked"
                        label: "Playback label"
                        checked: root.opts.showBadge !== false
                        onToggled: WidgetStore.setCardOption("media", "showBadge", !(root.opts.showBadge !== false))
                    }
                    M3ToggleRow {
                        icon: "timer"
                        label: "Timestamps"
                        checked: root.opts.showDuration !== false
                        onToggled: WidgetStore.setCardOption("media", "showDuration", !(root.opts.showDuration !== false))
                    }
                }

                // Matushell Background Visualiser options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "bgVisualiser"
                    spacing: WidgetStore.s(6)

                    M3ChipGroup {
                        title: "Visualiser Style"
                        currentValue: String(root.opts.visStyle || "wave_outlined")
                        options: [
                            { id: "wave_outlined", label: "Outlined" },
                            { id: "wave", label: "Wave" },
                            { id: "bars", label: "Bars" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "visStyle", val)
                    }

                    M3ChipGroup {
                        title: "Palette"
                        currentValue: String(root.opts.colorMode || "inverse")
                        options: [
                            { id: "inverse", label: "Inverse" },
                            { id: "primary", label: "Primary" },
                            { id: "secondary", label: "Secondary" },
                            { id: "tertiary", label: "Tertiary" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "colorMode", val)
                    }

                    M3ChipGroup {
                        title: "Wave Height"
                        currentValue: String(Number(root.opts.heightScale !== undefined ? root.opts.heightScale : 0.42))
                        options: [
                            { id: "0.28", label: "Low" },
                            { id: "0.42", label: "Default" },
                            { id: "0.58", label: "Tall" },
                            { id: "0.74", label: "Hero" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "heightScale", Number(val))
                    }

                    M3ChipGroup {
                        title: "Bars"
                        currentValue: String(Number(root.opts.barCount || 60))
                        options: [
                            { id: "32", label: "32" },
                            { id: "48", label: "48" },
                            { id: "60", label: "60" },
                            { id: "80", label: "80" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "barCount", Number(val))
                    }

                    M3ChipGroup {
                        visible: String(root.opts.visStyle || "wave_outlined") === "bars"
                        title: "Bar Rounding"
                        currentValue: String(Number(root.opts.rounding !== undefined ? root.opts.rounding : 6))
                        options: [
                            { id: "0", label: "Flat" },
                            { id: "4", label: "4px" },
                            { id: "8", label: "8px" },
                            { id: "14", label: "Pill" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "rounding", Number(val))
                    }

                    M3ChipGroup {
                        visible: String(root.opts.visStyle || "wave_outlined") === "bars"
                        title: "Bar Spacing"
                        currentValue: String(Number(root.opts.spacing !== undefined ? root.opts.spacing : 4))
                        options: [
                            { id: "0", label: "0px" },
                            { id: "2", label: "2px" },
                            { id: "4", label: "4px" },
                            { id: "8", label: "8px" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "spacing", Number(val))
                    }

                    M3ChipGroup {
                        title: "Gain"
                        currentValue: String(Number(root.opts.gain || 0.55))
                        options: [
                            { id: "0.35", label: "Low" },
                            { id: "0.55", label: "Mid" },
                            { id: "0.85", label: "High" },
                            { id: "1.1", label: "Max" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "gain", Number(val))
                    }

                    M3ChipGroup {
                        title: "Edge Margin"
                        currentValue: String(Number(root.opts.edgeInset !== undefined ? root.opts.edgeInset : 0))
                        options: [
                            { id: "0", label: "Full Edge" },
                            { id: "24", label: "24px" },
                            { id: "64", label: "64px" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "edgeInset", Number(val))
                    }

                    M3ChipGroup {
                        title: "Opacity"
                        currentValue: String(Number(root.opts.visOpacity !== undefined ? root.opts.visOpacity : 0.70))
                        options: [
                            { id: "0.45", label: "45%" },
                            { id: "0.7", label: "70%" },
                            { id: "0.92", label: "92%" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "visOpacity", Number(val))
                    }

                    M3ChipGroup {
                        title: "Refresh Rate"
                        currentValue: String(Number(root.opts.fps || 45))
                        options: [
                            { id: "30", label: "30 fps" },
                            { id: "45", label: "45 fps" },
                            { id: "60", label: "60 fps" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("bgVisualiser", "fps", Number(val))
                    }

                    M3ToggleRow {
                        icon: "graphic_eq"
                        label: "Always Visible (Demo Wave)"
                        checked: root.opts.alwaysVisible === true
                        onToggled: WidgetStore.setCardOption("bgVisualiser", "alwaysVisible", !(root.opts.alwaysVisible === true))
                    }
                }

                // Matushell Resources options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "resources"
                    spacing: WidgetStore.s(8)

                    M3ChipGroup {
                        title: "Backdrop"
                        currentValue: String(root.opts.styleMode || "material")
                        options: [
                            { id: "material", label: "Material" },
                            { id: "glass", label: "Glass" },
                            { id: "blur", label: "Blur" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("resources", "styleMode", val)
                    }

                    M3ChipGroup {
                        title: "Fill Style"
                        currentValue: String(root.opts.fillMode || "wave")
                        options: [
                            { id: "wave", label: "Wave" },
                            { id: "linear", label: "Linear" },
                            { id: "shape", label: "Shape" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("resources", "fillMode", val)
                    }

                    M3ToggleRow {
                        icon: "battery_full"
                        label: "Include Battery Card"
                        checked: root.opts.showBattery === true
                        onToggled: WidgetStore.setCardOption("resources", "showBattery", !(root.opts.showBattery === true))
                    }
                }

                // Matushell Usercard options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "usercard"
                    spacing: WidgetStore.s(8)

                    M3ChipGroup {
                        title: "Backdrop"
                        currentValue: String(root.opts.styleMode || "material")
                        options: [
                            { id: "material", label: "Material" },
                            { id: "glass", label: "Glass" },
                            { id: "blur", label: "Blur" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("usercard", "styleMode", val)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: WidgetStore.s(6)
                        M3ActionPill {
                            Layout.fillWidth: true
                            icon: "face"
                            label: "Choose Avatar…"
                            tonal: true
                            onTriggered: WidgetStore.pickImageOption("usercard", "customAvatar")
                        }
                        M3ActionPill {
                            visible: String(root.opts.customAvatar || "") !== ""
                            Layout.preferredWidth: WidgetStore.s(64)
                            icon: "close"
                            label: "Clear"
                            onTriggered: WidgetStore.setCardOption("usercard", "customAvatar", "")
                        }
                    }

                    RowLayout {
                        visible: root.currentSize === "2x2" || root.currentSize === "2x3"
                        Layout.fillWidth: true
                        spacing: WidgetStore.s(6)
                        M3ActionPill {
                            Layout.fillWidth: true
                            icon: "panorama"
                            label: "Choose Banner…"
                            tonal: true
                            onTriggered: WidgetStore.pickImageOption("usercard", "customBanner")
                        }
                        M3ActionPill {
                            visible: String(root.opts.customBanner || "") !== ""
                            Layout.preferredWidth: WidgetStore.s(64)
                            icon: "close"
                            label: "Clear"
                            onTriggered: WidgetStore.setCardOption("usercard", "customBanner", "")
                        }
                    }
                }

                // Matushell Image options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "image"
                    spacing: WidgetStore.s(8)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: WidgetStore.s(6)
                        M3ActionPill {
                            Layout.fillWidth: true
                            icon: "add_photo_alternate"
                            label: "Choose Image / GIF…"
                            tonal: true
                            onTriggered: WidgetStore.pickImageOption("image", "customPath")
                        }
                        M3ActionPill {
                            visible: String(root.opts.customPath || "") !== ""
                            Layout.preferredWidth: WidgetStore.s(64)
                            icon: "close"
                            label: "Reset"
                            onTriggered: WidgetStore.setCardOption("image", "customPath", "")
                        }
                    }

                    M3ChipGroup {
                        title: "Frame"
                        currentValue: String(root.opts.frameStyle || "polaroid")
                        options: [
                            { id: "polaroid", label: "Polaroid" },
                            { id: "card", label: "Card" },
                            { id: "clean", label: "Clean" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("image", "frameStyle", val)
                    }

                    M3ChipGroup {
                        title: "Fit"
                        currentValue: String(root.opts.fitMode || "fill")
                        options: [
                            { id: "fill", label: "Fill" },
                            { id: "fit", label: "Fit" },
                            { id: "crop", label: "Zoom" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("image", "fitMode", val)
                    }

                    M3ChipGroup {
                        visible: String(root.opts.fitMode || "fill") === "crop"
                        title: "Zoom"
                        currentValue: String(Number(root.opts.zoom !== undefined ? root.opts.zoom : 1.0))
                        options: [
                            { id: "1", label: "1.0×" },
                            { id: "1.3", label: "1.3×" },
                            { id: "1.7", label: "1.7×" },
                            { id: "2.2", label: "2.2×" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("image", "zoom", Number(val))
                    }

                    M3ChipGroup {
                        title: "Corners"
                        currentValue: String(Number(root.opts.roundness !== undefined ? root.opts.roundness : 12))
                        options: [
                            { id: "0", label: "0px" },
                            { id: "8", label: "8px" },
                            { id: "18", label: "18px" },
                            { id: "28", label: "28px" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("image", "roundness", Number(val))
                    }

                    M3ChipGroup {
                        title: "Opacity"
                        currentValue: String(Number(root.opts.opacityLevel !== undefined ? root.opts.opacityLevel : 1.0))
                        options: [
                            { id: "1", label: "100%" },
                            { id: "0.85", label: "85%" },
                            { id: "0.65", label: "65%" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("image", "opacityLevel", Number(val))
                    }

                    M3ToggleRow {
                        icon: "border_outer"
                        label: "Frame Outline"
                        checked: root.opts.showBorder !== false
                        onToggled: WidgetStore.setCardOption("image", "showBorder", !(root.opts.showBorder !== false))
                    }
                    M3ToggleRow {
                        visible: String(root.opts.frameStyle || "polaroid") === "polaroid"
                        icon: "subtitles"
                        label: "Filename Caption"
                        checked: root.opts.showCaption !== false
                        onToggled: WidgetStore.setCardOption("image", "showCaption", !(root.opts.showCaption !== false))
                    }
                    M3ToggleRow {
                        visible: String(root.opts.frameStyle || "polaroid") !== "card"
                        icon: "rotate_right"
                        label: "Polaroid Tilt"
                        checked: root.opts.tilted !== false
                        onToggled: WidgetStore.setCardOption("image", "tilted", !(root.opts.tilted !== false))
                    }
                }

                // end4Media options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "end4Media" && root.currentSize === "1x3"
                    spacing: WidgetStore.s(6)
                    M3ToggleRow {
                        icon: "lyrics"
                        label: "Lyrics Drawer"
                        checked: root.opts.showLyrics === true
                        onToggled: WidgetStore.setCardOption("end4Media", "showLyrics", !(root.opts.showLyrics === true))
                    }
                    M3ToggleRow {
                        icon: "title"
                        label: "Show Titles"
                        checked: root.opts.showTitles !== false
                        onToggled: WidgetStore.setCardOption("end4Media", "showTitles", !(root.opts.showTitles !== false))
                    }
                    M3ToggleRow {
                        icon: "tune"
                        label: "Show Controls"
                        checked: root.opts.showControls !== false
                        onToggled: WidgetStore.setCardOption("end4Media", "showControls", !(root.opts.showControls !== false))
                    }
                }

                // end4Resources options
                M3ChipGroup {
                    visible: root.tileId === "end4Resources"
                    title: "Third Stat Card"
                    currentValue: String(root.opts.thirdMetric || "auto")
                    options: [
                        { id: "auto", label: "Auto" },
                        { id: "battery", label: "Battery" },
                        { id: "disk", label: "Disk" }
                    ]
                    onPicked: (val) => WidgetStore.setCardOption("end4Resources", "thirdMetric", val)
                }

                // end4User options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "end4User"
                    spacing: WidgetStore.s(6)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: WidgetStore.s(6)
                        M3ActionPill {
                            Layout.fillWidth: true
                            icon: "face"
                            label: "Choose Avatar…"
                            tonal: true
                            onTriggered: WidgetStore.pickImageOption("end4User", "customAvatar")
                        }
                        M3ActionPill {
                            visible: String(root.opts.customAvatar || "") !== ""
                            Layout.preferredWidth: WidgetStore.s(64)
                            icon: "close"
                            label: "Clear"
                            onTriggered: WidgetStore.setCardOption("end4User", "customAvatar", "")
                        }
                    }

                    RowLayout {
                        visible: root.currentSize === "2x2" || root.currentSize === "2x3"
                        Layout.fillWidth: true
                        spacing: WidgetStore.s(6)
                        M3ActionPill {
                            Layout.fillWidth: true
                            icon: "panorama"
                            label: "Choose Banner…"
                            tonal: true
                            onTriggered: WidgetStore.pickImageOption("end4User", "customBanner")
                        }
                        M3ActionPill {
                            visible: String(root.opts.customBanner || "") !== ""
                            Layout.preferredWidth: WidgetStore.s(64)
                            icon: "close"
                            label: "Clear"
                            onTriggered: WidgetStore.setCardOption("end4User", "customBanner", "")
                        }
                    }

                    M3ToggleRow {
                        visible: root.currentSize === "2x2"
                        icon: "auto_awesome"
                        label: "Weather Quip"
                        checked: root.opts.showQuip !== false
                        onToggled: WidgetStore.setCardOption("end4User", "showQuip", !(root.opts.showQuip !== false))
                    }
                    M3ToggleRow {
                        visible: root.currentSize !== "1x1"
                        icon: "schedule"
                        label: "System Uptime"
                        checked: root.opts.showUptime !== false
                        onToggled: WidgetStore.setCardOption("end4User", "showUptime", !(root.opts.showUptime !== false))
                    }
                    M3ToggleRow {
                        visible: root.currentSize === "2x2"
                        icon: "lock"
                        label: "Quick Actions"
                        checked: root.opts.showActions !== false
                        onToggled: WidgetStore.setCardOption("end4User", "showActions", !(root.opts.showActions !== false))
                    }
                }

                // end4Image options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "end4Image"
                    spacing: WidgetStore.s(8)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: WidgetStore.s(6)
                        M3ActionPill {
                            Layout.fillWidth: true
                            icon: "add_photo_alternate"
                            label: "Choose Image / GIF…"
                            tonal: true
                            onTriggered: WidgetStore.pickImageOption("end4Image", "customPath")
                        }
                        M3ActionPill {
                            visible: String(root.opts.customPath || "") !== ""
                            Layout.preferredWidth: WidgetStore.s(64)
                            icon: "close"
                            label: "Reset"
                            onTriggered: WidgetStore.setCardOption("end4Image", "customPath", "")
                        }
                    }

                    M3ChipGroup {
                        title: "Shape"
                        currentValue: String(root.opts.shapeMode || "rounded")
                        options: [
                            { id: "rounded", label: "Rounded" },
                            { id: "circle", label: "Circle" },
                            { id: "cookie", label: "Cookie" },
                            { id: "gem", label: "Gem" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("end4Image", "shapeMode", val)
                    }

                    M3ChipGroup {
                        title: "Fit"
                        currentValue: String(root.opts.fitMode || "fill")
                        options: [
                            { id: "fill", label: "Fill Crop" },
                            { id: "fit", label: "Fit Whole" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("end4Image", "fitMode", val)
                    }

                    M3ChipGroup {
                        title: "Opacity"
                        currentValue: String(Number(root.opts.opacityLevel !== undefined ? root.opts.opacityLevel : 1.0))
                        options: [
                            { id: "1", label: "100%" },
                            { id: "0.85", label: "85%" },
                            { id: "0.65", label: "65%" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("end4Image", "opacityLevel", Number(val))
                    }
                }

                // GitHub contribution options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "github"
                    spacing: WidgetStore.s(8)

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: WidgetStore.s(36)
                        radius: WidgetStore.s(18)
                        color: ghUserInput.activeFocus ? Qt.alpha(Theme.text, 0.085) : Qt.alpha(Theme.text, 0.055)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onClicked: ghUserInput.forceActiveFocus()
                        }

                        RowLayout {
                            anchors { fill: parent; leftMargin: WidgetStore.s(12); rightMargin: WidgetStore.s(7) }
                            spacing: WidgetStore.s(6)

                            WIcon { text: "alternate_email"; font.pixelSize: WidgetStore.si(14); color: ghUserInput.activeFocus ? root.colPrimary : root.colTextMuted }
                            TextInput {
                                id: ghUserInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selectByMouse: true
                                color: root.colText
                                font.family: "Google Sans Flex"
                                font.pixelSize: WidgetStore.si(12)
                                clip: true
                                renderType: Text.QtRendering
                                font.hintingPreference: Font.PreferNoHinting
                                verticalAlignment: TextInput.AlignVCenter
                                Binding {
                                    when: !ghUserInput.activeFocus
                                    target: ghUserInput
                                    property: "text"
                                    value: String(root.opts.user || "")
                                }
                                onAccepted: WidgetStore.setCardOption("github", "user", text.trim().replace(/^@/, ""))
                                WLabel {
                                    visible: parent.text === ""
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "GitHub username"
                                    color: Qt.alpha(root.colText, 0.42)
                                    font.pixelSize: WidgetStore.si(12)
                                    weightAxis: 420
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: WidgetStore.s(42)
                                Layout.preferredHeight: WidgetStore.s(22)
                                radius: WidgetStore.s(11)
                                color: root.colPrimary
                                WLabel {
                                    anchors.centerIn: parent
                                    text: "Set"
                                    color: root.colOnPrimary
                                    font.pixelSize: WidgetStore.si(10.5)
                                    weightAxis: 470
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ghUserInput.accepted()
                                }
                            }
                        }
                    }

                    M3ChipGroup {
                        title: "Heatmap Palette"
                        currentValue: String(root.opts.colorMode || "accent")
                        options: [
                            { id: "accent", label: "Shell Accent" },
                            { id: "github", label: "GitHub Green" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("github", "colorMode", val)
                    }
                }

                // Nothing Greeting options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "nothingGreeting"
                    spacing: WidgetStore.s(6)

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: WidgetStore.s(36)
                        radius: WidgetStore.s(18)
                        color: greetNameInput.activeFocus ? Qt.alpha(Theme.text, 0.085) : Qt.alpha(Theme.text, 0.055)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onClicked: greetNameInput.forceActiveFocus()
                        }

                        RowLayout {
                            anchors { fill: parent; leftMargin: WidgetStore.s(12); rightMargin: WidgetStore.s(7) }
                            spacing: WidgetStore.s(6)

                            WIcon { text: "badge"; font.pixelSize: WidgetStore.si(14); color: greetNameInput.activeFocus ? root.colPrimary : root.colTextMuted }
                            TextInput {
                                id: greetNameInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selectByMouse: true
                                color: root.colText
                                font.family: "Google Sans Flex"
                                font.pixelSize: WidgetStore.si(12)
                                clip: true
                                renderType: Text.QtRendering
                                font.hintingPreference: Font.PreferNoHinting
                                verticalAlignment: TextInput.AlignVCenter
                                Binding {
                                    when: !greetNameInput.activeFocus
                                    target: greetNameInput
                                    property: "text"
                                    value: String(root.opts.customName || "")
                                }
                                onAccepted: WidgetStore.setCardOption("nothingGreeting", "customName", text.trim())
                                WLabel {
                                    visible: parent.text === ""
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "Display name (default user)"
                                    color: Qt.alpha(root.colText, 0.42)
                                    font.pixelSize: WidgetStore.si(12)
                                    weightAxis: 420
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: WidgetStore.s(42)
                                Layout.preferredHeight: WidgetStore.s(22)
                                radius: WidgetStore.s(11)
                                color: root.colPrimary
                                WLabel {
                                    anchors.centerIn: parent
                                    text: "Set"
                                    color: root.colOnPrimary
                                    font.pixelSize: WidgetStore.si(10.5)
                                    weightAxis: 470
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: greetNameInput.accepted()
                                }
                            }
                        }
                    }

                    M3ToggleRow {
                        icon: "schedule"
                        label: "24-Hour Clock"
                        checked: root.opts.use24h !== false
                        onToggled: WidgetStore.setCardOption("nothingGreeting", "use24h", !(root.opts.use24h !== false))
                    }
                    M3ToggleRow {
                        icon: "blur_on"
                        label: "Blinking Colon"
                        checked: root.opts.blinkColon !== false
                        onToggled: WidgetStore.setCardOption("nothingGreeting", "blinkColon", !(root.opts.blinkColon !== false))
                    }
                    M3ToggleRow {
                        icon: "partly_cloudy_day"
                        label: "Weather Meta"
                        checked: root.opts.showWeatherMeta !== false
                        onToggled: WidgetStore.setCardOption("nothingGreeting", "showWeatherMeta", !(root.opts.showWeatherMeta !== false))
                    }
                }

                // Nothing Resources 1x1 metric switch
                M3ChipGroup {
                    visible: root.tileId === "nothingResources" && root.currentSize === "1x1"
                    title: "Single Ring Metric"
                    currentValue: String(root.opts.singleMetric || "cpu")
                    options: [
                        { id: "cpu", label: "CPU %" },
                        { id: "ram", label: "RAM %" }
                    ]
                    onPicked: (val) => WidgetStore.setCardOption("nothingResources", "singleMetric", val)
                }

                // Nothing Player toggles
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "nothingPlayer"
                    spacing: WidgetStore.s(6)

                    M3ToggleRow {
                        icon: "album"
                        label: "Spin Vinyl Art"
                        checked: root.opts.spinArt !== false
                        onToggled: WidgetStore.setCardOption("nothingPlayer", "spinArt", !(root.opts.spinArt !== false))
                    }
                    M3ToggleRow {
                        icon: "grain"
                        label: "Dot-Matrix Cover"
                        checked: root.opts.dotMatrixArt !== false
                        onToggled: WidgetStore.setCardOption("nothingPlayer", "dotMatrixArt", !(root.opts.dotMatrixArt !== false))
                    }
                }

                // Nothing Glyph shared accent style
                M3ChipGroup {
                    visible: root.tileId.indexOf("nothing") === 0
                    title: "Nothing Accent"
                    currentValue: String(root.opts.accentMode || "glyph")
                    options: [
                        { id: "glyph", label: "Nothing Red" },
                        { id: "shell", label: "Shell Accent" }
                    ]
                    onPicked: (val) => WidgetStore.setCardOption(root.tileId, "accentMode", val)
                }

                // Dynamic You Clock / Music / Network / Storage options
                M3ChipGroup {
                    visible: root.tileId === "time"
                    title: "Clock Face"
                    currentValue: WidgetStore.clockStyle
                    options: [
                        { id: "cookie", label: "Cookie" },
                        { id: "digital", label: "Digital" }
                    ]
                    onPicked: (val) => {
                        if (WidgetStore.clockStyle !== val) WidgetStore.toggleClockStyle();
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.tileId === "music"
                    spacing: WidgetStore.s(8)

                    M3ChipGroup {
                        title: "Display Style"
                        currentValue: WidgetStore.musicStyle
                        options: [
                            { id: "sticker", label: "Sticker (OG)" },
                            { id: "card", label: "Card" }
                        ]
                        onPicked: (val) => {
                            if (WidgetStore.musicStyle !== val) WidgetStore.toggleMusicStyle();
                        }
                    }

                    M3ChipGroup {
                        visible: WidgetStore.musicStyle === "sticker"
                        title: "Song Name Tag"
                        currentValue: String(root.opts.tagMode || "always")
                        options: [
                            { id: "always", label: "Always" },
                            { id: "hover", label: "On Hover" },
                            { id: "off", label: "Hidden" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("music", "tagMode", val)
                    }

                    M3ChipGroup {
                        title: "Lyrics Size"
                        currentValue: String(root.opts.textScale || "md")
                        options: [
                            { id: "sm", label: "Compact" },
                            { id: "md", label: "Default" },
                            { id: "lg", label: "Large" }
                        ]
                        onPicked: (val) => WidgetStore.setCardOption("music", "textScale", val)
                    }

                    M3ToggleRow {
                        icon: "animation"
                        label: "Word-by-Word Bounce"
                        checked: root.opts.wordByWord !== false
                        onToggled: WidgetStore.setCardOption("music", "wordByWord", !(root.opts.wordByWord !== false))
                    }

                    M3ToggleRow {
                        icon: "pause_circle"
                        label: "Dim When Paused"
                        checked: root.opts.dimPaused !== false
                        onToggled: WidgetStore.setCardOption("music", "dimPaused", !(root.opts.dimPaused !== false))
                    }

                    M3ActionPill {
                        Layout.fillWidth: true
                        icon: "refresh"
                        label: "Refresh Lyrics"
                        tonal: true
                        onTriggered: LyricsService.retrySearch()
                    }
                }

                M3ActionPill {
                    visible: root.tileId === "network" && (WidgetTelemetry.netInterfaces || []).length > 0
                    Layout.fillWidth: true
                    icon: "swap_horiz"
                    label: "Cycle Network Interface"
                    tonal: true
                    onTriggered: {
                        const list = (WidgetTelemetry.netInterfaces || []).map(i => i.name);
                        list.push("__all__");
                        const cur = WidgetStore.preferredNetInterface || WidgetTelemetry.defaultInterface || list[0];
                        const idx = list.indexOf(cur);
                        WidgetStore.setPreferredNetInterface(list[(idx + 1) % list.length]);
                    }
                }

                M3ActionPill {
                    visible: root.tileId === "storage" && (WidgetTelemetry.disks || []).length > 1
                    Layout.fillWidth: true
                    icon: "hard_drive"
                    label: "Cycle Disk Device"
                    tonal: true
                    onTriggered: {
                        const devs = (WidgetTelemetry.disks || []).map(d => d.device);
                        const cur = WidgetStore.preferredDiskDevice || devs[0];
                        const idx = devs.indexOf(cur);
                        WidgetStore.setPreferredDiskDevice(devs[(idx + 1) % devs.length]);
                    }
                }

                // Drop Shadow option (resizable expressive & dot-matrix cards)
                M3ToggleRow {
                    visible: root.tileId.indexOf("end4") === 0 || root.tileId.indexOf("nothing") === 0 || root.tileId === "github"
                    icon: "shadow"
                    label: "Drop Shadow"
                    checked: root.opts.showShadow !== false
                    onToggled: WidgetStore.setCardOption(root.tileId, "showShadow", !(root.opts.showShadow !== false))
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.alpha(Theme.text, 0.06)
                }

                }

            }
        }

        RowLayout {
            id: actions
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: WidgetStore.s(14)
            Layout.fillWidth: true
            spacing: WidgetStore.s(8)

            M3ActionPill {
                Layout.fillWidth: true
                icon: root.pinned ? "dock_to_left" : "pin_drop"
                label: root.pinned ? "Move to sidebar" : "Pin to desktop"
                onTriggered: {
                    const id = root.tileId;
                    root.closed();
                    WidgetStore.togglePin(id, root.screenName);
                }
            }

            M3ActionPill {
                visible: WidgetStore.desktopCardIds.length > 1
                Layout.fillWidth: true
                icon: "move_down"
                label: "Return all"
                danger: true
                onTriggered: {
                    root.closed();
                    WidgetStore.returnAllToSidebar();
                }
            }
        }
    }

    component OptionRange: ColumnLayout {
        id: range
        property var spec
        Layout.fillWidth: true
        spacing: 1
        RowLayout {
            Layout.fillWidth: true
            WLabel { Layout.fillWidth: true; text: range.spec.label }
            WLabel { text: slider.pressed ? Math.round(slider.value) : Number(root.opts[range.spec.key] ?? range.spec.fallback); color: root.colTextMuted }
        }
        Controls.Slider {
            id: slider
            Layout.fillWidth: true
            implicitHeight: WidgetStore.s(24)
            from: range.spec.min
            to: range.spec.max
            stepSize: range.spec.step
            value: Number(root.opts[range.spec.key] ?? range.spec.fallback)
            onMoved: root.set(range.spec.key, Math.round(value))
        }
    }
    component ChoiceGrid: ColumnLayout {
        id: group
        property string title
        property string value
        property var choices
        signal picked(string value)
        Layout.fillWidth: true
        spacing: WidgetStore.s(4)
        WLabel { text: group.title; color: root.colTextMuted }
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            uniformCellWidths: true
            columnSpacing: 4
            rowSpacing: 4
            Repeater {
                model: group.choices
                Rectangle {
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: WidgetStore.s(32)
                    radius: WidgetStore.s(8)
                    color: group.value === modelData ? root.colPrimary : root.colTileBg
                    WLabel {
                        anchors.centerIn: parent
                        text: parent.modelData.charAt(0).toUpperCase() + parent.modelData.slice(1)
                        color: group.value === parent.modelData ? root.colOnPrimary : root.colText
                    }
                    TapHandler { onTapped: group.picked(parent.modelData) }
                }
            }
        }
    }

    component M3ChipGroup: ColumnLayout {
        id: cg
        property string title: ""
        property string currentValue: ""
        property var options: []
        signal picked(string val)

        readonly property int activeIdx: {
            for (let i = 0; i < options.length; i++) {
                if (String(options[i].id) === currentValue) return i;
            }
            return 0;
        }

        Layout.fillWidth: true
        spacing: WidgetStore.s(5)

        WLabel {
            visible: title !== ""
            text: title
            color: root.colTextMuted
            font.pixelSize: WidgetStore.si(11)
            weightAxis: 450
        }

        Rectangle {
            id: cgTrack
            Layout.fillWidth: true
            Layout.preferredHeight: WidgetStore.s(32)
            radius: WidgetStore.s(15)
            color: Qt.alpha(Theme.text, 0.055)

            readonly property real segW: (width - 6) / Math.max(1, cg.options.length)

            Rectangle {
                x: 3 + cg.activeIdx * cgTrack.segW
                y: 3
                width: cgTrack.segW
                height: parent.height - 6
                radius: ButtonShape.selected(height)
                color: root.colPrimary

                Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 3

                Repeater {
                    model: cg.options
                    Item {
                        required property var modelData
                        readonly property bool act: cg.currentValue === String(modelData.id)

                        width: cgTrack.segW
                        height: cgTrack.height - 6

                        WLabel {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: act ? root.colOnPrimary : (cgMouse.containsMouse ? root.colText : root.colTextMuted)
                            font.pixelSize: WidgetStore.si(11)
                            weightAxis: act ? 480 : 420
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }
                        MouseArea {
                            id: cgMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cg.picked(String(modelData.id))
                        }
                    }
                }
            }
        }
    }

    component M3ActionPill: Rectangle {
        property string icon: ""
        property string label: ""
        property bool tonal: false
        property bool danger: false
        signal triggered()

        Layout.preferredHeight: WidgetStore.s(32)
        radius: ButtonShape.radius(height, actMouse.containsPress, false)
        Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
        clip: true
        color: danger
            ? Qt.alpha(root.colDanger, actMouse.containsMouse ? 0.24 : 0.14)
            : (tonal
                ? Qt.alpha(root.colPrimary, actMouse.containsMouse ? 0.22 : 0.14)
                : (actMouse.containsMouse ? Qt.lighter(root.colPrimary, 1.08) : root.colPrimary))
        scale: actMouse.pressed ? 0.97 : 1.0

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

        Matus.MatusRipple {
            id: actRipple
            anchors.fill: parent
            cornerRadius: parent.radius
            rippleColor: danger ? root.colDanger : root.colPrimary
        }

        Row {
            anchors.centerIn: parent
            spacing: WidgetStore.s(5)
            z: 2
            WIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: icon
                font.pixelSize: WidgetStore.si(15)
                color: danger ? root.colDanger : (tonal ? root.colPrimary : root.colOnPrimary)
            }
            WLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: label
                color: danger ? root.colDanger : (tonal ? root.colPrimary : root.colOnPrimary)
                font.pixelSize: WidgetStore.si(11.5)
                weightAxis: 460
            }
        }
        MouseArea {
            id: actMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => actRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: triggered()
        }
    }

    component M3ToggleRow: Rectangle {
        property string icon: ""
        property string label: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        Layout.preferredHeight: visible ? WidgetStore.s(40) : 0
        radius: WidgetStore.s(14)
        clip: true
        color: rowClick.containsMouse ? root.colTileBg : "transparent"

        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Matus.MatusRipple {
            id: toggleRipple
            anchors.fill: parent
            cornerRadius: parent.radius
            rippleColor: root.colPrimary
        }

        RowLayout {
            anchors { fill: parent; leftMargin: WidgetStore.s(10); rightMargin: WidgetStore.s(10) }
            spacing: WidgetStore.s(8)
            z: 2
            WIcon {
                text: icon
                font.pixelSize: WidgetStore.si(15)
                filled: checked
                color: checked ? root.colPrimary : root.colTextMuted
            }
            WLabel {
                Layout.fillWidth: true
                text: label
                color: root.colText
                font.pixelSize: WidgetStore.si(11.5)
                weightAxis: 430
                elide: Text.ElideRight
            }
            Rectangle {
                Layout.preferredWidth: WidgetStore.s(30)
                Layout.preferredHeight: WidgetStore.s(17)
                radius: height / 2
                color: checked ? root.colPrimary : Qt.alpha(Theme.text, 0.22)
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                Rectangle {
                    width: WidgetStore.s(11); height: width; radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: checked ? (parent.width - width - WidgetStore.s(3)) : WidgetStore.s(3)
                    color: checked ? root.colOnPrimary : "#ffffff"
                    Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                }
            }
        }
        MouseArea {
            id: rowClick
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => toggleRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: toggled()
        }
    }
}
