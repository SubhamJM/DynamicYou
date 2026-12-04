import QtQuick
import qs
import "../"
import "../matusnip" as Matus

Item {
    id: month
    readonly property var tone: Theme.toneFor("time")

    property int year: Loc.now().getFullYear()
    property int monthIndex: Loc.now().getMonth()
    property var selected: null
    property int cell: 38
    property int cellSpacing: 4
    readonly property int gridHeight: cell * 6 + cellSpacing * 5
    property real slideX: 0
    property bool mondayFirst: Prefs.weekStartMonday

    property int thisMonth: Loc.now().getFullYear() * 12 + Loc.now().getMonth()
    readonly property bool isCurrent: month.year * 12 + month.monthIndex === month.thisMonth
    readonly property bool todaySelected: {
        Agenda.checkedDay;
        const now = Loc.now();
        return month.selected !== null
            && month.selected.year === now.getFullYear()
            && month.selected.month === now.getMonth()
            && month.selected.day === now.getDate();
    }
    readonly property var weekdays: {
        const first = month.mondayFirst ? 1 : 0;
        return Array.from({ length: 7 }, (_, i) =>
            new Date(2024, 0, first + i).toLocaleDateString(I18n.locale, "ddd"));
    }

    readonly property var cells: {
        Agenda.checkedDay;
        const now = Loc.now();
        const lead = (new Date(month.year, month.monthIndex, 1).getDay() + (month.mondayFirst ? 6 : 0)) % 7;
        const first = new Date(month.year, month.monthIndex, 1 - lead);
        const out = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(first.getFullYear(), first.getMonth(), first.getDate() + i);
            out.push({
                "year": d.getFullYear(),
                "month": d.getMonth(),
                "day": d.getDate(),
                "other": d.getMonth() !== month.monthIndex,
                "today": d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() && d.getDate() === now.getDate(),
                "marked": Agenda.hasOn(d.getFullYear(), d.getMonth(), d.getDate())
            });
        }
        return out;
    }

    signal picked(int y, int m, int d)
    signal todayRequested()

    function page(dir) {
        let m = month.monthIndex + dir;
        let y = month.year;
        if (m < 0) {
            m = 11;
            y -= 1;
        } else if (m > 11) {
            m = 0;
            y += 1;
        }
        month.year = y;
        month.monthIndex = m;
        slideIn.from = dir * 36;
        slideIn.restart();
    }

    function goToday() {
        const n = Loc.now();
        if (month.year === n.getFullYear() && month.monthIndex === n.getMonth())
            return;
        const dir = (n.getFullYear() * 12 + n.getMonth()) >= (month.year * 12 + month.monthIndex) ? 1 : -1;
        month.year = n.getFullYear();
        month.monthIndex = n.getMonth();
        slideIn.from = dir * 36;
        slideIn.restart();
    }

    implicitWidth: month.cell * 7 + month.cellSpacing * 6
    implicitHeight: head.height + 8 + weekRow.height + month.gridHeight

    Connections {
        target: Agenda
        function onCheckedDayChanged() {
            const n = Loc.now();
            const now = n.getFullYear() * 12 + n.getMonth();
            if (now === month.thisMonth) return;
            if (month.isCurrent) {
                month.year = n.getFullYear();
                month.monthIndex = n.getMonth();
            }
            month.thisMonth = now;
        }
    }

    NumberAnimation {
        id: slideIn
        target: month
        property: "slideX"
        to: 0
        duration: 240
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Matus.MatusMotion.curveEmphasizedDecel
    }

    // Header: Month Year + Nav pills
    Item {
        id: head
        width: parent.width
        height: 36

        Item {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: titleLabels.implicitWidth
            height: 32
            transform: Translate { x: month.slideX * 0.24 }

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: Qt.alpha(month.tone.accent, titleMouse.containsMouse ? 0.10 : 0)
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }

            MouseArea {
                id: titleMouse
                anchors.fill: parent
                z: 1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: month.todayRequested()
            }

            Row {
                id: titleLabels
                anchors.centerIn: parent
                spacing: 6

                CalText {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 20
                    weightAxis: 670
                    color: Theme.text
                    text: new Date(month.year, month.monthIndex, 1).toLocaleDateString(Qt.locale(), "MMMM")
                }

                CalText {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 13
                    weightAxis: 560
                    color: Theme.subtext
                    tabular: true
                    text: String(month.year)
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Matus.MatusIconButton {
                visible: !month.isCurrent || (month.selected !== null && !month.todaySelected)
                buttonSize: 32
                flat: true
                iconSize: 16
                iconName: "today"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Morph
                bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                hoverColor: Qt.alpha(month.tone.accent, 0.22)
                iconColor: month.tone.accent
                hoverIconColor: month.tone.accent
                rippleColor: month.tone.accent
                onClicked: month.todayRequested()
            }

            Matus.MatusIconButton {
                buttonSize: 32
                flat: true
                iconSize: 18
                iconName: "chevron_left"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Morph
                bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                hoverColor: Qt.alpha(month.tone.accent, 0.22)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: month.tone.accent
                onClicked: month.page(-1)
            }

            Matus.MatusIconButton {
                buttonSize: 32
                flat: true
                iconSize: 18
                iconName: "chevron_right"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Morph
                bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                hoverColor: Qt.alpha(month.tone.accent, 0.22)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: month.tone.accent
                onClicked: month.page(1)
            }
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse
        onWheel: event => {
            if (event.angleDelta.y !== 0)
                month.page(event.angleDelta.y > 0 ? -1 : 1);
        }
    }

    Item {
        id: body
        anchors.top: head.bottom
        anchors.topMargin: 8
        width: parent.width
        height: weekRow.height + month.gridHeight
        clip: true

        Item {
            x: month.slideX
            width: parent.width
            height: parent.height
            opacity: Math.max(0.2, 1 - Math.abs(month.slideX) / 48)

            Row {
                id: weekRow
                width: parent.width
                height: 22
                spacing: month.cellSpacing

                Repeater {
                    model: month.weekdays

                    CalText {
                        required property var modelData
                        width: month.cell
                        height: weekRow.height
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 11
                        weightAxis: 620
                        color: Theme.subtext
                        text: modelData
                    }
                }
            }

            Grid {
                anchors.top: weekRow.bottom
                columns: 7
                spacing: month.cellSpacing

                Repeater {
                    model: month.cells

                    Item {
                        id: dayCell
                        required property var modelData
                        readonly property bool isSelected: month.selected !== null
                            && month.selected.year === modelData.year
                            && month.selected.month === modelData.month
                            && month.selected.day === modelData.day

                        width: month.cell
                        height: month.cell

                        Rectangle {
                            anchors.centerIn: parent
                            width: month.cell - 2
                            height: width
                            radius: dayMouse.pressed ? 9 : width / 2
                            color: dayCell.isSelected
                                ? (dayCell.modelData.today ? "transparent" : month.tone.accent)
                                : Qt.alpha(month.tone.accent, dayMouse.containsMouse ? 0.14 : 0)
                            border.width: dayCell.modelData.today && !dayCell.isSelected ? 1 : 0
                            border.color: month.tone.accent
                            scale: dayMouse.pressed ? 0.94 : 1.0

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }

                        Loader {
                            anchors.centerIn: parent
                            width: month.cell - 1
                            height: width
                            active: dayCell.modelData.today && dayCell.isSelected
                            scale: dayMouse.pressed ? 0.89 : 1
                            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                            sourceComponent: Matus.MaterialShape {
                                shape: dayMouse.pressed ? Matus.MaterialShape.Shape.Circle : Matus.MaterialShape.Shape.Cookie9Sided
                                color: month.tone.accent
                            }
                        }

                        CalText {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: dayCell.modelData.marked ? -3 : 0
                            font.pixelSize: 15
                            weightAxis: dayCell.modelData.today ? 700 : (dayCell.isSelected ? 640 : 520)
                            tabular: true
                            color: dayCell.isSelected ? month.tone.onAccent
                                : dayCell.modelData.today ? month.tone.accent
                                : dayCell.modelData.other ? Qt.alpha(Theme.text, 0.38) : Theme.text
                            text: String(dayCell.modelData.day)
                        }

                        // Subtle reminder dot indicator
                        Rectangle {
                            visible: dayCell.modelData.marked
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 3
                            width: 4
                            height: 4
                            radius: 2
                            color: dayCell.isSelected
                                ? month.tone.onAccent
                                : (dayCell.modelData.other ? Qt.alpha(month.tone.accent, 0.45) : month.tone.accent)
                        }

                        MouseArea {
                            id: dayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: month.picked(dayCell.modelData.year, dayCell.modelData.month, dayCell.modelData.day)
                        }
                    }
                }
            }
        }
    }
}
