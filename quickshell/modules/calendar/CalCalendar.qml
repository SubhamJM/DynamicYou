import QtQuick
import QtQuick.Layouts
import qs
import "../"
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: page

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
    readonly property bool pm: page.newHour >= 12
    readonly property int shownHour: Prefs.clock24h ? page.newHour : (page.newHour % 12 === 0 ? 12 : page.newHour % 12)
    readonly property bool past: {
        Agenda.minuteKey;
        return page.newRepeat === "" && page.gone(page.newHour, page.newMinute);
    }
    readonly property bool shown: page.visible && (!page.host || page.host.expanded)

    onShownChanged: if (page.shown) page.freshTime()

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
        return page.gone(0, 0) && !page.gone(23, 59);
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
        const next = Loc.now().getHours() + 1;
        if (page.gone(9, 0) && next < 24 && !page.gone(next, 0)) {
            page.newHour = next;
            page.hourGuessed = true;
        }
    }

    function preferUpcoming() {
        if (Prefs.clock24h || page.halfPicked || !page.past) return;
        const flipped = (page.newHour + 12) % 24;
        if (!page.gone(flipped, page.newMinute)) page.newHour = flipped;
    }

    function focusName() {
        nameInput.forceActiveFocus();
    }

    function submit() {
        const name = nameInput.text.trim();
        if (name === "" || page.past) return;
        Agenda.add(page.selected.year, page.selected.month, page.selected.day, page.newHour, page.newMinute, name, page.newRepeat);
        nameInput.text = "";
        page.newRepeat = "";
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

        width: 62
        height: 52
        onValueChanged: if (!field.activeFocus) digit.show()
        Component.onCompleted: digit.show()

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: digit.typing ? Theme.primaryContainer : Theme.surfaceHighest
            border.width: digit.typing ? 1 : 0
            border.color: Theme.accent
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }

        TextInput {
            id: field
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            maximumLength: 2
            inputMethodHints: Qt.ImhDigitsOnly
            selectByMouse: true
            color: digit.typing ? Theme.fgPrimaryContainer : Theme.text
            selectionColor: Qt.alpha(Theme.accent, 0.35)
            selectedTextColor: Theme.text
            font.family: "Google Sans Flex"
            font.pixelSize: 32
            font.weight: Font.Normal
            font.variableAxes: ({ "wght": 620 })
            font.features: ({ "tnum": 1 })
            renderType: Text.QtRendering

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
            Keys.onTabPressed: digit.nextDigit ? digit.nextDigit.take() : digit.show()
            Keys.onPressed: (e) => {
                const c = e.text.toLowerCase();
                if (c === "a" || c === "p") digit.meridiem(c === "p");
            }

            validator: RegularExpressionValidator {
                regularExpression: /[0-9]{0,2}/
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

        // Left: Borderless Month Card
        Rectangle {
            Layout.preferredWidth: 312
            Layout.fillHeight: true
            color: "transparent"

            CalMonth {
                id: month
                anchors.centerIn: parent
                cell: 36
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

        // Right: Borderless Day Agenda & Reminder Composer Card
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 15
            color: Theme.surfaceHigh

            Item {
                anchors.fill: parent
                anchors.margins: 14

                Column {
                    id: dayHead
                    width: parent.width
                    spacing: 2

                    CalText {
                        font.pixelSize: 20
                        weightAxis: 640
                        text: page.selectedDate.toLocaleDateString(I18n.locale, I18n.tr("dddd"))
                    }

                    CalText {
                        font.pixelSize: 12
                        weightAxis: 480
                        color: Theme.subtext
                        tabular: true
                        text: page.selectedDate.toLocaleDateString(I18n.locale, I18n.tr("d MMMM yyyy"))
                            + (page.dayItems.length
                                ? " · " + page.dayItems.length + (page.dayItems.length === 1 ? I18n.tr(" reminder") : I18n.tr(" reminders"))
                                : "")
                    }
                }

                Flickable {
                    id: list
                    anchors.top: dayHead.bottom
                    anchors.topMargin: 12
                    anchors.bottom: form.top
                    anchors.bottomMargin: 12
                    width: parent.width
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
                                color: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        radius: 8
                                        color: Qt.alpha(Theme.accent, 0.14)

                                        CalIcon {
                                            anchors.centerIn: parent
                                            text: modelData.repeat ? "repeat" : "notifications"
                                            font.pixelSize: 15
                                            filled: true
                                            color: Theme.accent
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
                                            font.pixelSize: 11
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
                                        onClicked: Agenda.remove(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                // Clean Empty day state
                Column {
                    visible: page.dayItems.length === 0
                    anchors.horizontalCenter: list.horizontalCenter
                    anchors.verticalCenter: list.verticalCenter
                    spacing: 10

                    Matus.MaterialShape {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 46
                        height: 46
                        shape: Matus.MaterialShape.Shape.Cookie4Sided
                        color: Qt.alpha(Theme.accent, 0.15)

                        CalIcon {
                            anchors.centerIn: parent
                            text: "event_available"
                            font.pixelSize: 22
                            color: Theme.accent
                        }
                    }

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 13
                        weightAxis: 430
                        color: Theme.subtext
                        text: I18n.tr("A free day")
                    }
                }

                // Bottom Reminder Composer
                Column {
                    id: form
                    anchors.bottom: parent.bottom
                    width: parent.width
                    spacing: 10

                    // Clean borderless pill text input
                    Rectangle {
                        id: inputPill
                        width: parent.width
                        height: 38
                        radius: 10
                        color: nameInput.activeFocus ? Qt.alpha(Theme.text, 0.095) : Qt.alpha(Theme.text, 0.055)

                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 8

                            CalIcon {
                                text: "edit_calendar"
                                font.pixelSize: 16
                                color: nameInput.activeFocus ? Theme.accent : Theme.subtext
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                CalText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    visible: nameInput.text === ""
                                    font.pixelSize: 13
                                    weightAxis: 430
                                    color: Qt.alpha(Theme.text, 0.42)
                                    text: I18n.tr("New reminder…")
                                }

                                TextInput {
                                    id: nameInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: "Google Sans Flex"
                                    font.pixelSize: 13
                                    font.weight: Font.Normal
                                    renderType: Text.QtRendering
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    selectedTextColor: Theme.onAccent
                                    clip: true
                                    onAccepted: page.submit()
                                }
                            }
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

                    // Animated Sliding Pill Repeat Bar
                    Rectangle {
                        id: repTrack
                        width: parent.width
                        height: 32
                        radius: 9
                        color: Qt.alpha(Theme.text, 0.055)

                        readonly property real segW: (width - 6) / Math.max(1, Agenda.repeatOptions.length)
                        readonly property int repIdx: {
                            for (var i = 0; i < Agenda.repeatOptions.length; i++) {
                                if (Agenda.repeatOptions[i].key === page.newRepeat) return i;
                            }
                            return 0;
                        }

                        Rectangle {
                            x: 3 + repTrack.repIdx * repTrack.segW
                            y: 3
                            width: repTrack.segW
                            height: parent.height - 6
                            radius: 6
                            color: Theme.accent
                            Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 3

                            Repeater {
                                model: Agenda.repeatOptions

                                delegate: Item {
                                    required property var modelData
                                    readonly property bool active: page.newRepeat === modelData.key
                                    width: repTrack.segW
                                    height: repTrack.height - 6

                                    CalText {
                                        anchors.centerIn: parent
                                        font.pixelSize: 11
                                        weightAxis: active ? 480 : 420
                                        color: active ? Theme.onAccent : (repMouse.containsMouse ? Theme.text : Theme.subtext)
                                        text: modelData.label
                                        Behavior on color { ColorAnimation { duration: 110 } }
                                    }

                                    MouseArea {
                                        id: repMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.newRepeat = modelData.key
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 76
                        radius: 12
                        color: Theme.bg

                        Row {
                            anchors.centerIn: parent
                            spacing: 10

                            TimeDigit {
                                id: hourDigit
                                value: page.shownHour
                                span: Prefs.clock24h ? 24 : 12
                                nextDigit: minuteDigit
                                onTyped: (v) => page.typeHour(v)
                                onMeridiem: (wantPm) => page.setPm(wantPm)
                                onAccepted: page.submit()
                            }

                            CalText {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: 27
                                weightAxis: 600
                                color: Theme.text
                                text: ":"
                            }

                            TimeDigit {
                                id: minuteDigit
                                value: page.newMinute
                                span: 60
                                onTyped: (v) => page.typeMinute(v)
                                onMeridiem: (wantPm) => page.setPm(wantPm)
                                onAccepted: page.submit()
                            }

                            Rectangle {
                                visible: !Prefs.clock24h
                                anchors.verticalCenter: parent.verticalCenter
                                width: 80
                                height: 32
                                radius: 8
                                color: Theme.surfaceHigh

                                Rectangle {
                                    x: page.pm ? 40 : 2
                                    y: 2
                                    width: 38
                                    height: 28
                                    radius: 6
                                    color: Theme.accent

                                    Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                                }

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 2
                                    anchors.rightMargin: 2

                                    Repeater {
                                        model: [I18n.tr("AM"), I18n.tr("PM")]

                                        Item {
                                            required property int index
                                            required property string modelData
                                            width: 38
                                            height: 32

                                            CalText {
                                                anchors.centerIn: parent
                                                text: modelData
                                                color: page.pm === (index === 1) ? Theme.onAccent
                                                    : periodMouse.containsMouse ? Theme.text : Theme.subtext
                                                font.pixelSize: 11
                                                weightAxis: 600
                                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                            }

                                            MouseArea {
                                                id: periodMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: page.setPm(index === 1)
                                            }
                                        }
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
                        width: parent.width
                        height: 32
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 8
                        horizontalPadding: 14
                        fontSize: 12
                        fontWeightAxis: 460
                        iconSize: 16
                        iconName: "add"
                        text: I18n.tr("Add reminder")
                        active: enabledBtn
                        enabled: enabledBtn
                        onAccentColor: Theme.onAccent
                        onClicked: page.submit()
                    }
                }
            }
        }
    }
}
