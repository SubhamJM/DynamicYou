pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Widgets
import qs
import "matusnip" as Matus

FocusScope {
    id: picker
    anchors.fill: parent
    focus: true

    property var notch: null
    property var themes: []
    property string applyError: ""
    property bool scanFailed: false
    property bool stripReady: false
    property int refreshGeneration: 0
    property string activeName: Theme.currentThemeName

    readonly property bool glassOn: typeof Prefs !== "undefined" && Boolean(Prefs.modulesGlassEnabled)
    readonly property bool opening: scanner.running || activeNameReader.running
    readonly property var results: themes
    readonly property var activeTheme: themes.find(theme => {
        const active = picker.activeName.toLowerCase().trim();
        return theme.rawName.toLowerCase() === active || theme.themeName.toLowerCase().trim() === active;
    }) ?? null
    readonly property var selected: results[strip.currentIndex] ?? null
    readonly property bool selectedIsActive: !!selected && selected.rawName === activeTheme?.rawName

    function formatShade(raw: string): string {
        if (!raw) return "";
        return raw.split("-").map(w => w ? w.charAt(0).toUpperCase() + w.slice(1) : "").join(" ");
    }

    function forceThemeFocus(): void {
        if (picker.notch && picker.notch.activeMode === "theme") activeNameReader.running = true;
        picker.forceActiveFocus();
    }

    function resetSearch(): void {
        applyError = "";
        centerActive();
    }

    function centerActive(): void {
        const active = activeTheme?.rawName ?? "";
        const index = results.findIndex(theme => theme.rawName === active);
        strip.selectIndex(results.length ? Math.max(0, index) : -1, false);
    }

    function refreshStrip(): void {
        const generation = ++refreshGeneration;
        Qt.callLater(() => {
            if (generation === picker.refreshGeneration) picker.centerActive();
        });
    }

    function applyTheme(name: string): void {
        if (!name || Theme.presetApplying) return;
        applyError = "";
        Theme.applyPreset(name);
    }

    function dismiss(): void {
        if (notch) notch.collapseToIdle();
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
    Keys.onUpPressed: event => { strip.step(-1); event.accepted = true; }
    Keys.onDownPressed: event => { strip.step(1); event.accepted = true; }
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
        font.family: Matus.Theming.fontFamily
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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        // ── Borderless Tonal Theme Cards ────────────────────────────────────
        Item {
            id: strip
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            readonly property int gap: 10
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
                    Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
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
                        readonly property var rawColors: variant ? variant.colors
                            : modelData.shellPalette?.length > 0 ? modelData.shellPalette
                            : [modelData.accentColor || Theme.accent].concat(modelData.palette || [])
                        readonly property color swatchPrimary: rawColors[0] ?? modelData.accentColor ?? Theme.accent
                        readonly property color previewSurface: rawColors[5] ?? modelData.cardBg ?? Theme.bgTile
                        // Keep the 5 distinguishable roles (primary, secondary, tertiary, text, elevated surface).
                        readonly property var barColors: rawColors.length >= 5 ? rawColors.slice(0, 5) : rawColors

                        width: strip.cardWidth
                        height: 112
                        text: modelData.themeName
                        Accessible.name: swatch.applied ? swatch.text + ", active theme" : swatch.text
                        Accessible.selected: swatch.highlighted
                        focusPolicy: Qt.NoFocus
                        hoverEnabled: true
                        enabled: !Theme.presetApplying
                        padding: 13
                        HoverHandler { cursorShape: swatch.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

                        // Pure M3 tonal elevation — depth from surface contrast, zero loud outlines.
                        background: Rectangle {
                            radius: swatch.highlighted ? 20 : 16
                            color: {
                                const base = swatch.previewSurface;
                                if (swatch.highlighted) return Qt.tint(base, Qt.alpha(swatch.swatchPrimary, 0.18));
                                if (swatch.hovered) return Qt.tint(base, Qt.alpha(swatch.swatchPrimary, 0.10));
                                return Qt.alpha(base, picker.glassOn ? 0.72 : 1.0);
                            }
                            opacity: swatch.highlighted || swatch.hovered ? 1.0 : 0.86
                            Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            Behavior on color { Matus.MatusColorAnim { duration: 160 } }
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        contentItem: ColumnLayout {
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 2

                                    PickerLabel {
                                        Layout.fillWidth: true
                                        text: swatch.text
                                        elide: Text.ElideRight
                                        font.pixelSize: 15
                                        font.weight: swatch.highlighted ? Font.DemiBold : Font.Medium
                                        color: Theme.text
                                    }

                                    PickerLabel {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        text: picker.formatShade(swatch.modelData.savedShade || "")
                                        elide: Text.ElideRight
                                        font.pixelSize: 11
                                        color: swatch.highlighted ? Qt.alpha(swatch.swatchPrimary, 0.92) : Theme.subtext
                                    }
                                }

                                Rectangle {
                                    visible: swatch.applied
                                    implicitWidth: 20
                                    implicitHeight: 20
                                    radius: 10
                                    color: swatch.swatchPrimary
                                    PickerIcon {
                                        anchors.centerIn: parent
                                        text: "check"
                                        font.pixelSize: 13
                                        color: "#151210"
                                    }
                                }
                            }

                            // Seamless, borderless M3 tonal palette bar (primary weighted 2x)
                            ClippingRectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: 11
                                color: swatch.previewSurface

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Repeater {
                                        model: swatch.barColors
                                        Rectangle {
                                            required property color modelData
                                            required property int index
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            Layout.preferredWidth: index === 0 ? 2 : 1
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
                    : "No installed themes"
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

        // ── Minimal Footer ──────────────────────────────────────────────────
        RowLayout {
            id: footer
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 10

            // Connected borderless M3 pill stepper (<  5/6  >)
            Row {
                visible: picker.results.length > 1
                height: 32
                spacing: 2

                Controls.AbstractButton {
                    id: prevBtn
                    width: 28
                    height: 32
                    padding: 0
                    hoverEnabled: true
                    enabled: strip.currentIndex > 0 && !picker.opening && !Theme.presetApplying
                    Accessible.name: "Previous theme"
                    onClicked: strip.step(-1)
                    HoverHandler { cursorShape: prevBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    background: Rectangle {
                        topLeftRadius: 16
                        bottomLeftRadius: 16
                        topRightRadius: prevBtn.down ? 9 : 4
                        bottomRightRadius: topRightRadius
                        color: prevBtn.down || prevBtn.hovered
                            ? Qt.alpha(Theme.text, 0.14)
                            : Qt.alpha(Theme.text, 0.06)
                        opacity: prevBtn.enabled ? 1 : 0.35
                        Behavior on color { Matus.MatusColorAnim { duration: 120 } }
                    }
                    contentItem: Item {
                        PickerIcon {
                            anchors.centerIn: parent
                            text: "chevron_left"
                            font.pixelSize: 17
                            color: prevBtn.enabled ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn
                            opacity: prevBtn.enabled ? 0.92 : 0.45
                        }
                    }
                }

                Rectangle {
                    height: 32
                    width: Math.max(44, countText.implicitWidth + 16)
                    radius: 4
                    color: Qt.alpha(Theme.text, 0.06)
                    PickerLabel {
                        id: countText
                        anchors.centerIn: parent
                        text: picker.opening || !picker.selected ? "" : (strip.currentIndex + 1) + "/" + picker.results.length
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: Matus.Theming.surfaceVariantOn
                    }
                }

                Controls.AbstractButton {
                    id: nextBtn
                    width: 28
                    height: 32
                    padding: 0
                    hoverEnabled: true
                    enabled: strip.currentIndex < picker.results.length - 1 && !picker.opening && !Theme.presetApplying
                    Accessible.name: "Next theme"
                    onClicked: strip.step(1)
                    HoverHandler { cursorShape: nextBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    background: Rectangle {
                        topLeftRadius: nextBtn.down ? 9 : 4
                        bottomLeftRadius: topLeftRadius
                        topRightRadius: 16
                        bottomRightRadius: 16
                        color: nextBtn.down || nextBtn.hovered
                            ? Qt.alpha(Theme.text, 0.14)
                            : Qt.alpha(Theme.text, 0.06)
                        opacity: nextBtn.enabled ? 1 : 0.35
                        Behavior on color { Matus.MatusColorAnim { duration: 120 } }
                    }
                    contentItem: Item {
                        PickerIcon {
                            anchors.centerIn: parent
                            text: "chevron_right"
                            font.pixelSize: 17
                            color: nextBtn.enabled ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn
                            opacity: nextBtn.enabled ? 0.92 : 0.45
                        }
                    }
                }
            }

            PickerLabel {
                Layout.fillWidth: true
                font.pixelSize: 12
                color: picker.applyError ? Theme.error : Matus.Theming.surfaceVariantOn
                elide: Text.ElideRight
                opacity: 0.78
                text: picker.applyError || (Theme.presetApplying ? "Applying…"
                    : picker.opening || !picker.selected ? ""
                    : picker.selectedIsActive ? "Current theme" : "Enter to apply")
            }

            Controls.AbstractButton {
                id: applyBtn
                implicitHeight: 32
                implicitWidth: applyRow.implicitWidth + 24
                padding: 0
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                enabled: picker.selected !== null && !Theme.presetApplying && !picker.opening
                opacity: enabled ? 1 : 0.45
                Accessible.name: picker.selectedIsActive ? "Applied" : "Apply"
                onClicked: strip.activateCurrent()
                HoverHandler { cursorShape: applyBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

                background: Rectangle {
                    radius: applyBtn.down ? 10 : 16
                    color: picker.selectedIsActive
                        ? (applyBtn.down ? Qt.alpha(Theme.accent, 0.24)
                            : applyBtn.hovered ? Qt.alpha(Theme.accent, 0.18)
                            : Qt.alpha(Theme.accent, 0.12))
                        : (applyBtn.down ? Qt.tint(Theme.accent, Qt.alpha(Theme.onAccent, 0.16))
                            : applyBtn.hovered ? Qt.tint(Theme.accent, Qt.alpha(Theme.onAccent, 0.08))
                            : Theme.accent)
                    Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on color { Matus.MatusColorAnim { duration: 130 } }
                }

                contentItem: Item {
                    Row {
                        id: applyRow
                        anchors.centerIn: parent
                        spacing: 6
                        PickerIcon {
                            visible: picker.selectedIsActive
                            anchors.verticalCenter: parent.verticalCenter
                            text: "check"
                            font.pixelSize: 15
                            color: Theme.accent
                        }
                        PickerLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.presetApplying ? "Applying…" : picker.selectedIsActive ? "Applied" : "Apply"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: picker.selectedIsActive ? Theme.accent : Theme.onAccent
                        }
                    }
                }
            }
        }
    }
}
