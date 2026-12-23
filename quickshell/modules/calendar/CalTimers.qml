import QtQuick
import QtQuick.Layouts
import qs
import "../"
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: page
    readonly property var tone: Theme.toneFor("time")

    property var host: null
    property string focusId: ""
    property int setup: 300
    readonly property var focused: {
        if (page.focusId === "new") return null;
        let f = Chrono.timers.find((t) => t.id === page.focusId);
        if (!f) f = Chrono.timers.find((t) => t.running);
        return f || null;
    }
    readonly property real remainMs: page.focused ? Chrono.remaining(page.focused) : page.setup * 1000
    readonly property real totalMs: page.focused ? page.focused.total : page.setup * 1000
    readonly property bool shown: page.visible && (!page.host || page.host.expanded)

    function spanText(ms) {
        const m = Math.round(ms / 60000);
        return m >= 60 ? Math.floor(m / 60) + " h" + (m % 60 ? " " + (m % 60) + " min" : "") : m + " min";
    }

    function toggleTimer(timer) {
        if (!timer) return;
        if (!timer.running && timer.left <= 0) {
            Chrono.update(timer.id, t => {
                t.left = t.total;
                t.endsAt = Date.now() + t.total;
                t.running = true;
            });
        } else {
            Chrono.toggle(timer.id);
        }
    }

    function start(seconds) {
        if (seconds <= 0 || seconds > 86400) return;
        Chrono.addTimer(seconds, seconds % 60 ? Chrono.countdown(seconds * 1000) : "");
        page.focusId = Chrono.timers[Chrono.timers.length - 1].id;
    }

    onShownChanged: {
        if (page.shown) Chrono.rollDay();
        else pomo.tuning = false;
    }

    component PomoStepper: Item {
        id: st
        property string label: ""
        property int value: 0
        property int from: 0
        property int to: 10
        property int step: 1
        property string zeroText: ""
        signal moved(int v)

        function nudge(by) {
            const v = Math.max(st.from, Math.min(st.to, st.value + by * st.step));
            if (v !== st.value) st.moved(v);
        }

        implicitHeight: 30

        CalText {
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: 12
            weightAxis: 520
            color: Theme.subtext
            text: st.label
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Rectangle {
                width: 24
                height: 24
                radius: 12
                color: decMouse.containsMouse && st.value > st.from ? Qt.alpha(Theme.text, 0.10) : Qt.alpha(Theme.text, 0.05)

                CalIcon {
                    anchors.centerIn: parent
                    text: "remove"
                    font.pixelSize: 14
                    color: st.value > st.from ? Theme.text : Qt.alpha(Theme.text, 0.30)
                }
                MouseArea {
                    id: decMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: st.value > st.from ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: st.nudge(-1)
                }
            }

            CalText {
                anchors.verticalCenter: parent.verticalCenter
                width: 32
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 12
                weightAxis: 640
                tabular: true
                text: st.value === 0 && st.zeroText !== "" ? st.zeroText : String(st.value)
            }

            Rectangle {
                width: 24
                height: 24
                radius: 12
                color: incMouse.containsMouse && st.value < st.to ? Qt.alpha(Theme.text, 0.10) : Qt.alpha(Theme.text, 0.05)

                CalIcon {
                    anchors.centerIn: parent
                    text: "add"
                    font.pixelSize: 14
                    color: st.value < st.to ? Theme.text : Qt.alpha(Theme.text, 0.30)
                }
                MouseArea {
                    id: incMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: st.value < st.to ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: st.nudge(1)
                }
            }
        }

        WheelHandler {
            onWheel: (e) => st.nudge(e.angleDelta.y > 0 ? 1 : -1)
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // Left: Borderless Main Countdown Dial Card
        Rectangle {
            id: dialCard
            Layout.preferredWidth: 342
            Layout.fillHeight: true
            radius: 15
            color: Theme.glassLow

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                visible: !page.focused
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    CalText {
                        Layout.fillWidth: true
                        font.pixelSize: 18
                        weightAxis: 480
                        text: I18n.tr("New timer")
                    }
                    CalIcon {
                        text: "notifications"
                        font.pixelSize: 15
                        color: page.tone.accent
                    }
                    CalText {
                        property date now: Loc.now()
                        Timer {
                            interval: 1000
                            repeat: true
                            triggeredOnStart: true
                            running: page.shown && !page.focused
                            onTriggered: parent.now = Loc.now()
                        }
                        text: new Date(now.getTime() + page.setup * 1000).toLocaleTimeString(I18n.locale, Prefs.clock24h ? "HH:mm" : "h:mm AP")
                        color: Theme.subtext
                        tabular: true
                        font.pixelSize: 12
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 100
                        radius: 14
                        color: Qt.alpha(page.tone.accent, 0.085)
                    }
                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: [3600, 60, 1]
                            delegate: FocusScope {
                                id: unit
                                required property int index
                                required property int modelData
                                width: parent.width / 3
                                height: parent.height
                                activeFocusOnTab: true
                                Rectangle {
                                    visible: unit.index > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 1
                                    height: 48
                                    color: Qt.alpha(Theme.text, 0.14)
                                }
                                readonly property int value: Math.floor(page.setup / modelData) % (index === 0 ? 25 : 60)
                                readonly property int limit: index === 0 ? 24 : 59
                                readonly property string label: [I18n.tr("Hours"), I18n.tr("Minutes"), I18n.tr("Seconds")][index]
                                function change(delta) {
                                    field.firstDigit = -1;
                                    page.setup = Math.max(0, Math.min(86400, page.setup + delta * modelData));
                                }
                                Keys.onUpPressed: change(1)
                                Keys.onDownPressed: change(-1)
                                WheelHandler {
                                    target: null
                                    onWheel: e => {
                                        if (e.angleDelta.y) unit.change(e.angleDelta.y > 0 ? 1 : -1);
                                    }
                                }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    TextInput {
                                        id: field
                                        width: unit.width - 8
                                        horizontalAlignment: Text.AlignHCenter
                                        text: String(unit.value).padStart(2, "0")
                                        font.family: "Google Sans Flex"
                                        font.pixelSize: 46
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        renderType: Text.NativeRendering
                                        color: unit.value > 0 || field.activeFocus ? page.tone.accent : Theme.text
                                        selectionColor: page.tone.accent
                                        selectedTextColor: page.tone.onAccent
                                        maximumLength: 2
                                        focus: true
                                        Accessible.name: unit.label
                                        // Keep the value padded without reformatting halfway through a pair of digits.
                                        readOnly: true
                                        property int firstDigit: -1
                                        Timer {
                                            id: digitTimeout
                                            interval: 1400
                                            onTriggered: field.firstDigit = -1
                                        }
                                        onActiveFocusChanged: {
                                            firstDigit = -1;
                                            if (activeFocus) Qt.callLater(selectAll);
                                            else deselect();
                                        }
                                        Keys.onPressed: event => {
                                            if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                                                const digit = event.key - Qt.Key_0;
                                                const pair = firstDigit * 10 + digit;
                                                const next = pair >= 0 && pair <= unit.limit ? pair : digit;
                                                unit.change(next - unit.value);
                                                firstDigit = pair >= 0 ? -1 : digit;
                                                digitTimeout.restart();
                                                selectAll();
                                            } else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
                                                firstDigit = -1;
                                                unit.change(-unit.value);
                                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                page.forceActiveFocus();
                                            } else return;
                                            event.accepted = true;
                                        }
                                    }
                                    CalText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        font.pixelSize: 12
                                        text: unit.label
                                        color: Theme.subtext
                                    }
                                }
                                Repeater {
                                    model: [1, -1]
                                    delegate: MatusCtrl.MatusExpressiveButton {
                                        required property int modelData
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.verticalCenterOffset: -modelData * 76
                                        width: 60
                                        buttonHeight: 32
                                        showText: false
                                        fixedRounding: true
                                        fixedRadius: 16
                                        inactiveColor: isHovered ? Qt.alpha(page.tone.accent, 0.14) : "transparent"
                                        CalIcon {
                                            anchors.centerIn: parent
                                            text: "keyboard_arrow_up"
                                            rotation: parent.modelData > 0 ? 0 : 180
                                            font.pixelSize: 23
                                            color: parent.isHovered ? page.tone.accent : Theme.text
                                        }
                                        Accessible.name: unit.label + (modelData > 0 ? " +" : " −")
                                        enabled: modelData > 0 ? page.setup < 86400 : page.setup >= unit.modelData
                                        onClicked: unit.change(modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [1, 5, 10, 15, 30]
                        delegate: MatusCtrl.MatusExpressiveButton {
                            required property int modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            buttonHeight: 32
                            horizontalPadding: 4
                            fixedRounding: true
                            fixedRadius: 10
                            text: I18n.tr("%1m", modelData)
                            onClicked: page.start(modelData * 60)
                        }
                    }
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    buttonHeight: 32
                    active: true
                    enabled: page.setup > 0
                    accentColor: page.tone.accent
                    onAccentColor: page.tone.onAccent
                    iconName: "play_arrow"
                    text: I18n.tr("Start") + "  ·  " + Chrono.countdown(page.setup * 1000)
                    onClicked: page.start(page.setup)
                }
            }

            CalText {
                visible: !!page.focused
                x: 14
                y: 14
                font.pixelSize: 18
                weightAxis: 640
                text: page.focused ? (page.focused.label || I18n.tr("Timer")) : I18n.tr("New timer")
            }

            Item {
                id: dial
                visible: !!page.focused
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -6
                width: Math.min(parent.width - 52, parent.height - 128)
                height: width

                CalRing {
                    anchors.fill: parent
                    thickness: 7
                    dialMarks: true
                    value: page.totalMs > 0 ? page.remainMs / page.totalMs : 0
                    progressColor: (page.focused && page.remainMs <= 0) ? (Theme.colors.error || "#f38ba8") : page.tone.accent
                    trackColor: Qt.alpha(Theme.text, 0.10)
                    Behavior on value {
                        enabled: page.shown
                        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 2

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: page.remainMs >= 3600000 ? 36 : 50
                        renderType: Text.NativeRendering
                        weightAxis: 660
                        tabular: true
                        color: (page.focused && page.remainMs <= 0) ? (Theme.colors.error || "#f38ba8") : Theme.text
                        text: Chrono.countdown(page.remainMs)
                    }

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 11
                        weightAxis: 520
                        color: Theme.subtext
                        tabular: true
                        text: {
                            if (!page.focused) return I18n.tr("Scroll to adjust");
                            if (page.remainMs <= 0) return I18n.tr("Done");
                            if (!page.focused.running) return I18n.tr("Paused");
                            const end = new Date(Loc.nowMs() + page.remainMs);
                            return I18n.tr("Ends %1", end.toLocaleTimeString(I18n.locale, Prefs.clock24h ? "HH:mm" : "h:mm AP"));
                        }
                    }
                }

            }

            RowLayout {
                visible: !!page.focused
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 14
                spacing: 8
                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    buttonHeight: 32
                    text: "+1:00"
                    onClicked: Chrono.extend(page.focused.id, 60)
                }
                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    buttonHeight: 32
                    text: I18n.tr("Reset")
                    onClicked: Chrono.reset(page.focused.id)
                }
                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    buttonHeight: 32
                    active: true
                    accentColor: page.tone.accent
                    onAccentColor: page.tone.onAccent
                    iconName: page.remainMs <= 0 ? "replay" : page.focused?.running ? "pause" : "play_arrow"
                    text: page.remainMs <= 0 ? I18n.tr("Restart") : page.focused?.running ? I18n.tr("Pause") : I18n.tr("Resume")
                    onClicked: page.toggleTimer(page.focused)
                }
            }
        }

        // Right Column: Pomodoro + Timers List
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                id: pomo
                property bool tuning: false
                readonly property int restingHeight: 172
                readonly property real t: Math.max(0, Math.min(1, (height - restingHeight) / Math.max(1, parent.height - restingHeight)))
                width: parent.width
                height: pomo.tuning ? parent.height : restingHeight
                radius: 15
                color: Theme.glassLow
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Matus.Theming.mix(page.tone.accent, Theme.glassLow, 0.09) }
                    GradientStop { position: 1; color: Theme.glassLow }
                }

                Behavior on height { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }


                Column {
                    id: pomoHead
                    x: 14
                    y: 14
                    spacing: 2

                    Row {
                        spacing: 8

                        CalIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Chrono.pomoPhase === "focus" ? "psychiatry" : (Chrono.pomoActive ? "coffee" : "timer")
                            font.pixelSize: 18
                            filled: true
                            color: page.tone.accent
                        }

                        CalText {
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 17
                            weightAxis: 640
                            text: Chrono.pomoActive ? Chrono.phaseLabel(Chrono.pomoPhase) : I18n.tr("Pomodoro")
                        }
                    }

                    CalText {
                        font.pixelSize: 11
                        weightAxis: 430
                        color: Theme.subtext
                        tabular: true
                        text: I18n.tr("%1 min focus · %2 min break · %3 rounds", Prefs.pomodoroFocus, Prefs.pomodoroShort, Prefs.pomodoroRounds)
                    }

                    CalText {
                        visible: Prefs.pomodoroGoal > 0 || Chrono.pomoToday > 0
                        font.pixelSize: 11
                        weightAxis: Chrono.pomoGoalMet ? 480 : 430
                        color: Chrono.pomoGoalMet ? page.tone.accent : Theme.subtext
                        tabular: true
                        text: {
                            const n = Chrono.pomoToday;
                            const bits = [Prefs.pomodoroGoal > 0 ? I18n.tr("%1 of %2 today", n, Prefs.pomodoroGoal) : n + (n === 1 ? I18n.tr(" session today") : I18n.tr(" sessions today"))];
                            if (Chrono.pomoTodayMs > 0) bits.push(I18n.tr("%1 focused", page.spanText(Chrono.pomoTodayMs)));
                            return bits.join(" · ");
                        }
                    }
                }

                Matus.MatusIconButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: 14
                    buttonSize: 32
                    iconSize: 16
                    iconName: pomo.tuning ? "close" : "tune"
                    active: pomo.tuning
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Morph
                    bgColor: pomo.tuning ? page.tone.accent : Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                    hoverColor: pomo.tuning ? page.tone.accent : Qt.alpha(page.tone.accent, 0.22)
                    iconColor: pomo.tuning ? page.tone.onAccent : Theme.subtext
                    hoverIconColor: pomo.tuning ? page.tone.onAccent : Theme.text
                    rippleColor: pomo.tuning ? page.tone.onAccent : page.tone.accent
                    onClicked: pomo.tuning = !pomo.tuning
                }

                // Expanded Pomodoro Tuning Section
                Item {
                    anchors.top: pomoHead.bottom
                    anchors.topMargin: 10
                    anchors.bottom: pomoCount.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    visible: opacity > 0
                    opacity: Math.max(0, (pomo.t - 0.35) / 0.65)
                    enabled: pomo.tuning
                    clip: true

                    Column {
                        width: parent.width
                        spacing: 8

                        Row {
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: Chrono.pomoPresets
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: Chrono.pomoPreset === modelData.key
                                    width: (parent.width - parent.spacing * (Chrono.pomoPresets.length - 1)) / Chrono.pomoPresets.length
                                    height: 32
                                    radius: 9
                                    color: sel ? page.tone.accent : Qt.alpha(Theme.text, 0.06)

                                    CalText {
                                        id: ppTxt
                                        anchors.centerIn: parent
                                        font.pixelSize: 11
                                        weightAxis: sel ? 640 : 520
                                        color: sel ? page.tone.onAccent : Theme.subtext
                                        text: modelData.label
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Chrono.pomoUsePreset(modelData.key)
                                    }
                                }
                            }
                        }

                        Grid {
                            id: lengths
                            readonly property real cellW: (width - columnSpacing) / 2
                            width: parent.width
                            columns: 2
                            columnSpacing: 14
                            rowSpacing: 4

                            PomoStepper { width: lengths.cellW; label: I18n.tr("Focus"); from: 5; to: 90; step: 5; value: Prefs.pomodoroFocus; onMoved: (v) => Prefs.pomodoroFocus = v }
                            PomoStepper { width: lengths.cellW; label: I18n.tr("Rounds"); from: 2; to: 8; value: Prefs.pomodoroRounds; onMoved: (v) => Prefs.pomodoroRounds = v }
                            PomoStepper { width: lengths.cellW; label: I18n.tr("Break"); from: 1; to: 30; value: Prefs.pomodoroShort; onMoved: (v) => Prefs.pomodoroShort = v }
                            PomoStepper { width: lengths.cellW; label: I18n.tr("Long break"); from: 5; to: 60; step: 5; value: Prefs.pomodoroLong; onMoved: (v) => Prefs.pomodoroLong = v }
                            PomoStepper { width: lengths.cellW; label: I18n.tr("Daily goal"); to: 16; zeroText: I18n.tr("Off"); value: Prefs.pomodoroGoal; onMoved: (v) => Prefs.pomodoroGoal = v }
                        }

                        Flow {
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: [
                                    { label: I18n.tr("Auto breaks"), active: Prefs.pomodoroAutoStart, toggle: () => Prefs.pomodoroAutoStart = !Prefs.pomodoroAutoStart },
                                    { label: I18n.tr("Auto focus"), active: Prefs.pomodoroAutoFocus, toggle: () => Prefs.pomodoroAutoFocus = !Prefs.pomodoroAutoFocus },
                                    { label: I18n.tr("Repeat sets"), active: Prefs.pomodoroRepeat, toggle: () => Prefs.pomodoroRepeat = !Prefs.pomodoroRepeat },
                                    { label: I18n.tr("Do not disturb"), active: Prefs.pomodoroSilence, toggle: () => Prefs.pomodoroSilence = !Prefs.pomodoroSilence }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    width: (parent.width - parent.spacing) / 2
                                    height: 32
                                    radius: 9
                                    color: modelData.active ? page.tone.accent : Theme.glassHighest

                                    CalText {
                                        id: optTxt
                                        anchors.centerIn: parent
                                        font.pixelSize: 11
                                        weightAxis: modelData.active ? 620 : 500
                                        color: modelData.active ? page.tone.onAccent : Theme.text
                                        text: modelData.label
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: modelData.toggle()
                                    }
                                }
                            }
                        }
                    }
                }

                CalText {
                    id: pomoCount
                    color: Theme.text
                    x: 14
                    anchors.bottom: dots.top
                    anchors.bottomMargin: 6
                    renderType: Text.NativeRendering
                    font.pixelSize: text.length > 5 ? 32 : 42
                    weightAxis: 660
                    tabular: true
                    text: Chrono.countdown(Chrono.pomoActive ? Chrono.pomoRemaining : Prefs.pomodoroFocus * 60000)
                }

                Row {
                    id: dots
                    x: 14
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 18
                    spacing: 5

                    Repeater {
                        model: Prefs.pomodoroRounds
                        delegate: Rectangle {
                            required property int index
                            readonly property bool done: Chrono.pomoPhase === "long" || index < Chrono.pomoRound % Math.max(1, Prefs.pomodoroRounds)
                            readonly property bool current: Chrono.pomoPhase === "focus" && index === Chrono.pomoRound % Math.max(1, Prefs.pomodoroRounds)
                            anchors.verticalCenter: parent.verticalCenter
                            width: current ? 22 : 10
                            height: 4
                            radius: 2
                            color: done || current ? page.tone.accent : Qt.alpha(Theme.text, 0.18)
                            Behavior on width { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 14
                    spacing: 6

                    Repeater {
                        model: Chrono.pomoActive ? [
                            { icon: "more_time", fn: () => Chrono.pomoExtend(60) },
                            { icon: "stop", fn: () => Chrono.pomoStop() },
                            { icon: "skip_next", fn: () => Chrono.pomoSkip() }
                        ] : []

                        delegate: Matus.MatusIconButton {
                            required property var modelData
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: 32
                            iconSize: 16
                            iconName: modelData.icon
                            restShape: Matus.MaterialShape.Shape.Circle
                            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                            engage: Matus.MatusIconButton.Engage.Morph
                            bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                            hoverColor: Qt.alpha(page.tone.accent, 0.22)
                            iconColor: Theme.text
                            hoverIconColor: Theme.text
                            rippleColor: page.tone.accent
                            onClicked: modelData.fn()
                        }
                    }

                    Rectangle {
                        id: pomoPlayPill
                        anchors.verticalCenter: parent.verticalCenter
                        width: 60
                        height: 32
                        readonly property real targetRad: pomoPlayMouse.pressed ? 7 : (Chrono.pomoRunning ? 9 : 12)
                        topLeftRadius: targetRad
                        topRightRadius: targetRad
                        bottomLeftRadius: targetRad
                        bottomRightRadius: targetRad
                        color: page.tone.accent
                        scale: pomoPlayMouse.pressed ? 0.985 : (pomoPlayMouse.containsMouse ? 1.015 : 1.0)
                        Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                        Matus.MatusRipple {
                            id: pomoPlayRipple
                            anchors.fill: parent
                            topLeftRadius: pomoPlayPill.topLeftRadius
                            topRightRadius: pomoPlayPill.topRightRadius
                            bottomLeftRadius: pomoPlayPill.bottomLeftRadius
                            bottomRightRadius: pomoPlayPill.bottomRightRadius
                            rippleColor: page.tone.onAccent
                        }

                        CalIcon {
                            anchors.centerIn: parent
                            text: Chrono.pomoRunning ? "pause" : "play_arrow"
                            font.pixelSize: 20
                            filled: true
                            color: page.tone.onAccent
                            z: 2
                        }
                        MouseArea {
                            id: pomoPlayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: (mouse) => pomoPlayRipple.triggerRipple(mouse.x, mouse.y)
                            onClicked: Chrono.pomoToggle()
                        }
                    }
                }
            }

            // Bottom Right: Active Timers Card
            Rectangle {
                anchors.top: pomo.bottom
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                width: parent.width
                visible: opacity > 0
                opacity: 1 - Math.min(1, pomo.t * 2.5)
                enabled: !pomo.tuning
                radius: 15
                color: Theme.glassLow

                RowLayout {
                    id: listHead
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 14
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14

                    CalText {
                        font.pixelSize: 17
                        weightAxis: 480
                        color: Theme.text
                        text: I18n.tr("Timers")
                    }

                    Item { Layout.fillWidth: true }

                    MatusCtrl.MatusExpressiveButton {
                        visible: !!page.focused
                        buttonHeight: 32
                        text: I18n.tr("New timer")
                        iconName: "add"
                        onClicked: page.focusId = "new"
                    }

                    MatusCtrl.MatusExpressiveButton {
                        visible: Chrono.timers.some((t) => !t.running && t.left <= 0)
                        buttonHeight: 32
                        height: 32
                        squareRadius: 9
                        horizontalPadding: 10
                        fontSize: 11
                        fontWeightAxis: 450
                        text: I18n.tr("Clear done")
                        onClicked: Chrono.clearFinished()
                    }
                }

                Column {
                    visible: !Chrono.timers.length
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: listHead.height / 2
                    spacing: 8
                    CalIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "hourglass_empty"
                        color: page.tone.accent
                        font.pixelSize: 32
                    }
                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: I18n.tr("No active timers")
                    }
                    CalText {
                        color: Theme.subtext
                        font.pixelSize: 12
                        text: I18n.tr("Tap a preset to start immediately")
                    }
                }

                Flickable {
                    visible: Chrono.timers.length > 0
                    anchors.top: listHead.bottom
                    anchors.topMargin: 10
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottomMargin: 14
                    contentHeight: timerCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: timerCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: Chrono.timers

                            delegate: Rectangle {
                                required property var modelData
                                readonly property real rem: Chrono.remaining(modelData)
                                readonly property bool isFocus: page.focused !== null && page.focused.id === modelData.id

                                width: timerCol.width
                                height: 50
                                radius: 14
                                color: isFocus || timerMouse.containsMouse
                                    ? Matus.Theming.withAlpha(page.tone.accent, isFocus ? 0.15 : 0.08)
                                    : Theme.glassHighest
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                                MouseArea {
                                    id: timerMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.focusId = modelData.id
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 10

                                    CalRing {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        thickness: 4
                                        value: modelData.total > 0 ? rem / modelData.total : 0
                                        progressColor: rem <= 0 ? (Theme.colors.error || "#f38ba8") : page.tone.accent
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        CalText {
                                            font.pixelSize: 14
                                            weightAxis: 640
                                            tabular: true
                                            text: Chrono.countdown(rem)
                                        }

                                        CalText {
                                            font.pixelSize: 11
                                            weightAxis: 480
                                            color: Theme.subtext
                                            text: (modelData.label || I18n.tr("Timer")) + (rem <= 0 ? I18n.tr(" · done") : (modelData.running ? "" : I18n.tr(" · paused")))
                                        }
                                    }

                                    Matus.MatusIconButton {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        buttonSize: 32
                                        iconSize: 15
                                        iconName: rem <= 0 ? "replay" : (modelData.running ? "pause" : "play_arrow")
                                        iconFill: 1
                                        bgColor: Qt.alpha(Theme.text, 0.08)
                                        hoverColor: Qt.alpha(page.tone.accent, 0.22)
                                        iconColor: Theme.text
                                        hoverIconColor: Theme.text
                                        rippleColor: page.tone.accent
                                        onClicked: page.toggleTimer(modelData)
                                    }

                                    Matus.MatusIconButton {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        buttonSize: 32
                                        iconSize: 15
                                        iconName: "close"
                                        flat: true
                                        iconColor: Theme.subtext
                                        hoverIconColor: Theme.colors.error || "#f38ba8"
                                        rippleColor: Theme.colors.error || "#f38ba8"
                                        onClicked: Chrono.remove(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
