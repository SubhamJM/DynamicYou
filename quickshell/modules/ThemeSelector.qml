pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell.Io
import qs
import "matusnip" as Matus

FocusScope {
    id: picker
    anchors.fill: parent
    focus: true

    property var notch: null
    property alias searchInput: searchInput
    property var themes: []
    property string applyError: ""
    property bool scanFailed: false
    property bool stripReady: false
    property int refreshGeneration: 0
    property string activeName: Theme.currentThemeName
    readonly property bool opening: scanner.running || activeNameReader.running
    readonly property var results: {
        const query = searchInput.text.trim().toLowerCase().replace(/^(>themes?|>)/, "").trim();
        return themes.filter(theme => !query || [theme.themeName, theme.rawName].some(name => name.toLowerCase().includes(query)));
    }
    readonly property var activeTheme: themes.find(theme => {
        const active = picker.activeName.toLowerCase().trim();
        return theme.rawName.toLowerCase() === active || theme.themeName.toLowerCase().trim() === active;
    }) ?? null
    readonly property var selected: results[strip.currentIndex] ?? null

    function forceThemeFocus() {
        if (picker.notch && picker.notch.activeMode === "theme") activeNameReader.running = true;
        searchInput.forceActiveFocus();
    }

    function resetSearch() {
        searchInput.clear();
        applyError = "";
        centerActive();
    }

    function centerActive() {
        const activeName = activeTheme?.rawName ?? "";
        const index = results.findIndex(theme => theme.rawName === activeName);
        strip.selectIndex(results.length ? Math.max(0, index) : -1, false);
    }

    function refreshStrip() {
        const generation = ++refreshGeneration;
        Qt.callLater(() => {
            if (generation === picker.refreshGeneration) picker.centerActive();
        });
    }

    function applyTheme(name) {
        if (!name || Theme.presetApplying) return;
        applyError = "";
        Theme.applyPreset(name);
    }

    function dismiss() {
        if (searchInput.text !== "") {
            searchInput.clear();
            searchInput.forceActiveFocus();
        } else if (notch) {
            notch.collapseToIdle();
        }
    }

    function openWallpapers() {
        if (notch) notch.switchMode("wallpaper", true);
    }

    onResultsChanged: {
        if (stripReady) refreshStrip();
    }
    Component.onCompleted: {
        stripReady = true;
        refreshStrip();
        forceThemeFocus();
    }
    Keys.onLeftPressed: event => { strip.step(-1); event.accepted = true; }
    Keys.onRightPressed: event => { strip.step(1); event.accepted = true; }
    Keys.onEscapePressed: event => { dismiss(); event.accepted = true; }
    Keys.onReturnPressed: event => { strip.activateCurrent(); event.accepted = true; }
    Keys.onEnterPressed: event => { strip.activateCurrent(); event.accepted = true; }

    Connections {
        target: Theme
        function onCurrentThemeNameChanged() {
            picker.activeName = Theme.currentThemeName;
            if (picker.notch && picker.notch.activeMode === "theme") picker.centerActive();
        }
        function onPresetApplyFinished(success) {
            if (!success) {
                picker.applyError = "Couldn’t apply this theme. Try again.";
            } else if (picker.notch && picker.notch.activeMode === "theme") {
                picker.notch.collapseToIdle();
            }
        }
    }

    Process {
        id: activeNameReader
        command: ["cat", Theme.activeThemeDir + "/theme-name.txt"]
        stdout: StdioCollector {
            onStreamFinished: {
                picker.activeName = text.trim() || Theme.currentThemeName;
                picker.centerActive();
            }
        }
        onExited: code => {
            if (code !== 0) {
                picker.activeName = Theme.currentThemeName;
                picker.centerActive();
            }
        }
    }
    Process {
        id: scanner
        running: true
        command: ["python3", NotchConfig.scriptsDir + "/theme_scanner.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const entries = JSON.parse(text);
                    if (!Array.isArray(entries)) throw new Error("Expected a list of themes");
                    picker.scanFailed = false;
                    picker.themes = entries;
                } catch (error) {
                    picker.scanFailed = true;
                    console.warn("Could not read theme list:", error);
                }
            }
        }
        onExited: code => { if (code !== 0) picker.scanFailed = true; }
    }

    component PickerLabel: Text {
        font.family: Theme.fontFamilyBody
        font.pixelSize: 13
        color: Matus.Theming.surfaceOn
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
    }

    component PickerIcon: Text {
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 16
        color: Matus.Theming.surfaceVariantOn
        renderType: Text.CurveRendering
    }

    Item {
        id: layout
        anchors.fill: parent
        anchors.margins: 14

        Rectangle {
            id: searchBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 44
            radius: 14
            color: Matus.Theming.surfaceContainerHigh
            border.width: 1
            border.color: searchInput.activeFocus ? Qt.alpha(Theme.accent, 0.28)
                : Qt.alpha(Theme.text, 0.07)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 8
                spacing: 10

                PickerIcon {
                    text: "search"
                }

                Controls.TextField {
                    id: searchInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    padding: 0
                    background: null
                    placeholderText: "Search themes…"
                    placeholderTextColor: Matus.Theming.surfaceVariantOn
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 15
                    color: Matus.Theming.surfaceOn
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.onAccent

                    Keys.onLeftPressed: event => {
                        if (cursorPosition === 0) {
                            strip.step(-1);
                            event.accepted = true;
                        }
                    }
                    Keys.onRightPressed: event => {
                        if (cursorPosition === text.length) {
                            strip.step(1);
                            event.accepted = true;
                        }
                    }
                    Keys.onUpPressed: event => { strip.step(-1); event.accepted = true; }
                    Keys.onDownPressed: event => { strip.step(1); event.accepted = true; }
                    Keys.onTabPressed: event => {
                        if (picker.notch) {
                            picker.openWallpapers();
                            event.accepted = true;
                        }
                    }
                    Keys.onEscapePressed: event => { picker.dismiss(); event.accepted = true; }
                    Keys.onReturnPressed: event => { strip.activateCurrent(); event.accepted = true; }
                    Keys.onEnterPressed: event => { strip.activateCurrent(); event.accepted = true; }
                    onTextEdited: {
                        if (/^>wall(?:paper(?:s)?)?$/i.test(text.trim())) picker.openWallpapers();
                    }
                }

                Matus.MatusIconButton {
                    visible: searchInput.text.length > 0
                    flat: true
                    nudgeOnHover: false
                    buttonSize: 28
                    iconSize: 15
                    iconName: "close"
                    iconColor: Matus.Theming.surfaceVariantOn
                    hoverIconColor: Matus.Theming.surfaceOn
                    Accessible.name: "Clear search"
                    onClicked: {
                        searchInput.clear();
                        searchInput.forceActiveFocus();
                    }
                }
            }
        }

        Item {
            id: strip
            anchors.top: searchBar.bottom
            anchors.topMargin: 8
            anchors.bottom: footer.top
            anchors.bottomMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            clip: true

            readonly property int gap: 8
            readonly property int visibleCards: width >= 450 ? 3 : width >= 280 ? 2 : 1
            readonly property int cardWidth: Math.max(1, Math.floor((width - (visibleCards - 1) * gap) / visibleCards))
            property int currentIndex: -1
            property bool movingSelection: false

            function selectIndex(index: int, animate: bool): void {
                movingSelection = animate;
                currentIndex = index;
            }
            function step(direction: int): void {
                if (!picker.results.length || picker.opening || Theme.presetApplying) return;
                selectIndex(Math.max(0, Math.min(picker.results.length - 1, currentIndex + direction)), true);
            }
            function activateCurrent(): void {
                if (!picker.opening && picker.selected) picker.applyTheme(picker.selected.rawName);
            }

            onCurrentIndexChanged: picker.applyError = ""

            Row {
                id: carousel
                spacing: strip.gap
                anchors.verticalCenter: parent.verticalCenter
                visible: !picker.opening && picker.results.length > 0
                x: {
                    const center = strip.currentIndex * (strip.cardWidth + spacing) + strip.cardWidth / 2;
                    if (width <= strip.width) return Math.round((strip.width - width) / 2);
                    return Math.round(Math.max(strip.width - width, Math.min(0, strip.width / 2 - center)));
                }

                Behavior on x {
                    enabled: strip.movingSelection && !picker.opening
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                Repeater {
                    model: picker.results

                    delegate: Controls.AbstractButton {
                        id: swatch
                        required property var modelData
                        required property int index
                        readonly property bool highlighted: index === strip.currentIndex
                        readonly property bool applied: modelData.rawName === picker.activeTheme?.rawName
                        readonly property var variant: modelData.shades?.find(v => v.label === modelData.savedShade)
                        readonly property color previewSurface: variant?.colors[5] ?? modelData.cardBg ?? Theme.bgTile
                        readonly property var colors: variant ? variant.colors : modelData.shellPalette?.length > 0 ? modelData.shellPalette
                            : [modelData.accentColor || Theme.accent].concat(modelData.palette || [])

                        width: strip.cardWidth
                        height: 84
                        text: modelData.themeName
                        Accessible.name: swatch.applied ? swatch.text + ", active theme" : swatch.text
                        Accessible.selected: swatch.highlighted
                        focusPolicy: Qt.NoFocus
                        hoverEnabled: true
                        enabled: !Theme.presetApplying
                        padding: 12

                        background: Rectangle {
                            radius: 13
                            color: swatch.highlighted ? Matus.Theming.primaryContainer
                                : swatch.hovered ? Matus.Theming.surfaceContainerHigh : Matus.Theming.surfaceContainer
                            Behavior on color { ColorAnimation { duration: 130 } }
                        }

                        contentItem: ColumnLayout {
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5

                                PickerLabel {
                                    Layout.fillWidth: true
                                    text: swatch.text
                                    elide: Text.ElideRight
                                    font.weight: swatch.highlighted ? Font.DemiBold : Font.Medium
                                    color: swatch.highlighted ? Matus.Theming.primaryContainerOn : Matus.Theming.surfaceOn
                                }

                                PickerIcon {
                                    visible: swatch.applied
                                    text: "check"
                                    font.pixelSize: 14
                                    color: swatch.highlighted ? Matus.Theming.primaryContainerOn : Theme.accent
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 7
                                color: swatch.previewSurface

                                Row {
                                    id: paletteBar
                                    anchors.fill: parent
                                    anchors.margins: 5
                                    spacing: 3

                                    Repeater {
                                        model: swatch.colors
                                        Rectangle {
                                            required property color modelData
                                            width: Math.max(0, (paletteBar.width - paletteBar.spacing * (swatch.colors.length - 1))
                                                / swatch.colors.length)
                                            height: paletteBar.height
                                            radius: 3
                                            color: modelData
                                        }
                                    }
                                }
                            }
                        }

                        onClicked: {
                            if (swatch.highlighted) strip.activateCurrent();
                            else strip.selectIndex(swatch.index, true);
                        }
                    }
                }
            }

            PickerLabel {
                anchors.centerIn: parent
                visible: picker.opening || picker.results.length === 0
                text: picker.opening ? "Loading themes…"
                    : picker.scanFailed ? "Couldn’t load themes"
                    : searchInput.text.trim() !== "" ? "No matching themes" : "No installed themes"
                color: Matus.Theming.surfaceVariantOn
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const delta = event.angleDelta.x || event.angleDelta.y || event.pixelDelta.x || event.pixelDelta.y;
                    if (delta !== 0) strip.step(delta < 0 ? 1 : -1);
                    event.accepted = true;
                }
            }
        }

        RowLayout {
            id: footer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 32
            spacing: 8

            PickerButton {
                glyph: "chevron_left"
                Layout.preferredWidth: 32
                Accessible.name: "Previous theme"
                visible: picker.results.length > 1
                enabled: strip.currentIndex > 0 && !picker.opening && !Theme.presetApplying
                onClicked: strip.step(-1)
            }

            PickerButton {
                glyph: "chevron_right"
                Layout.preferredWidth: 32
                Accessible.name: "Next theme"
                visible: picker.results.length > 1
                enabled: strip.currentIndex < picker.results.length - 1 && !picker.opening && !Theme.presetApplying
                onClicked: strip.step(1)
            }

            PickerLabel {
                Layout.fillWidth: true
                font.pixelSize: 12
                color: picker.applyError ? Theme.error : Matus.Theming.surfaceVariantOn
                elide: Text.ElideRight
                text: picker.applyError || (Theme.presetApplying ? "Applying…"
                    : picker.opening || !picker.selected ? ""
                    : (strip.currentIndex + 1) + " of " + picker.results.length
                        + (picker.selected.rawName === picker.activeTheme?.rawName ? " · Active" : ""))
            }

            PickerButton {
                text: "Wallpapers"
                visible: picker.notch !== null
                onClicked: picker.openWallpapers()
            }

            PickerButton {
                text: "Apply"
                primary: true
                enabled: picker.selected !== null && !Theme.presetApplying && !picker.opening
                onClicked: strip.activateCurrent()
            }
        }
    }

    component PickerButton: Controls.Button {
        id: button
        property bool primary: false
        property string glyph: ""
        implicitHeight: 32
        leftPadding: glyph ? 0 : 14
        rightPadding: leftPadding
        focusPolicy: Qt.NoFocus
        hoverEnabled: true

        contentItem: PickerLabel {
            text: button.glyph || button.text
            font.family: button.glyph ? Theme.fontFamilyIcon : Theme.fontFamilyBody
            font.pixelSize: button.glyph ? 18 : 12
            color: button.primary && button.enabled ? Theme.onAccent : Matus.Theming.surfaceOn
            opacity: button.enabled ? 1 : 0.45
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 10
            color: button.primary && button.enabled
                ? (button.hovered ? Qt.tint(Theme.accent, Qt.alpha(Theme.onAccent, 0.08)) : Theme.accent)
                : button.hovered && button.enabled ? Matus.Theming.surfaceContainerHighest : Matus.Theming.surfaceContainerHigh
            Behavior on color { ColorAnimation { duration: 130 } }
        }
    }
}
