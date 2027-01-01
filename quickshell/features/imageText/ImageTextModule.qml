pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs
import qs.services
import "../../modules/matusnip" as Matus

FocusScope {
    id: panel

    signal backRequested()
    signal selectRequested()
    signal translateRequested(string text)
    signal openTranslateRequested()

    readonly property var tone: Theme.toneFor("utility")

    property bool langPopupOpen: false
    property string langSearch: ""
    property bool copyFeedback: false

    readonly property string currentLanguageName: {
        const list = ImageText.languages || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i].code === ImageText.language)
                return list[i].name;
        }
        return list.length > 0 ? list[0].name : "No languages";
    }

    readonly property var filteredLanguages: {
        const list = ImageText.languages || [];
        const q = panel.langSearch.trim().toLowerCase();
        if (q === "")
            return list;
        return list.filter(item =>
            String(item.name).toLowerCase().includes(q)
            || String(item.code).toLowerCase().includes(q)
        );
    }

    readonly property string engineLabel: {
        if (ImageText.engine === "rapid")
            return "RapidOCR";
        if (ImageText.engine === "tesseract")
            return "Tesseract";
        return "";
    }

    readonly property string busyLabel: {
        switch (ImageText.phase) {
        case "preparing": return "Preparing selection…";
        case "selecting": return "Select a region on screen…";
        case "capture": return "Capturing screen region…";
        case "clipboard": return "Reading clipboard image…";
        case "retry": return "Retrying with " + panel.currentLanguageName + "…";
        default: return "Reading text…";
        }
    }

    readonly property string statusText: {
        if (ImageText.busy)
            return panel.busyLabel;
        if (ImageText.error)
            return ImageText.error;
        if (panel.copyFeedback || ImageText.copied)
            return "Copied to clipboard";
        return "Runs locally on your device.";
    }

    function triggerCopyFeedback(): void {
        copyFeedback = true;
        copyResetTimer.restart();
    }

    function openLanguagePicker(): void {
        if (!ImageText.languages.length || ImageText.busy)
            return;
        langSearch = "";
        langPopupOpen = true;
        Qt.callLater(() => {
            if (!panel.langPopupOpen) return;
            langSearchInput.forceActiveFocus();
            const index = panel.filteredLanguages.findIndex(item => item.code === ImageText.language);
            panel.highlightLanguage(Math.max(0, index));
        });
    }

    function highlightLanguage(index: int): void {
        if (!langList.count) return;
        langList.currentIndex = Math.max(0, Math.min(langList.count - 1, index));
        langList.positionViewAtIndex(langList.currentIndex, ListView.Contain);
    }

    function acceptLanguage(): void {
        const item = panel.filteredLanguages[langList.currentIndex];
        if (!item || ImageText.busy) return;
        ImageText.language = item.code;
        panel.closeLanguagePicker();
    }

    function closeLanguagePicker(): void {
        langPopupOpen = false;
        langSearch = "";
        panel.forceActiveFocus();
    }

    function switchToTranslate(): void {
        if (ImageText.result)
            panel.translateRequested(ImageText.result);
        else
            panel.openTranslateRequested();
    }

    focus: true
    Component.onCompleted: ImageText.loadLanguages()

    Keys.onEscapePressed: (event) => {
        if (panel.langPopupOpen) {
            panel.closeLanguagePicker();
        } else {
            panel.backRequested();
        }
        event.accepted = true;
    }

    Timer {
        id: copyResetTimer
        interval: 1800
        onTriggered: panel.copyFeedback = false
    }

    component PillButton: Rectangle {
        id: btn
        property string text: ""
        property string iconName: ""
        property bool primary: false
        property bool ghost: false
        property int buttonHeight: 36
        property int fontSize: 13
        signal clicked()

        readonly property color fgColor: {
            if (!btn.enabled)
                return Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48);
            if (btn.primary)
                return Theme.fgPrimary;
            return Theme.text;
        }
        readonly property color bgColor: {
            if (!btn.enabled)
                return btn.ghost ? "transparent" : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.10);
            if (btn.primary)
                return Theme.accent;
            if (btn.ghost)
                return "transparent";
            return Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12);
        }

        implicitHeight: btn.buttonHeight
        implicitWidth: Math.max(btn.ghost ? 56 : 72, btnContent.implicitWidth + (btn.ghost ? 20 : 28))
        Layout.preferredHeight: btn.buttonHeight
        radius: (btn.enabled && btnArea.containsPress) ? 12 : height / 2
        color: btn.bgColor
        scale: (btn.enabled && btnArea.containsPress) ? 0.97 : 1.0
        transformOrigin: Item.Center

        Behavior on radius {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: btn.radius
            color: btn.enabled
                ? Matus.Theming.withAlpha(
                    btn.primary ? Theme.fgPrimary : Matus.Theming.surfaceOn,
                    btnArea.containsPress ? 0.12 : (btnArea.containsMouse ? 0.08 : 0)
                )
                : "transparent"

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        Matus.MatusRipple {
            id: btnRipple
            anchors.fill: parent
            cornerRadius: btn.radius
            rippleColor: btn.primary ? Theme.fgPrimary : Matus.Theming.surfaceOn
        }

        RowLayout {
            id: btnContent
            anchors.centerIn: parent
            width: Math.min(implicitWidth, Math.max(0, btn.width - (btn.ghost ? 12 : 20)))
            spacing: 6
            z: 1

            Matus.MatusIcon {
                visible: btn.iconName !== ""
                text: btn.iconName
                font.pixelSize: 16
                color: btn.fgColor
                Layout.alignment: Qt.AlignVCenter
            }

            Matus.MatusText {
                visible: btn.text !== ""
                text: btn.text
                size: btn.fontSize
                weight: Matus.MatusText.Weight.DemiBold
                axes: ({ "wght": 550, "opsz": 16 })
                color: btn.fgColor
                elide: Text.ElideRight
                Layout.fillWidth: btnContent.implicitWidth > Math.max(0, btn.width - (btn.ghost ? 12 : 20))
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            enabled: btn.enabled
            hoverEnabled: true
            cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: (mouse) => btnRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: btn.clicked()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        // Header: calm 36×36 back button, title, segmented Translate | Extract text switcher
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            spacing: 10

            Item {
                id: backBtn
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                implicitWidth: 36
                implicitHeight: 36
                Accessible.name: "Back to Control Center"
                Accessible.role: Accessible.Button
                scale: backArea.containsPress ? 0.94 : 1.0
                transformOrigin: Item.Center

                Behavior on scale {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Matus.MaterialShape {
                    anchors.fill: parent
                    shape: backArea.containsMouse
                        ? Matus.MaterialShape.Shape.Cookie9Sided
                        : Matus.MaterialShape.Shape.Circle
                    color: backArea.containsPress
                        ? Matus.Theming.mix(panel.tone.onContainer, panel.tone.container, 0.12)
                        : (backArea.containsMouse
                            ? Matus.Theming.mix(panel.tone.onContainer, panel.tone.container, 0.08)
                            : panel.tone.container)

                    Behavior on color {
                        Matus.MatusColorAnim {
                            type: Matus.MatusAnim.FastEffects
                        }
                    }
                }

                Matus.MatusRipple {
                    id: backRipple
                    anchors.fill: parent
                    cornerRadius: 18
                    rippleColor: panel.tone.onContainer
                    z: 1
                }

                Matus.MatusIcon {
                    anchors.centerIn: parent
                    text: "arrow_back"
                    font.pixelSize: 16
                    color: panel.tone.onContainer
                    z: 1
                }

                MouseArea {
                    id: backArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (mouse) => backRipple.triggerRipple(mouse.x, mouse.y)
                    onClicked: panel.backRequested()
                }
            }

            Matus.MatusText {
                Layout.fillWidth: true
                text: "Extract text"
                size: 17
                weight: Matus.MatusText.Weight.DemiBold
                axes: ({ "wght": 550, "opsz": 18 })
                color: Matus.Theming.surfaceOn
                elide: Text.ElideRight
            }

            // Segmented pill switcher: Translate | Extract text
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 32
                implicitWidth: segRow.implicitWidth + 6
                Layout.preferredHeight: 32
                radius: 16
                color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)

                RowLayout {
                    id: segRow
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 2

                    Rectangle {
                        id: tabTranslate
                        implicitHeight: 26
                        implicitWidth: tabTranslateLabel.implicitWidth + 20
                        radius: 13
                        color: tabTranslateArea.containsPress
                            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12)
                            : (tabTranslateArea.containsMouse
                                ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)
                                : "transparent")
                        scale: tabTranslateArea.containsPress ? 0.97 : 1.0
                        transformOrigin: Item.Center

                        Behavior on scale {
                            NumberAnimation {
                                duration: 140
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on color {
                            Matus.MatusColorAnim {
                                type: Matus.MatusAnim.FastEffects
                            }
                        }

                        Matus.MatusText {
                            id: tabTranslateLabel
                            anchors.centerIn: parent
                            text: "Translate"
                            size: 12
                            weight: Matus.MatusText.Weight.Medium
                            axes: ({ "wght": 500, "opsz": 13 })
                            color: tabTranslateArea.containsMouse ? Theme.text : Theme.subtext
                        }

                        MouseArea {
                            id: tabTranslateArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.switchToTranslate()
                        }
                    }

                    Rectangle {
                        implicitHeight: 26
                        implicitWidth: tabOcrLabel.implicitWidth + 20
                        radius: 13
                        color: Theme.primaryContainer

                        Matus.MatusText {
                            id: tabOcrLabel
                            anchors.centerIn: parent
                            text: "Extract text"
                            size: 12
                            weight: Matus.MatusText.Weight.DemiBold
                            axes: ({ "wght": 550, "opsz": 13 })
                            color: Theme.fgPrimaryContainer
                        }
                    }
                }
            }
        }

        // Capture controls + Language dropdown trigger
        RowLayout {
            id: controlRow
            Layout.fillWidth: true
            spacing: 8

            PillButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: "Select region"
                iconName: "select_all"
                primary: true
                enabled: !ImageText.busy && ImageText.languages.length > 0
                onClicked: if (ImageText.selectRegion()) panel.selectRequested()
            }

            PillButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: "Clipboard"
                iconName: "content_paste"
                enabled: !ImageText.busy && ImageText.languages.length > 0
                onClicked: ImageText.readClipboard()
            }

            Rectangle {
                id: langTrigger
                readonly property bool interactive: !ImageText.busy && ImageText.languages.length > 0
                Layout.preferredWidth: 146
                Layout.preferredHeight: 36
                implicitHeight: 36
                radius: (langTrigger.interactive && langArea.containsPress) ? 12 : 18
                color: langTrigger.interactive
                    ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, langArea.containsPress ? 0.16 : (langArea.containsMouse || panel.langPopupOpen ? 0.14 : 0.10))
                    : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)
                border.width: panel.langPopupOpen ? 1 : 0
                border.color: Theme.accent
                scale: (langTrigger.interactive && langArea.containsPress) ? 0.97 : 1.0
                transformOrigin: Item.Center
                Accessible.name: "Recognition language: " + panel.currentLanguageName
                Accessible.role: Accessible.ComboBox

                Behavior on radius {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on color {
                    Matus.MatusColorAnim {
                        type: Matus.MatusAnim.FastEffects
                    }
                }

                Matus.MatusRipple {
                    id: langRipple
                    anchors.fill: parent
                    cornerRadius: langTrigger.radius
                    rippleColor: Matus.Theming.surfaceOn
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 4
                    z: 1

                    Matus.MatusText {
                        Layout.fillWidth: true
                        text: panel.currentLanguageName
                        size: 12
                        weight: Matus.MatusText.Weight.Medium
                        axes: ({ "wght": 500, "opsz": 13 })
                        color: langTrigger.interactive
                            ? Theme.text
                            : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48)
                        elide: Text.ElideRight
                    }

                    Matus.MatusIcon {
                        text: "expand_more"
                        font.pixelSize: 16
                        color: langTrigger.interactive
                            ? Theme.subtext
                            : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48)
                        rotation: panel.langPopupOpen ? 180 : 0

                        Behavior on rotation {
                            NumberAnimation {
                                duration: 160
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                MouseArea {
                    id: langArea
                    anchors.fill: parent
                    enabled: langTrigger.interactive
                    hoverEnabled: true
                    cursorShape: langTrigger.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPressed: (mouse) => langRipple.triggerRipple(mouse.x, mouse.y)
                    onClicked: {
                        if (panel.langPopupOpen)
                            panel.closeLanguagePicker();
                        else
                            panel.openLanguagePicker();
                    }
                }
            }
        }

        // Extracted text output pane
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Theme.glassLow
            radius: 16
            border.width: 1
            border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.22)

            ScrollView {
                anchors.fill: parent
                anchors.margins: 12
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                opacity: (ImageText.busy && !ImageText.result) ? 0.0 : 1.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                TextArea {
                    Accessible.name: "Extracted text"
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    padding: 0
                    background: null
                    text: ImageText.result
                    placeholderText: ImageText.busy ? "" : "Select a screen region or read an image from your clipboard."
                    color: Theme.text
                    placeholderTextColor: Theme.subtext
                    selectionColor: Theme.primaryContainer
                    selectedTextColor: Theme.fgPrimaryContainer
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 14
                }
            }

            RowLayout {
                anchors.centerIn: parent
                spacing: 8
                visible: ImageText.busy && !ImageText.result

                Matus.MatusIcon {
                    text: "progress_activity"
                    font.pixelSize: 18
                    color: Theme.accent

                    RotationAnimator on rotation {
                        running: ImageText.busy && !ImageText.result
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                    }
                }

                Matus.MatusText {
                    text: panel.busyLabel
                    color: Theme.subtext
                    size: 13
                    weight: Matus.MatusText.Weight.Medium
                }
            }
        }

        // Status + engine badge + char count
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 20
            spacing: 8

            Matus.MatusIcon {
                visible: ImageText.busy
                text: "progress_activity"
                font.pixelSize: 14
                color: Theme.accent
                Layout.alignment: Qt.AlignVCenter

                RotationAnimator on rotation {
                    running: ImageText.busy
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                }
            }

            Matus.MatusText {
                Layout.fillWidth: true
                text: panel.statusText
                color: ImageText.error
                    ? Theme.error
                    : ((panel.copyFeedback || ImageText.copied) && !ImageText.busy ? Theme.accent : Theme.subtext)
                size: 12
                weight: Matus.MatusText.Weight.Regular
                elide: Text.ElideRight
            }

            Rectangle {
                visible: panel.engineLabel !== ""
                implicitHeight: 18
                Layout.preferredHeight: 18
                implicitWidth: engineBadgeText.implicitWidth + 12
                radius: 9
                color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)
                Layout.alignment: Qt.AlignVCenter

                Matus.MatusText {
                    id: engineBadgeText
                    anchors.centerIn: parent
                    text: panel.engineLabel
                    color: Theme.subtext
                    size: 10
                    weight: Matus.MatusText.Weight.Medium
                    axes: ({ "wght": 500, "opsz": 12 })
                }
            }

            Matus.MatusText {
                visible: ImageText.result.length > 0
                text: ImageText.result.length.toLocaleString() + (ImageText.result.length === 1 ? " char" : " chars")
                color: Theme.subtext
                size: 11
                weight: Matus.MatusText.Weight.Regular
                Layout.alignment: Qt.AlignVCenter
            }
        }

        // Bottom actions: Clear + Retry | Copy (morph) + Translate
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PillButton {
                text: "Clear"
                enabled: (!!ImageText.result || !!ImageText.error || ImageText.hasLastCapture) && !ImageText.busy
                onClicked: {
                    panel.copyFeedback = false;
                    ImageText.clearResult();
                }
            }

            PillButton {
                text: "Retry"
                iconName: "refresh"
                enabled: ImageText.hasLastCapture && !ImageText.busy && ImageText.languages.length > 0
                onClicked: ImageText.retryLast()
            }

            Item { Layout.fillWidth: true }

            PillButton {
                text: panel.copyFeedback ? "Copied" : "Copy"
                iconName: panel.copyFeedback ? "check" : "content_copy"
                enabled: !!ImageText.result && !ImageText.busy
                onClicked: {
                    ImageText.copyResult();
                    panel.triggerCopyFeedback();
                }
            }

            PillButton {
                text: "Translate"
                iconName: "translate"
                primary: !!ImageText.result && !ImageText.busy
                enabled: !!ImageText.result && !ImageText.busy
                onClicked: panel.translateRequested(ImageText.result)
            }
        }
    }

    // Dismiss scrim for searchable language picker
    MouseArea {
        anchors.fill: parent
        visible: panel.langPopupOpen
        z: 10
        onClicked: panel.closeLanguagePicker()
    }

    // Searchable M3 language picker popup (matches TranslateModule style)
    Rectangle {
        id: langPopup
        readonly property real popupW: 248
        readonly property real maxH: Math.max(120, panel.height - y - 14)

        visible: panel.langPopupOpen || opacity > 0.01
        opacity: panel.langPopupOpen ? 1.0 : 0.0
        z: 11
        x: Math.max(14, panel.width - 14 - popupW)
        y: 14 + 36 + 8 + 36 + 6 + (panel.langPopupOpen ? 0 : -6)
        width: popupW
        height: Math.min(maxH, Math.max(88, 12 + searchRow.height + 6 + Math.max(36, langList.contentHeight) + 8))
        radius: 16
        color: Theme.glassSurface(Matus.Theming.surfaceContainerHigh, 0.96, 0.10)
        border.width: 1
        border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.45)
        clip: true

        Behavior on opacity {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        // Prevent clicks inside popup from hitting dismiss scrim
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6

            Rectangle {
                id: searchRow
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 16
                color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 6

                    Matus.MatusIcon {
                        text: "search"
                        font.pixelSize: 15
                        color: Theme.subtext
                    }

                    TextInput {
                        id: langSearchInput
                        Layout.fillWidth: true
                        text: panel.langSearch
                        onTextChanged: {
                            panel.langSearch = text;
                            if (panel.langPopupOpen) panel.highlightLanguage(0);
                        }
                        Keys.onDownPressed: panel.highlightLanguage(langList.currentIndex + 1)
                        Keys.onUpPressed: panel.highlightLanguage(langList.currentIndex - 1)
                        Keys.onReturnPressed: panel.acceptLanguage()
                        Keys.onEnterPressed: panel.acceptLanguage()
                        color: Theme.text
                        selectionColor: Theme.primaryContainer
                        selectedTextColor: Theme.fgPrimaryContainer
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 12
                        clip: true
                        verticalAlignment: TextInput.AlignVCenter

                        Matus.MatusText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !langSearchInput.text
                            text: "Search languages…"
                            color: Theme.subtext
                            size: 12
                        }

                        Keys.onEscapePressed: (event) => {
                            panel.closeLanguagePicker();
                            event.accepted = true;
                        }
                    }

                    Rectangle {
                        visible: panel.langSearch !== ""
                        implicitWidth: 22
                        implicitHeight: 22
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 11
                        color: clearSearchArea.containsMouse
                            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12)
                            : "transparent"

                        Matus.MatusIcon {
                            anchors.centerIn: parent
                            text: "close"
                            font.pixelSize: 14
                            color: Theme.subtext
                        }

                        MouseArea {
                            id: clearSearchArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                panel.langSearch = "";
                                langSearchInput.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        implicitWidth: 22
                        implicitHeight: 22
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 11
                        color: refreshLangArea.containsPress
                            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.16)
                            : (refreshLangArea.containsMouse
                                ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.10)
                                : "transparent")
                        scale: refreshLangArea.containsPress ? 0.90 : 1.0
                        transformOrigin: Item.Center

                        Behavior on scale {
                            NumberAnimation {
                                duration: 140
                                easing.type: Easing.OutCubic
                            }
                        }

                        Matus.MatusIcon {
                            anchors.centerIn: parent
                            text: "refresh"
                            font.pixelSize: 14
                            color: Theme.subtext
                        }

                        MouseArea {
                            id: refreshLangArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ImageText.loadLanguages(true)
                        }
                    }
                }
            }

            ListView {
                id: langList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                spacing: 2
                model: panel.filteredLanguages

                delegate: Rectangle {
                    id: langItem
                    required property var modelData
                    readonly property bool selected: langItem.modelData.code === ImageText.language

                    border.width: ListView.isCurrentItem && langSearchInput.activeFocus ? 1 : 0
                    border.color: Theme.accent
                    width: langList.width
                    height: 32
                    radius: 10
                    color: langItem.selected
                        ? Theme.primaryContainer
                        : (langItemArea.containsPress
                            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12)
                            : (langItemArea.containsMouse
                                ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)
                                : "transparent"))
                    scale: langItemArea.containsPress ? 0.985 : 1.0
                    transformOrigin: Item.Center

                    Behavior on scale {
                        NumberAnimation {
                            duration: 140
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on color {
                        Matus.MatusColorAnim {
                            type: Matus.MatusAnim.FastEffects
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 6

                        Matus.MatusText {
                            Layout.fillWidth: true
                            text: langItem.modelData.name
                            size: 12
                            weight: langItem.selected ? Matus.MatusText.Weight.DemiBold : Matus.MatusText.Weight.Regular
                            color: langItem.selected ? Theme.fgPrimaryContainer : Theme.text
                            elide: Text.ElideRight
                        }

                        Matus.MatusIcon {
                            visible: langItem.selected
                            text: "check"
                            font.pixelSize: 15
                            color: Theme.fgPrimaryContainer
                        }
                    }

                    MouseArea {
                        id: langItemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ImageText.language = langItem.modelData.code;
                            panel.closeLanguagePicker();
                        }
                    }
                }

                Matus.MatusText {
                    anchors.centerIn: parent
                    visible: langList.count === 0
                    text: "No matching languages"
                    color: Theme.subtext
                    size: 12
                }
            }
        }
    }
}
