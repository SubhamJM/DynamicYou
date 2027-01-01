pragma ComponentBehavior: Bound
import "../../components" as Ui
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl

Rectangle {
    id: studio
    property string activePageId: "appearance"
    signal closeRequested()
    property int page: 0
    readonly property var group: StyleBook.groups[page]
    readonly property bool narrow: width < 800
    readonly property int rail: narrow ? 64 : 212
    readonly property color ink: Theme.text
    readonly property color muted: Theme.subtext
    readonly property color tile: Theme.m3.surface_container_low
    readonly property color accent: Theme.pigment
    property var original: null
    property string removal: ""
    property string notice: ""
    property string saveError: ""
    property bool saving: false
    function setPage(value) { if (value === "appearance") page = 0 }
    function close() {
        if (saving) saving = false
        else closeRequested()
    }
    function saveLook() {
        if (!StyleBook.save(nameInput.text)) {
            saveError = nameInput.text.trim() ? "That name is taken." : "Enter a name."
            return
        }
        saving = false
        page = StyleBook.groups.length - 1
        notify("Preset saved")
    }
    function notify(message) {
        notice = message
        clearNotice.restart()
    }
    function available(key) {
        switch (key) {
        case "wingColorA": case "wingColorB": case "wingColorC": return Prefs.wingPalette === "custom"
        case "wingLength": return Prefs.wingSpan === "bounded"
        case "wingGap": return Prefs.wingSpan !== "bleed"
        case "wingTips": return ["bars","mirror"].includes(Prefs.wingStyle)
        case "dockMark": return Prefs.dockShowIndicators
        case "dockZoom": return Prefs.dockMagnify
        case "dockTileShape": return Prefs.dockIconTiles
        case "dockBottomMargin": return Prefs.dockPlacement !== "attached"
        case "dockGlassBehind": return Prefs.dockGlassEnabled && Prefs.dockPlacement !== "clear"
        case "dockGlassEnabled": return Prefs.dockPlacement !== "clear"
        case "barGlassBehind": return Prefs.barGlassEnabled
        case "dynamicGlassBlur": return (Prefs.barGlassEnabled && Prefs.barGlassBehind === "compositor") || (Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "compositor")
        case "dockGlassBevel": case "dockGlassDepth": case "dockGlassIor":
        case "dockGlassDispersion": case "dockGlassBulge": case "dockGlassAdapt":
        case "dockGlassBlur": return (Prefs.barGlassEnabled && Prefs.barGlassBehind === "wallpaper") || (Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "wallpaper")
        case "dockGlassRim": return Prefs.materialEdge === "auto" && (Prefs.barGlassEnabled || Prefs.dockGlassEnabled)
        case "dockGlassTint": case "glassSaturation": return Prefs.barGlassEnabled || Prefs.dockGlassEnabled
        case "styleRound": return Prefs.styleFamily === "flex"
        default: return true
        }
    }
    function choose(key, value) {
        Prefs.set(key, value)
        if (key === "followIdentity" && value) StyleBook.applyIdentity(Theme.currentThemeName)
    }
    onPageChanged: { removal = ""; scroll.contentY = 0; intro.restart() }
    onSavingChanged: {
        if (saving) {
            saveError = ""
            nameInput.text = ""
            nameInput.forceActiveFocus()
        } else forceActiveFocus()
    }
    Component.onCompleted: { original = StyleBook.snapshot(); forceActiveFocus() }
    Timer { id: clearNotice; interval: 2200; onTriggered: studio.notice = "" }
    Keys.onEscapePressed: close()
    Keys.onPressed: event => {
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_S) {
            if (saving) saveLook()
            else saving = true
            event.accepted = true
        } else if (!saving && [Qt.Key_Down,Qt.Key_Up].includes(event.key)) {
            page = Math.max(0,Math.min(StyleBook.groups.length-1,page+(event.key===Qt.Key_Down ? 1 : -1)))
            event.accepted = true
        }
    }
    color: Theme.bg
    radius: 26
    border.color: Qt.alpha(ink,0.12)
    focus: true
    MouseArea { anchors.fill: parent; onClicked: studio.forceActiveFocus() }

    component LabelText: Matus.MatusText {
        size: 14
        color: studio.ink
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
    }
    component Glyph: Matus.MatusIcon { font.pixelSize: 19; fill: 0; color: studio.muted }
    component Action: MatusCtrl.MatusExpressiveButton {
        buttonHeight: 32
        fontWeightAxis: 400
        activeFocusOnTab: true
        Accessible.name: text
        Accessible.role: Accessible.Button
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        border.width: activeFocus ? 1 : 0
        border.color: active ? onAccentColor : accentColor
    }
    component IconAction: AbstractButton {
        id: iconAction
        required property string glyph
        implicitWidth: 32
        implicitHeight: 32
        Accessible.name: text
        ToolTip.visible: hovered
        ToolTip.delay: 550
        ToolTip.text: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: 16
            color: iconAction.hovered || iconAction.visualFocus ? Theme.m3.surface_container_high : "transparent"
        }
        contentItem: Glyph {
            text: iconAction.glyph
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: iconAction.hovered ? studio.accent : studio.ink
        }
    }
    Rectangle {
        x: studio.rail
        y: 18
        width: 1
        height: parent.height - 36
        color: Qt.alpha(studio.ink,0.09)
    }
    ColumnLayout {
        x: 14; y: 20
        width: studio.rail - 28
        height: parent.height - 40
        spacing: 14
        RowLayout {
            Layout.leftMargin: studio.narrow ? 7 : 8
            Layout.preferredHeight: 36
            spacing: 10
            Glyph { text: "palette"; color: studio.accent; font.pixelSize: 23 }
            LabelText { text: "Appearance"; size: 19; visible: !studio.narrow }
        }
        ListView {
            id: navigation
            enabled: !studio.saving
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: StyleBook.groups
            keyNavigationEnabled: false
            currentIndex: studio.page
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 150
            highlightResizeDuration: 140
            highlight: Rectangle { radius: 14; color: Theme.actionAccent }
            delegate: AbstractButton {
                id: link
                required property var modelData
                required property int index
                width: navigation.width
                height: 40
                text: modelData.title
                property bool selected: studio.page === index
                Accessible.name: text
                ToolTip.visible: hovered && studio.narrow
                ToolTip.text: text
                onClicked: studio.page = index
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    radius: 14
                    color: !link.selected && (link.hovered || link.visualFocus) ? studio.tile : "transparent"
                }
                contentItem: RowLayout {
                    spacing: 11
                    Glyph {
                        Layout.leftMargin: studio.narrow ? 4 : 9
                        text: link.modelData.icon
                        color: link.selected ? Theme.m3.on_primary : studio.muted
                    }
                    LabelText {
                        Layout.fillWidth: true
                        visible: !studio.narrow
                        text: link.text
                        color: link.selected ? Theme.m3.on_primary : studio.ink
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 7
            spacing: 9
            Rectangle { width: 18; height: 18; radius: 9; color: studio.accent }
            LabelText { visible: !studio.narrow; text: Theme.currentThemeName; color: studio.muted; size: 13; Layout.fillWidth: true }
        }
    }

    ColumnLayout {
        x: studio.rail + 22; y: 20
        width: parent.width - x - 22
        height: parent.height - 40
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            spacing: 8
            LabelText { text: studio.group.title; size: 22; Layout.fillWidth: true }
            IconAction {
                glyph: "restart_alt"
                text: "Reset this section"
                visible: studio.group.rows.length > 0
                onClicked: {
                    Prefs.resetKeys(studio.group.rows.map(r => r.key))
                    studio.notify("Section reset")
                }
            }
            Action {
                active: true
                iconName: "add"
                text: "Save preset"
                onClicked: studio.saving = true
            }
            IconAction { text: "Close"; glyph: "close"; onClicked: studio.close() }
        }
        StylePreview {
            id: preview
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(studio.height*0.255, stageHeight)
            readonly property real stageHeight: studio.group.id === "island" || studio.group.id === "identities" ? 116 : 172
            section: studio.group.id
            visible: studio.height >= 390 && studio.group.id !== "presets"
        }
        Flickable {
            id: scroll
            enabled: !studio.saving
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: controls.implicitHeight
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                active: scroll.contentHeight > scroll.height
            }
            NumberAnimation {
                id: intro
                target: controls
                property: "opacity"
                from: 0.6; to: 1; duration: 145; easing.type: Easing.OutCubic
            }
            ColumnLayout {
                id: controls
                width: scroll.width
                spacing: 10
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: form.implicitHeight + 16
                    radius: 19
                    color: studio.tile
                    visible: studio.group.rows.length > 0
                    ColumnLayout {
                        id: form
                        x: 14; y: 8; width: parent.width - 28
                        spacing: 0
                        Repeater {
                            model: studio.group.rows
                            Loader {
                                id: entry
                                required property var modelData
                                Layout.fillWidth: true
                                visible: studio.available(modelData.key)
                                active: visible
                                sourceComponent: modelData.kind === "range" ? slider : modelData.kind === "switch" ? toggle : choices
                                Component {
                                    id: slider
                                    Item {
                                        implicitHeight: 43
                                        Ui.SurfaceSlider {
                                            anchors.fill: parent
                                            label: entry.modelData.label
                                            labelWidth: studio.narrow ? 108 : 155
                                            preference: entry.modelData.key
                                            lower: entry.modelData.min
                                            upper: entry.modelData.max
                                            unit: entry.modelData.unit
                                            commitOnRelease: ["dynamicGlassBlur","glassSaturation"].includes(preference)
                                        }
                                    }
                                }
                                Component {
                                    id: toggle
                                    AbstractButton {
                                        id: toggleRow
                                        implicitHeight: 43
                                        padding: 0
                                        text: entry.modelData.label
                                        property bool selected: !!Prefs[entry.modelData.key]
                                        Accessible.role: Accessible.CheckBox
                                        Accessible.checked: selected
                                        onClicked: studio.choose(entry.modelData.key,!selected)
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        background: Rectangle { radius: 12; color: toggleRow.visualFocus ? Qt.alpha(studio.ink,0.08) : "transparent" }
                                        contentItem: RowLayout {
                                            LabelText { text: toggleRow.text; Layout.fillWidth: true }
                                            Rectangle {
                                                width: 38; height: 22; radius: 11
                                                color: toggleRow.selected ? Theme.actionAccent : Theme.m3.surface_container_highest
                                                Rectangle {
                                                    width: 16; height: 16; radius: 8; y: 3
                                                    x: toggleRow.selected ? 19 : 3
                                                    color: toggleRow.selected ? Theme.m3.on_primary : studio.muted
                                                    Behavior on x { NumberAnimation { duration: 135; easing.type: Easing.OutCubic } }
                                                }
                                            }
                                        }
                                    }
                                }
                                Component {
                                    id: choices
                                    GridLayout {
                                        id: select
                                        property bool stacked: width < 550 || entry.modelData.values.length >= 5
                                        columns: stacked ? 1 : 2
                                        rowSpacing: 5
                                        columnSpacing: 8
                                        LabelText {
                                            Layout.preferredWidth: select.stacked ? -1 : 155
                                            Layout.topMargin: select.stacked ? 7 : 0
                                            text: entry.modelData.label
                                        }
                                        GridLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: select.stacked ? 0 : 6
                                            Layout.bottomMargin: 6
                                            rowSpacing: 4; columnSpacing: 4
                                            columns: select.width < 480 && entry.modelData.values.length > 3 ? 3 : entry.modelData.values.length
                                            Repeater {
                                                model: entry.modelData.labels
                                                Action {
                                                    required property int index
                                                    required property string modelData
                                                    Layout.fillWidth: true
                                                    Layout.minimumWidth: 0
                                                    Layout.preferredWidth: 1
                                                    text: modelData
                                                    fontSize: 13
                                                    horizontalPadding: 0
                                                    Accessible.role: Accessible.RadioButton
                                                    Accessible.name: entry.modelData.label + " " + modelData
                                                    Accessible.checked: active
                                                    active: Prefs[entry.modelData.key] === entry.modelData.values[index]
                                                    onClicked: studio.choose(entry.modelData.key,entry.modelData.values[index])
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    active: ["presets","identities"].includes(studio.group.id)
                    visible: active
                    sourceComponent: gallery
                }
                LabelText {
                    visible: text !== ""
                    Layout.fillWidth: true
                    size: 13
                    color: studio.muted
                    maximumLineCount: 3
                    wrapMode: Text.Wrap
                    text: ({
                        buttons:"Try the sample buttons above. They won’t change your connections.",
                        notifications:"Replay shows a sample here. Critical alerts and alerts with actions stay visible for at least eight seconds.",
                        lock:"Depth blends the lower edge of the clock into darker parts of the image. The password field and unlock controls stay in front.",
                        identities:"These looks adjust shape, materials and motion. Your current palette stays selected.",
                        surface:"Glass adjustments are shared by the bar and dock. Dynamic blur uses HyprGlass.",
                        presets:"Presets store appearance settings locally. Switching presets keeps your current wallpaper and palette."
                    })[studio.group.id] ?? ""
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Glyph { text: "check_circle"; color: studio.accent; font.pixelSize: 16 }
            LabelText { Layout.fillWidth: true; text: studio.notice || "Changes save automatically"; size: 13; color: studio.muted }
            Action {
                text: "Undo changes"
                iconName: "undo"
                onClicked: { StyleBook.apply(studio.original); studio.notify("Restored opening settings") }
            }
        }
    }
    Component {
        id: gallery
        ColumnLayout {
            id: galleryBody
            readonly property bool personal: studio.group.id === "presets"
            readonly property var entries: personal ? StyleBook.presets : StyleBook.profiles
            spacing: 12
            Rectangle {
                visible: galleryBody.entries.length === 0
                Layout.fillWidth: true
                implicitHeight: 236
                radius: 19
                color: studio.tile
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; text: "bookmarks"; font.pixelSize: 32; color: studio.accent }
                    LabelText { anchors.horizontalCenter: parent.horizontalCenter; text: "Save your first look"; size: 18 }
                    Action { anchors.horizontalCenter: parent.horizontalCenter; text: "Save current appearance"; onClicked: studio.saving = true }
                }
            }
            ListView {
                id: carousel
                visible: galleryBody.entries.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 210
                orientation: ListView.Horizontal
                boundsBehavior: Flickable.StopAtBounds
                snapMode: ListView.SnapToItem
                spacing: 10
                clip: true
                model: galleryBody.entries
                ScrollBar.horizontal: ScrollBar {}
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    required property int index
                    width: Math.min(carousel.width,Math.max(208, (carousel.width-20)/3))
                    height: 197
                    radius: 18
                    color: studio.tile
                    readonly property var settings: modelData.settings ?? modelData.values
                    readonly property color swatch: modelData.accent ?? modelData.color
                    Rectangle {
                        x: 10; y: 10; width: parent.width-20; height: 88
                        radius: 12
                        color: Qt.tint(card.modelData.surface ?? "#111216",Qt.alpha(card.swatch,0.32))
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width-32; height: 56
                            color: card.modelData.tile ?? "#202126"
                            radius: card.settings.islandShape === "rounded" ? 6 : card.settings.islandShape === "squircle" ? 12 : 20
                            Row {
                                anchors.centerIn: parent
                                spacing: 10
                                LabelText { text: "10:08"; color: "#ededf2"; size: 15; font.family: Theme.face(card.settings.islandClock) }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 37; height: 19; radius: card.settings.buttonLook === "pop" ? 4 : 10
                                    color: card.swatch
                                }
                            }
                        }
                    }
                    LabelText { x: 14; y: 102; width: parent.width-28; text: card.modelData.name; size: 16 }
                    LabelText {
                        x: 14; y: 124; width: parent.width-28; size: 12; color: studio.muted
                        text: [card.settings.islandShape, card.settings.buttonLook === "expressive" ? "M3" : card.settings.buttonLook,
                            card.settings.materialTexture].filter(Boolean).map(s => s[0].toUpperCase() + s.slice(1)).join("  ·  ")
                    }
                    RowLayout {
                        x: 14; y: 148; width: parent.width-28; spacing: 5
                        Action {
                            Layout.fillWidth: true
                            active: true
                            text: studio.removal === card.modelData.name ? "Delete?" : "Apply"
                            onClicked: {
                                if (studio.removal === card.modelData.name) {
                                    studio.removal = ""
                                    StyleBook.remove(card.index)
                                    return
                                }
                                if (galleryBody.personal) StyleBook.apply(card.settings)
                                else StyleBook.applyIdentity(card.modelData.name)
                                studio.notify(card.modelData.name + " applied")
                            }
                        }
                        IconAction {
                            visible: galleryBody.personal
                            glyph: studio.removal === card.modelData.name ? "close" : "delete"
                            text: studio.removal === card.modelData.name ? "Cancel" : "Delete preset"
                            onClicked: studio.removal = studio.removal === card.modelData.name ? "" : card.modelData.name
                        }
                    }
                }
            }
            RowLayout {
                visible: carousel.contentWidth > carousel.width
                Layout.fillWidth: true
                LabelText { Layout.fillWidth: true; text: galleryBody.entries.length + " looks"; color: studio.muted }
                IconAction { glyph: "arrow_back"; text: "Previous"; onClicked: carousel.decrementCurrentIndex() }
                IconAction { glyph: "arrow_forward"; text: "Next"; onClicked: carousel.incrementCurrentIndex() }
            }
        }
    }
    Rectangle {
        anchors.fill: parent; radius: studio.radius
        visible: studio.saving
        color: "#99000000"
        MouseArea { anchors.fill: parent; onClicked: studio.saving = false }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(376,studio.width-34); height: 193; radius: 20
            color: Theme.m3.surface_container
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 18; spacing: 8
                LabelText { text: "Save appearance"; size: 19 }
                TextField {
                    id: nameInput
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    placeholderText: "Preset name"
                    color: studio.ink; placeholderTextColor: studio.muted
                    leftPadding: 12
                    font.family: Theme.uiFamily; font.pixelSize: 15
                    maximumLength: 38
                    background: Rectangle { radius: 10; color: studio.tile; border.color: studio.accent }
                    onAccepted: studio.saveLook()
                    Keys.onEscapePressed: studio.saving = false
                }
                LabelText { text: studio.saveError; size: 12; color: Theme.m3.error }
                RowLayout {
                    spacing: 8
                    Action { text: "Cancel"; Layout.fillWidth: true; onClicked: studio.saving = false }
                    Action { text: "Save"; Layout.fillWidth: true; active: true; onClicked: studio.saveLook() }
                }
            }
        }
    }
}
