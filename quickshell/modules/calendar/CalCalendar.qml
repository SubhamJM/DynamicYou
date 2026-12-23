import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs
import "../"
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: page
    readonly property var tone: Theme.toneFor("time")

    property var host: null
    property var selected: {
        const n = Loc.now();
        return { "year": n.getFullYear(), "month": n.getMonth(), "day": n.getDate() };
    }
    readonly property date selectedDate: new Date(page.selected.year, page.selected.month, page.selected.day)
    readonly property var dayItems: {
        Agenda.checkedDay;
        return Agenda.forDay(page.selected.year, page.selected.month, page.selected.day);
    }

    property int newHour: 9
    property int newMinute: 0
    property bool hourGuessed: false
    property bool halfPicked: false
    property string newRepeat: ""
    property bool composerOpen: false
    readonly property bool showEditor: composerOpen || dayItems.length === 0
    onSelectedChanged: if (list) list.contentY = 0
    readonly property bool pm: page.newHour >= 12
    readonly property int shownHour: Prefs.clock24h ? page.newHour : (page.newHour % 12 === 0 ? 12 : page.newHour % 12)
    readonly property bool past: {
        Agenda.minuteKey;
        return page.newRepeat === "" && page.gone(page.newHour, page.newMinute);
    }
    readonly property bool shown: page.visible && (!page.host || page.host.expanded)

    onShownChanged: {
        if (page.shown) page.freshTime();
        else page.composerOpen = false;
    }

    Keys.onEscapePressed: event => {
        event.accepted = page.composerOpen;
        if (event.accepted) page.closeComposer();
    }

    function selectToday() {
        const n = Loc.now();
        page.selected = { "year": n.getFullYear(), "month": n.getMonth(), "day": n.getDate() };
        month.goToday();
        page.freshTime();
    }

    function gone(hour, minute) {
        const n = Loc.now();
        return new Date(page.selected.year, page.selected.month, page.selected.day, hour, minute)
            < new Date(n.getFullYear(), n.getMonth(), n.getDate(), n.getHours(), n.getMinutes());
    }

    function isToday() {
        const now = Loc.now();
        return page.selected.year === now.getFullYear() && page.selected.month === now.getMonth() && page.selected.day === now.getDate();
    }

    function startVisit() {
        if (nameInput.text !== "") return;
        const n = Loc.now();
        page.selected = { "year": n.getFullYear(), "month": n.getMonth(), "day": n.getDate() };
        if (!month.isCurrent) month.goToday();
        page.freshTime();
    }

    function freshTime() {
        if (nameInput.text !== "") return;
        page.newHour = 9;
        page.newMinute = 0;
        page.hourGuessed = false;
        page.halfPicked = false;
        const now = Loc.now();
        const next = now.getHours() + 1;
        if (page.gone(9, 0) && next < 24 && !page.gone(next, 0)) {
            page.newHour = next;
            page.hourGuessed = true;
        } else if (next === 24 && page.isToday()) {
            page.newHour = 23;
            page.newMinute = Math.min(59, (Math.floor(now.getMinutes() / 5) + 1) * 5);
            page.hourGuessed = true;
        }
    }

    function preferUpcoming() {
        if (Prefs.clock24h || page.halfPicked || !page.past) return;
        const flipped = (page.newHour + 12) % 24;
        if (!page.gone(flipped, page.newMinute)) page.newHour = flipped;
    }

    function focusName() {
        page.composerOpen = true;
        Qt.callLater(() => {
            if (page.composerOpen && page.shown) nameInput.forceActiveFocus();
        });
    }

    function closeComposer() {
        page.composerOpen = false;
        if (composerToggle.visible) composerToggle.forceActiveFocus();
        else page.forceActiveFocus();
    }

    function submit() {
        const name = nameInput.text.trim();
        if (name === "" || page.past) return;
        Agenda.add(page.selected.year, page.selected.month, page.selected.day, page.newHour, page.newMinute, name, page.newRepeat);
        nameInput.text = "";
        page.newRepeat = "";
        page.closeComposer();
    }

    function step(minutes) {
        page.hourGuessed = false;
        let t = (page.newHour * 60 + page.newMinute + minutes + 1440) % 1440;
        page.newHour = Math.floor(t / 60);
        page.newMinute = t % 60;
    }

    function typeHour(h) {
        page.hourGuessed = false;
        if (Prefs.clock24h) {
            page.newHour = Math.min(23, h);
        } else if (page.isToday() && !page.halfPicked) {
            const h12 = Math.min(12, h) % 12;
            page.newHour = page.gone(h12, 59) ? h12 + 12 : h12;
        } else {
            page.newHour = Math.min(12, h) % 12 + (page.pm ? 12 : 0);
            page.preferUpcoming();
        }
    }

    function typeMinute(m) {
        page.newMinute = Math.min(59, m);
        if (page.hourGuessed && page.isToday()) {
            const h = Loc.now().getHours();
            if (!page.gone(h, page.newMinute)) page.newHour = h;
            else if (h + 1 < 24) page.newHour = h + 1;
        }
        page.preferUpcoming();
    }

    function setPm(wantPm) {
        page.hourGuessed = false;
        page.halfPicked = true;
        page.newHour = page.newHour % 12 + (wantPm ? 12 : 0);
    }

    component TimeDigit: Item {
        id: digit
        property int value: 0
        property int span: 60
        property Item nextDigit: null
        required property string label
        readonly property bool typing: field.activeFocus

        signal typed(int v)
        signal meridiem(bool wantPm)
        signal accepted()

        function show() {
            field.text = String(digit.value).padStart(2, "0");
        }
        function take() {
            field.forceActiveFocus();
            field.selectAll();
        }
        function nudge(by) {
            digit.typed((digit.value + by + digit.span) % digit.span);
            digit.show();
        }

        width: 37
        height: 32
        onValueChanged: if (!field.activeFocus) digit.show()
        Component.onCompleted: digit.show()

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: digit.typing ? Qt.alpha(page.tone.accent, 0.18) : Theme.glassHighest
        }

        TextInput {
            id: field
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            maximumLength: 2
            inputMethodHints: Qt.ImhDigitsOnly
            activeFocusOnTab: true
            Accessible.name: digit.label
            selectByMouse: true
            color: Theme.text
            selectionColor: Qt.alpha(page.tone.accent, 0.35)
            selectedTextColor: Theme.text
            font.family: "Google Sans Flex"
            font.pixelSize: 18
            font.weight: Font.Normal
            font.variableAxes: ({ "wght": 620 })
            font.features: ({ "tnum": 1 })
            renderType: Text.NativeRendering

            onTextEdited: {
                if (field.text !== "") digit.typed(parseInt(field.text, 10));
                if (field.text.length === 2 && digit.nextDigit) digit.nextDigit.take();
            }
            onActiveFocusChanged: {
                if (field.activeFocus) Qt.callLater(field.selectAll);
                else digit.show();
            }
            onAccepted: digit.accepted()
            Keys.onUpPressed: digit.nudge(1)
            Keys.onDownPressed: digit.nudge(-1)
            Keys.onTabPressed: event => {
                if (digit.nextDigit) digit.nextDigit.take();
                else event.accepted = false;
            }
            Keys.onPressed: (e) => {
                const c = e.text.toLowerCase();
                if (c === "a" || c === "p") digit.meridiem(c === "p");
            }

            validator: RegularExpressionValidator {
                regularExpression: /[0-9]{0,2}/
            }
        }
    }

    component TextChoice: Controls.AbstractButton {
        id: choice
        property bool selected: false
        property bool segmented: false
        height: 32
        hoverEnabled: true
        Accessible.role: Accessible.RadioButton
        Accessible.checkable: true
        Accessible.checked: selected

        contentItem: CalText {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 12
            weightAxis: choice.selected ? 580 : 430
            color: choice.selected ? (choice.segmented ? page.tone.onAccent : page.tone.accent)
                : (choice.hovered ? Theme.text : Theme.subtext)
            text: choice.text
            elide: Text.ElideRight
        }

        background: Item {
            Rectangle {
                anchors.fill: parent
                radius: 6
                visible: choice.segmented && choice.visualFocus
                color: "transparent"
                border.width: 1
                border.color: choice.selected ? page.tone.onAccent : page.tone.accent
            }

            Rectangle {
                anchors.fill: parent
                radius: ButtonShape.radius(height, choice.down, choice.selected)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                visible: !choice.segmented
                color: Qt.alpha(page.tone.accent, choice.selected ? 0.17 : choice.hovered ? 0.09 : 0)
                border.width: choice.visualFocus ? 1 : 0
                border.color: page.tone.accent
                Behavior on color { ColorAnimation { duration: 120 } }
            }
        }
    }

    Connections {
        target: page.host
        function onExpandedChanged() {
            if (page.host && page.host.expanded) page.startVisit();
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // Fixed six-week grid keeps the month and agenda aligned.
        Rectangle {
            Layout.preferredWidth: 374
            Layout.fillHeight: true
            radius: 15
            color: Theme.glassLow

            CalMonth {
                id: month
                anchors.centerIn: parent
                cell: 46
                cellSpacing: 4
                selected: page.selected
                onTodayRequested: page.selectToday()
                onPicked: (y, m, d) => {
                    page.selected = { "year": y, "month": m, "day": d };
                    if (m !== month.monthIndex)
                        month.page(y * 12 + m > month.year * 12 + month.monthIndex ? 1 : -1);
                    page.freshTime();
                }
            }
        }

        // Right: selected day and reminder editor.
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 15
            gradient: Gradient {
                GradientStop { position: 0; color: Matus.Theming.mix(page.tone.accent, Theme.glassLow, 0.13) }
                GradientStop { position: 0.42; color: Theme.glassLow }
            }

            Item {
                anchors.fill: parent
                anchors.margins: 14

                RowLayout {
                    id: dayHead
                    width: parent.width
                    spacing: 12

                    CalText {
                        text: page.selectedDate.toLocaleDateString(I18n.locale, "dd")
                        color: page.tone.accent
                        font.pixelSize: 46
                        weightAxis: 650
                        tabular: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        CalText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: 20
                            weightAxis: 600
                            text: page.selectedDate.toLocaleDateString(I18n.locale, I18n.tr("dddd"))
                        }

                        CalText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            color: Theme.subtext
                            text: page.selectedDate.toLocaleDateString(I18n.locale, I18n.tr("MMMM yyyy"))
                                + (page.dayItems.length > 0 ? " · " + page.dayItems.length
                                    + (page.dayItems.length === 1 ? I18n.tr(" reminder") : I18n.tr(" reminders")) : "")
                        }
                    }

                    Controls.AbstractButton {
                        id: composerToggle
                        visible: page.dayItems.length > 0
                        Layout.preferredHeight: 32
                        Layout.preferredWidth: Math.max(88, toggleContents.implicitWidth + 20)
                        text: page.composerOpen ? I18n.tr("Close") : I18n.tr("Reminder")
                        Accessible.name: page.composerOpen ? I18n.tr("Close reminder editor") : I18n.tr("New reminder")
                        hoverEnabled: true
                        onClicked: page.composerOpen ? page.closeComposer() : page.focusName()

                        background: Rectangle {
                            radius: ButtonShape.radius(height, composerToggle.down, page.composerOpen)
                            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            color: page.composerOpen ? Qt.alpha(Theme.text, composerToggle.hovered ? 0.07 : 0)
                                : composerToggle.hovered ? Qt.tint(page.tone.accent, Qt.alpha(page.tone.onAccent, 0.10)) : page.tone.accent
                            border.width: composerToggle.visualFocus ? 1 : 0
                            border.color: page.composerOpen ? page.tone.accent : page.tone.onAccent
                        }

                        contentItem: Item {
                            Row {
                                id: toggleContents
                                anchors.centerIn: parent
                                spacing: 4

                                CalIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: page.composerOpen ? "close" : "add"
                                    font.pixelSize: 15
                                    color: page.composerOpen ? Theme.text : page.tone.onAccent
                                }

                                CalText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: composerToggle.text
                                    font.pixelSize: 12
                                    color: page.composerOpen ? Theme.text : page.tone.onAccent
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: agendaRule
                    anchors.top: dayHead.bottom
                    anchors.topMargin: 12
                    width: parent.width
                    height: 1
                    color: Qt.alpha(Theme.text, 0.09)
                }

                Flickable {
                    id: list
                    anchors.top: agendaRule.bottom
                    anchors.topMargin: 10
                    anchors.bottom: page.showEditor ? form.top : parent.bottom
                    anchors.bottomMargin: page.showEditor ? 12 : 0
                    width: parent.width
                    contentWidth: width
                    contentHeight: itemsCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: itemsCol
                        width: list.width
                        spacing: 6

                        Repeater {
                            model: page.dayItems

                            delegate: Rectangle {
                                required property var modelData
                                width: itemsCol.width
                                height: 50
                                radius: 10
                                color: Qt.alpha(Theme.text, 0.045)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        radius: 8
                                        color: Qt.alpha(page.tone.accent, 0.14)

                                        CalIcon {
                                            anchors.centerIn: parent
                                            text: modelData.repeat ? "repeat" : "notifications"
                                            font.pixelSize: 15
                                            filled: true
                                            color: page.tone.accent
                                        }
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        CalText {
                                            width: parent.width
                                            font.pixelSize: 13
                                            weightAxis: 460
                                            elide: Text.ElideRight
                                            text: modelData.name
                                        }

                                        CalText {
                                            width: parent.width
                                            font.pixelSize: 12
                                            weightAxis: 420
                                            color: Theme.subtext
                                            tabular: true
                                            text: Agenda.timeText(modelData) + (modelData.repeat ? " · " + Agenda.repeatText(modelData) : "")
                                        }
                                    }

                                    Matus.MatusIconButton {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        buttonSize: 32
                                        iconSize: 15
                                        iconName: "delete"
                                        flat: true
                                        iconColor: Qt.alpha(Theme.text, 0.55)
                                        hoverIconColor: Theme.colors.error || "#f38ba8"
                                        rippleColor: Theme.colors.error || "#f38ba8"
                                        Accessible.name: I18n.tr("Delete reminder")
                                        onClicked: Agenda.remove(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                Row {
                    visible: page.dayItems.length === 0
                    anchors.centerIn: list
                    spacing: 8
                    CalIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "event_available"
                        font.pixelSize: 19
                        color: page.tone.accent
                    }
                    CalText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: 13
                        color: Theme.subtext
                        text: I18n.tr("No reminders scheduled")
                    }
                }

                Column {
                    id: form
                    enabled: page.showEditor
                    opacity: page.showEditor ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    anchors.bottom: parent.bottom
                    width: parent.width
                    spacing: 12

                    Row {
                        spacing: 7
                        CalIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "add_alert"
                            color: page.tone.accent
                            font.pixelSize: 18
                        }
                        CalText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("New reminder")
                            weightAxis: 600
                            font.pixelSize: 16
                        }
                    }

                    Rectangle {
                        width: form.width
                        height: 38
                        radius: 12
                        color: nameInput.activeFocus ? Qt.tint(Theme.glassHigh, Qt.alpha(page.tone.accent, 0.10)) : Theme.glassHigh
                        border.width: 1
                        border.color: Qt.alpha(page.tone.accent, nameInput.activeFocus ? 0.48 : 0.08)
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                        CalText {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: nameInput.text === ""
                            font.pixelSize: 13
                            color: Theme.subtext
                            text: I18n.tr("Reminder name")
                        }

                        TextInput {
                            id: nameInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: "Google Sans Flex"
                            font.pixelSize: 13
                            renderType: Text.NativeRendering
                            color: Theme.text
                            selectionColor: page.tone.accent
                            selectedTextColor: page.tone.onAccent
                            clip: true
                            activeFocusOnTab: true
                            Accessible.name: I18n.tr("Reminder name")
                            onAccepted: page.submit()
                        }

                    }

                    // Past-time warning hint
                    CalText {
                        visible: page.past && nameInput.text.trim() !== ""
                        font.pixelSize: 11
                        weightAxis: 440
                        color: Theme.colors.error || "#f38ba8"
                        text: page.isToday()
                            ? I18n.tr("%1 has already gone by today", Agenda.timeText({ "hour": page.newHour, "minute": page.newMinute }))
                            : I18n.tr("That day has already gone by")
                    }

                    Rectangle {
                        id: repeatTrack
                        width: form.width
                        height: 38
                        radius: 12
                        color: Qt.alpha(Theme.text, 0.055)

                        readonly property real segmentWidth: (width - 6) / Math.max(1, Agenda.repeatOptions.length)
                        readonly property int selectedIndex: Math.max(0, Agenda.repeatOptions.findIndex(option => option.key === page.newRepeat))

                        Rectangle {
                            x: 3 + repeatTrack.selectedIndex * repeatTrack.segmentWidth
                            y: 3
                            width: repeatTrack.segmentWidth
                            height: repeatTrack.height - 6
                            radius: 9
                            color: page.tone.accent
                            Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 3

                            Repeater {
                                model: Agenda.repeatOptions

                                delegate: TextChoice {
                                    required property var modelData
                                    width: repeatTrack.segmentWidth
                                    height: repeatTrack.height - 6
                                    segmented: true
                                    selected: page.newRepeat === modelData.key
                                    text: modelData.label
                                    onClicked: page.newRepeat = modelData.key
                                }
                            }
                        }
                    }

                    Item {
                        width: form.width
                        height: 36

                        CalText {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 14
                            weightAxis: 500
                            color: Theme.text
                            text: I18n.tr("Time")
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5

                            TimeDigit {
                                id: hourDigit
                                label: I18n.tr("Hour")
                                value: page.shownHour
                                span: Prefs.clock24h ? 24 : 12
                                nextDigit: minuteDigit
                                onTyped: (v) => page.typeHour(v)
                                onMeridiem: (wantPm) => page.setPm(wantPm)
                                onAccepted: page.submit()
                            }

                            CalText {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: 15
                                weightAxis: 600
                                color: Theme.text
                                text: ":"
                            }

                            TimeDigit {
                                id: minuteDigit
                                label: I18n.tr("Minute")
                                value: page.newMinute
                                span: 60
                                onTyped: (v) => page.typeMinute(v)
                                onMeridiem: (wantPm) => page.setPm(wantPm)
                                onAccepted: page.submit()
                            }

                            Row {
                                visible: !Prefs.clock24h
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Repeater {
                                    model: [I18n.tr("AM"), I18n.tr("PM")]

                                    delegate: TextChoice {
                                        required property int index
                                        required property string modelData
                                        width: 36
                                        text: modelData
                                        selected: page.pm === (index === 1)
                                        onClicked: page.setPm(index === 1)
                                    }
                                }
                            }
                        }

                        WheelHandler {
                            onWheel: event => page.step(event.angleDelta.y > 0 ? 1 : -1)
                        }
                    }

                    MatusCtrl.MatusExpressiveButton {
                        readonly property bool enabledBtn: nameInput.text.trim() !== "" && !page.past
                        width: form.width
                        height: 32
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 12
                        accentColor: page.tone.accent
                        inactiveColor: Theme.glassHighest
                        horizontalPadding: 14
                        fontSize: 12
                        fontWeightAxis: 460
                        iconSize: 16
                        iconName: ""
                        text: I18n.tr("Add reminder")
                        active: enabledBtn
                        enabled: enabledBtn
                        onAccentColor: page.tone.onAccent
                        onClicked: page.submit()
                    }
                }
            }
        }
    }
}
