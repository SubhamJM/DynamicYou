pragma ComponentBehavior: Bound

import "../imageText" as Ocr
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import "../../modules/matusnip" as Matus

FocusScope {
    id: panel

    signal closeRequested()
    signal selectRequested()
    signal imageTextRequested()

    property bool copied: false
    readonly property bool canTranslate: !!ShellTranslator.draft.trim()
        && ShellTranslator.draft.length <= ShellTranslator.maxLength && !ShellTranslator.manual.busy

    function focusEditor(): void {
        sourceText.forceActiveFocus();
    }

    function _closeOpenPopup(): bool {
        if (sourcePicker.popupOpen) {
            sourcePicker.closePopup();
            return true;
        }
        if (targetPicker.popupOpen) {
            targetPicker.closePopup();
            return true;
        }
        return false;
    }

    Keys.onEscapePressed: event => {
        event.accepted = true;
        if (!panel._closeOpenPopup())
            panel.closeRequested();
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: panel.copied = false
    }

    // Calm circular icon button matching Keybindings / Wi-Fi / Control Center (y: 0, 140ms OutCubic)
    component ToolBtn: Item {
        id: tb
        property string iconName: ""
        property color iconColor: Matus.Theming.surfaceVariantOn
        property color hoverIconColor: Matus.Theming.surfaceOn
        property color haloColor: Matus.Theming.surfaceOn
        property int btnSize: 30
        property int glyphSize: 16

        signal clicked

        width: btnSize
        height: btnSize
        implicitWidth: btnSize
        implicitHeight: btnSize
        opacity: enabled ? 1.0 : Matus.Theming.opacityDisabled
        scale: (enabled && tbArea.containsPress) ? 0.90 : 1.0
        transformOrigin: Item.Center
        Accessible.role: Accessible.Button
        Accessible.onPressAction: if (enabled) clicked()

        Behavior on scale {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            radius: tb.btnSize / 2
            color: Matus.Theming.withAlpha(
                tb.haloColor,
                tbArea.containsPress ? 0.14 : (tbArea.containsMouse ? 0.08 : 0)
            )
            Behavior on color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }
        }

        Matus.MatusIcon {
            anchors.centerIn: parent
            text: tb.iconName
            font.pixelSize: tb.glyphSize
            color: tbArea.containsMouse ? tb.hoverIconColor : tb.iconColor
            Behavior on color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }
        }

        MouseArea {
            id: tbArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: tb.enabled
            cursorShape: tb.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tb.clicked()
        }
    }

    // Shared Motion Contract pill button (y: 0, no overshoot, crisp single-opacity disabled state)
    component PillButton: Rectangle {
        id: pill
        property string text: ""
        property string iconName: ""
        property bool primary: false
        property bool spinning: false
        property real btnHeight: 32

        signal clicked

        height: btnHeight
        implicitHeight: btnHeight
        implicitWidth: pillRow.implicitWidth + 24
        radius: (pill.enabled && pillArea.containsPress) ? 11 : btnHeight / 2
        color: !pill.enabled
            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.10)
            : (pill.primary ? Theme.accent : Matus.Theming.surfaceContainerHigh)
        scale: (pill.enabled && pillArea.containsPress) ? 0.97 : 1.0
        transformOrigin: Item.Center
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: pill.text
        Accessible.onPressAction: if (pill.enabled) pill.clicked()

        Behavior on scale {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        Behavior on radius {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
        }

        Rectangle {
            anchors.fill: parent
            radius: pill.radius
            color: Matus.Theming.withAlpha(
                pill.primary ? Theme.onAccent : Matus.Theming.surfaceOn,
                pill.enabled ? (pillArea.containsPress ? 0.12 : (pillArea.containsMouse ? 0.08 : 0)) : 0
            )
            Behavior on color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }
        }

        Matus.MatusRipple {
            id: pillRipple
            anchors.fill: parent
            cornerRadius: pill.radius
            enabled: pill.enabled
            rippleColor: pill.primary ? Theme.onAccent : Matus.Theming.surfaceOn
        }

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 6
            z: 1

            Matus.MatusIcon {
                visible: pill.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pill.iconName
                font.pixelSize: 16
                color: !pill.enabled
                    ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48)
                    : (pill.primary ? Theme.onAccent : Matus.Theming.surfaceOn)

                RotationAnimator on rotation {
                    running: pill.spinning
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 900
                    onRunningChanged: { if (!running) rotation = 0; }
                }
            }

            Matus.MatusText {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.text
                size: 13
                weight: Matus.MatusText.Weight.DemiBold
                axes: ({ "wght": 550, "opsz": 13 })
                color: !pill.enabled
                    ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48)
                    : (pill.primary ? Theme.onAccent : Matus.Theming.surfaceOn)
            }
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: pill.enabled
            cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => pillRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: pill.clicked()
        }
    }

    // Searchable M3 language picker popup
    component LanguagePicker: Item {
        id: picker
        property var items: []
        property string currentCode: ""
        property string accessibleLabel: ""
        readonly property alias popupOpen: langPopup.visible
        readonly property string currentName: {
            const match = picker.items.find(l => l.code === picker.currentCode);
            return match ? match.name : "";
        }

        signal selected(string code)

        function closePopup(): void { langPopup.close(); }

        Layout.fillWidth: true
        Layout.preferredHeight: 34
        height: 34

        property string query: ""
        readonly property var filteredItems: {
            const q = picker.query.trim().toLowerCase();
            if (!q)
                return picker.items;
            return picker.items.filter(l =>
                l.name.toLowerCase().includes(q) || l.code.toLowerCase().includes(q));
        }

        Rectangle {
            anchors.fill: parent
            radius: langPopup.visible ? 11 : 17
            color: (pickerArea.containsMouse || langPopup.visible)
                ? Matus.Theming.surfaceContainerHighest
                : Matus.Theming.surfaceContainerHigh
            border.width: langPopup.visible ? 1 : 0
            border.color: Qt.alpha(Theme.accent, 0.6)
            scale: pickerArea.containsPress ? 0.985 : 1.0
            transformOrigin: Item.Center

            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on radius { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 6

                Matus.MatusText {
                    Layout.fillWidth: true
                    text: picker.currentName
                    size: 13
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "opsz": 13 })
                    color: Matus.Theming.surfaceOn
                    elide: Text.ElideRight
                }

                Matus.MatusIcon {
                    text: "expand_more"
                    font.pixelSize: 17
                    color: Matus.Theming.surfaceVariantOn
                    rotation: langPopup.visible ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                id: pickerArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (langPopup.visible)
                        langPopup.close();
                    else
                        langPopup.open();
                }
            }
        }

        Popup {
            id: langPopup
            y: picker.height + 5
            width: Math.max(picker.width, 228)
            padding: 6
            modal: false
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

            onOpened: {
                picker.query = "";
                langSearch.clear();
                langList.currentIndex = Math.max(0, picker.filteredItems.findIndex(l => l.code === picker.currentCode));
                langList.positionViewAtIndex(langList.currentIndex, ListView.Center);
                Qt.callLater(() => langSearch.forceActiveFocus());
            }
            onClosed: {
                picker.query = "";
                panel.focusEditor();
            }

            background: Rectangle {
                radius: 14
                color: Matus.Theming.surfaceContainerLow
                border.width: 1
                border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.45)
            }

            contentItem: ColumnLayout {
                spacing: 6

                TextField {
                    id: langSearch
                    Layout.fillWidth: true
                    implicitHeight: 32
                    leftPadding: 30
                    rightPadding: 10
                    placeholderText: "Search languages…"
                    placeholderTextColor: Matus.Theming.surfaceVariantOn
                    color: Matus.Theming.surfaceOn
                    selectionColor: Qt.alpha(Theme.accent, 0.40)
                    selectedTextColor: Matus.Theming.surfaceOn
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 12
                    verticalAlignment: TextInput.AlignVCenter
                    onTextChanged: {
                        picker.query = text;
                        langList.currentIndex = picker.filteredItems.length > 0 ? 0 : -1;
                    }
                    Keys.onDownPressed: {
                        if (langList.count > 0) {
                            langList.currentIndex = Math.min(langList.count - 1, langList.currentIndex + 1);
                            langList.positionViewAtIndex(langList.currentIndex, ListView.Contain);
                        }
                    }
                    Keys.onUpPressed: {
                        if (langList.count > 0) {
                            langList.currentIndex = Math.max(0, langList.currentIndex - 1);
                            langList.positionViewAtIndex(langList.currentIndex, ListView.Contain);
                        }
                    }
                    Keys.onEnterPressed: acceptLanguage()
                    Keys.onReturnPressed: acceptLanguage()
                    function acceptLanguage(): void {
                        const item = picker.filteredItems[langList.currentIndex];
                        if (item) {
                            picker.selected(item.code);
                            langPopup.close();
                        }
                    }
                    Keys.onEscapePressed: event => {
                        event.accepted = true;
                        langPopup.close();
                    }
                    background: Rectangle {
                        radius: 9
                        color: Matus.Theming.surfaceContainerHigh
                        border.width: langSearch.activeFocus ? 1 : 0
                        border.color: Qt.alpha(Theme.accent, 0.55)
                        Matus.MatusIcon {
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "search"
                            font.pixelSize: 15
                            color: Matus.Theming.surfaceVariantOn
                        }
                    }
                }

                ListView {
                    id: langList
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(208, Math.max(32, contentHeight))
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: picker.filteredItems
                    ScrollBar.vertical: ScrollBar {
                        width: 4
                        policy: ScrollBar.AsNeeded
                        contentItem: Rectangle { radius: 2; color: Qt.alpha(Theme.text, 0.24) }
                    }
                    delegate: Rectangle {
                        id: langRow
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: modelData.code === picker.currentCode
                        readonly property bool isHi: langRowArea.containsMouse || langList.currentIndex === index
                        width: langList.width
                        height: 32
                        radius: 8
                        color: isSelected
                            ? Matus.Theming.primaryContainer
                            : (isHi ? Matus.Theming.surfaceContainerHigh : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Matus.MatusText {
                                Layout.fillWidth: true
                                text: langRow.modelData.name
                                size: 13
                                weight: langRow.isSelected ? Matus.MatusText.Weight.DemiBold : Matus.MatusText.Weight.Regular
                                color: langRow.isSelected ? Matus.Theming.primaryContainerOn : Matus.Theming.surfaceOn
                                elide: Text.ElideRight
                            }

                            Matus.MatusIcon {
                                visible: langRow.isSelected
                                text: "check"
                                font.pixelSize: 15
                                color: Matus.Theming.primaryContainerOn
                            }
                        }

                        MouseArea {
                            id: langRowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                picker.selected(langRow.modelData.code);
                                langPopup.close();
                            }
                        }
                    }
                }

                Matus.MatusText {
                    visible: picker.filteredItems.length === 0
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "No matching languages"
                    size: 12
                    color: Matus.Theming.surfaceVariantOn
                    topPadding: 4
                    bottomPadding: 6
                }
            }
        }
    }

    component TextPane: Rectangle {
        radius: 16
        color: Theme.glassLow
        border.width: 1
        border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.22)
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // Unified header: arrow_back + title + segmented Translate | Extract text pill + Highlights toggle
        RowLayout {
            Layout.fillWidth: true
            height: 36
            spacing: 10

            // Calm 36x36 Circle->Cookie9Sided back button (y: 0, scale 0.94)
            Item {
                id: backBtn
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                scale: backArea.containsPress ? 0.94 : 1.0
                transformOrigin: Item.Center
                Accessible.role: Accessible.Button
                Accessible.name: "Back"
                Accessible.onPressAction: panel.closeRequested()

                Behavior on scale {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                Matus.MaterialShape {
                    anchors.fill: parent
                    shape: backArea.containsMouse
                        ? Matus.MaterialShape.Shape.Cookie9Sided
                        : Matus.MaterialShape.Shape.Circle
                    color: backArea.containsPress
                        ? Matus.Theming.mix(Matus.Theming.primaryContainerOn, Matus.Theming.primaryContainer, 0.12)
                        : (backArea.containsMouse
                            ? Matus.Theming.mix(Matus.Theming.primaryContainerOn, Matus.Theming.primaryContainer, 0.08)
                            : Matus.Theming.primaryContainer)
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                }

                Matus.MatusRipple {
                    id: backRipple
                    anchors.fill: parent
                    cornerRadius: 18
                    rippleColor: Matus.Theming.primaryContainerOn
                }

                Matus.MatusIcon {
                    anchors.centerIn: parent
                    text: "arrow_back"
                    font.pixelSize: 16
                    color: Matus.Theming.primaryContainerOn
                }

                MouseArea {
                    id: backArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => backRipple.triggerRipple(mouse.x, mouse.y)
                    onClicked: panel.closeRequested()
                }
            }

            Matus.MatusText {
                text: "Translate"
                color: Matus.Theming.surfaceOn
                size: 17
                weight: Matus.MatusText.Weight.DemiBold
                axes: ({ "wght": 550, "opsz": 18 })
            }

            Item { Layout.fillWidth: true }

            // Segmented switcher matching Ocr.ImageTextModule 1:1
            Rectangle {
                height: 32
                width: segRow.implicitWidth + 6
                radius: 16
                color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)

                Row {
                    id: segRow
                    anchors.centerIn: parent
                    spacing: 2

                    Rectangle {
                        height: 26
                        width: segTransText.implicitWidth + 18
                        radius: 13
                        color: Theme.primaryContainer
                        Matus.MatusText {
                            id: segTransText
                            anchors.centerIn: parent
                            text: "Translate"
                            size: 12
                            weight: Matus.MatusText.Weight.DemiBold
                            axes: ({ "wght": 550, "opsz": 13 })
                            color: Theme.fgPrimaryContainer
                        }
                    }

                    Rectangle {
                        height: 26
                        width: segOcrText.implicitWidth + 18
                        radius: 13
                        color: segOcrArea.containsMouse ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08) : "transparent"
                        scale: segOcrArea.containsPress ? 0.96 : 1.0
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                        Matus.MatusText {
                            id: segOcrText
                            anchors.centerIn: parent
                            text: "Extract text"
                            size: 12
                            weight: Matus.MatusText.Weight.Medium
                            axes: ({ "wght": 500, "opsz": 13 })
                            color: segOcrArea.containsMouse ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn
                        }
                        MouseArea {
                            id: segOcrArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.imageTextRequested()
                        }
                    }
                }
            }

            PillButton {
                btnHeight: 32
                iconName: ShellTranslator.watching ? "stop_circle" : "ink_highlighter"
                text: ShellTranslator.watching ? "Watching" : "Highlights"
                primary: ShellTranslator.watching
                onClicked: {
                    if (ShellTranslator.watching)
                        ShellTranslator.stopWatching();
                    else if (ShellTranslator.startWatching())
                        panel.selectRequested();
                }
            }
        }

        // Language selectors + interactive swap
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            LanguagePicker {
                id: sourcePicker
                accessibleLabel: "Source language"
                items: ShellTranslator.sourceLanguages
                currentCode: ShellTranslator.sourceLanguage
                onSelected: code => {
                    if (ShellTranslator.sourceLanguage !== code) {
                        ShellTranslator.sourceLanguage = code;
                        ShellTranslator.manual.clear();
                    }
                }
            }

            ToolBtn {
                id: swapBtn
                btnSize: 32
                glyphSize: 18
                iconName: "swap_horiz"
                enabled: ShellTranslator.canSwap()
                Accessible.name: "Swap languages"
                onClicked: {
                    swapIconRot.restart();
                    ShellTranslator.swapLanguages();
                }

                RotationAnimation {
                    id: swapIconRot
                    target: swapBtn
                    property: "rotation"
                    from: 0
                    to: 180
                    duration: 220
                    easing.type: Easing.OutCubic
                    onFinished: swapBtn.rotation = 0
                }
            }

            LanguagePicker {
                id: targetPicker
                accessibleLabel: "Target language"
                items: ShellTranslator.languages
                currentCode: ShellTranslator.targetLanguage
                onSelected: code => {
                    if (ShellTranslator.targetLanguage !== code) {
                        ShellTranslator.targetLanguage = code;
                        ShellTranslator.manual.clear();
                    }
                }
            }
        }

        // Symmetric two-pane editor
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // Source pane
            TextPane {
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Matus.MatusText {
                            Layout.fillWidth: true
                            text: ShellTranslator.sourceLanguage === "auto" && ShellTranslator.manual.detectedSource
                                ? ("Detected: " + ShellTranslator.detectedName)
                                : "Source text"
                            size: 11
                            weight: Matus.MatusText.Weight.Medium
                            axes: ({ "wght": 500, "opsz": 13 })
                            color: ShellTranslator.sourceLanguage === "auto" && ShellTranslator.manual.detectedSource
                                ? Theme.accent
                                : Matus.Theming.surfaceVariantOn
                            elide: Text.ElideRight
                        }

                        ToolBtn {
                            btnSize: 26
                            glyphSize: 15
                            iconName: "content_paste"
                            Accessible.name: "Paste text"
                            onClicked: {
                                const clip = Quickshell.clipboardText || "";
                                if (clip) {
                                    ShellTranslator.draft = clip;
                                    ShellTranslator.manual.clear();
                                    sourceText.cursorPosition = sourceText.text.length;
                                    panel.focusEditor();
                                }
                            }
                        }

                        ToolBtn {
                            btnSize: 26
                            glyphSize: 15
                            iconName: "close"
                            visible: !!ShellTranslator.draft
                            Accessible.name: "Clear source text"
                            onClicked: {
                                ShellTranslator.clearManual();
                                panel.focusEditor();
                            }
                        }
                    }

                    ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: availableWidth
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        TextArea {
                            id: sourceText
                            Accessible.name: "Text to translate"
                            text: ShellTranslator.draft
                            placeholderText: "Type or paste text"
                            placeholderTextColor: Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.72)
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            padding: 0
                            color: Matus.Theming.surfaceOn
                            selectionColor: Qt.alpha(Theme.accent, 0.35)
                            selectedTextColor: Matus.Theming.surfaceOn
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 14
                            background: null
                            onTextChanged: {
                                if (ShellTranslator.draft !== text) {
                                    const meaningChanged = ShellTranslator.draft.trim() !== text.trim();
                                    ShellTranslator.draft = text;
                                    if (meaningChanged)
                                        ShellTranslator.manual.clear();
                                }
                            }
                            Keys.onPressed: event => {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                        && (event.modifiers & Qt.ControlModifier)) {
                                    if (panel.canTranslate) ShellTranslator.translateDraft();
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                    Matus.MatusText {
                        Layout.alignment: Qt.AlignRight
                        Layout.rightMargin: 4
                        text: ShellTranslator.draft.length > ShellTranslator.maxLength
                            ? "Remove " + (ShellTranslator.draft.length - ShellTranslator.maxLength).toLocaleString() + " characters"
                            : ShellTranslator.draft.length.toLocaleString() + " / " + ShellTranslator.maxLength.toLocaleString()
                        size: 11
                        color: ShellTranslator.draft.length > ShellTranslator.maxLength
                            ? Theme.error
                            : Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.75)
                    }
                }
            }

            // Result pane
            TextPane {
                color: Theme.glassCard

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Matus.MatusText {
                            Layout.fillWidth: true
                            text: ShellTranslator.targetName || "Translation"
                            size: 11
                            weight: Matus.MatusText.Weight.Medium
                            axes: ({ "wght": 500, "opsz": 13 })
                            color: Matus.Theming.surfaceVariantOn
                            elide: Text.ElideRight
                        }

                        Matus.MatusIcon {
                            visible: ShellTranslator.manual.busy
                            text: "progress_activity"
                            font.pixelSize: 15
                            color: Theme.accent
                            RotationAnimator on rotation {
                                running: ShellTranslator.manual.busy
                                loops: Animation.Infinite
                                from: 0
                                to: 360
                                duration: 900
                                onRunningChanged: { if (!running) rotation = 0; }
                            }
                        }

                        ToolBtn {
                            btnSize: 26
                            glyphSize: 15
                            iconName: panel.copied ? "check" : "content_copy"
                            iconColor: panel.copied ? Theme.accent : Matus.Theming.surfaceVariantOn
                            hoverIconColor: panel.copied ? Theme.accent : Matus.Theming.surfaceOn
                            enabled: !!ShellTranslator.manual.translated
                            Accessible.name: "Copy translation"
                            onClicked: {
                                Quickshell.clipboardText = ShellTranslator.manual.translated;
                                panel.copied = true;
                                copiedTimer.restart();
                            }
                        }
                    }

                    ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: availableWidth
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        TextArea {
                            Accessible.name: "Translation result"
                            readOnly: true
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            padding: 0
                            text: ShellTranslator.manual.translated
                                || ShellTranslator.manual.error
                                || (ShellTranslator.manual.busy ? "Translating…" : "Translation appears here")
                            color: ShellTranslator.manual.error
                                ? Theme.error
                                : (ShellTranslator.manual.translated
                                    ? Matus.Theming.surfaceOn
                                    : Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.72))
                            selectionColor: Qt.alpha(Theme.accent, 0.35)
                            selectedTextColor: Matus.Theming.surfaceOn
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 14
                            background: null
                        }
                    }

                    Matus.MatusText {
                        Layout.alignment: Qt.AlignRight
                        Layout.rightMargin: 4
                        visible: !!ShellTranslator.manual.translated
                        text: ShellTranslator.manual.translated.length.toLocaleString() + " chars"
                        size: 11
                        color: Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.75)
                    }
                }
            }
        }

        // Bottom actions row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PillButton {
                text: "Clear"
                enabled: !!ShellTranslator.draft || !!ShellTranslator.manual.translated || !!ShellTranslator.manual.error
                onClicked: {
                    ShellTranslator.clearManual();
                    panel.focusEditor();
                }
            }

            PillButton {
                text: ShellTranslator.manual.busy ? "Translating…" : "Translate"
                iconName: ShellTranslator.manual.busy ? "progress_activity" : "translate"
                spinning: ShellTranslator.manual.busy
                primary: true
                enabled: panel.canTranslate
                onClicked: ShellTranslator.translateDraft()
            }

            Item { Layout.fillWidth: true }

            PillButton {
                iconName: panel.copied ? "check" : "content_copy"
                text: panel.copied ? "Copied" : "Copy translation"
                enabled: !!ShellTranslator.manual.translated
                onClicked: {
                    Quickshell.clipboardText = ShellTranslator.manual.translated;
                    panel.copied = true;
                    copiedTimer.restart();
                }
            }
        }

        Matus.MatusText {
            Layout.fillWidth: true
            text: ShellTranslator.watchError || "Ctrl+Enter to translate · Google Translate receives submitted text"
            color: ShellTranslator.watchError ? Theme.error : Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.75)
            size: 11
            wrapMode: Text.Wrap
        }
    }
}
