// Month navigation and today marker adapted from Caelestia 435cc227 (licenses/Caelestia.txt).
import QtQuick
import qs
import "../"
import "../matusnip" as Matus

Item {
    id: month
    readonly property color weekend: Theme.m3.tertiary ?? month.tone.accent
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
        slideIn.from = dir * 20;
        slideIn.restart();
    }

    function goToday() {
        const n = Loc.now();
        if (month.year === n.getFullYear() && month.monthIndex === n.getMonth())
            return;
        const dir = (n.getFullYear() * 12 + n.getMonth()) >= (month.year * 12 + month.monthIndex) ? 1 : -1;
        month.year = n.getFullYear();
        month.monthIndex = n.getMonth();
        slideIn.from = dir * 20;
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
        duration: 185
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Matus.MatusMotion.curveEmphasizedDecel
    }

    // Caelestia's month navigation, wired to the selected reminder date.
    Item {
        id: head
        width: parent.width
        height: 40

        Matus.MatusIconButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            Accessible.name: I18n.tr("Previous month")
            buttonSize: 32
            flat: false
            iconSize: 20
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
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            Accessible.name: I18n.tr("Next month")
            buttonSize: 32
            flat: false
            iconSize: 20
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

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(parent.width - 80, titleLabels.implicitWidth + 28)
            height: 32
            transform: Translate { x: month.slideX * 0.24 }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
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
                spacing: 8

                CalText {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 20
                    weightAxis: 670
                    color: month.tone.accent
                    font.variableAxes: ({ "wght": 600 })
                    text: new Date(month.year, month.monthIndex, 1).toLocaleDateString(I18n.locale, "MMMM")
                }

                CalText {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 16
                    weightAxis: 560
                    color: Theme.subtext
                    tabular: true
                    text: String(month.year)
                }
            }
        }

    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton
        onClicked: month.todayRequested()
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
            opacity: Math.max(0.2, 1 - Math.abs(month.slideX) / 32)

            Row {
                id: weekRow
                width: parent.width
                height: 36
                spacing: month.cellSpacing

                Repeater {
                    model: month.weekdays

                    CalText {
                        required property var modelData
                        required property int index
                        width: month.cell
                        height: weekRow.height
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 11
                        weightAxis: 620
                        color: (month.mondayFirst ? index >= 5 : index === 0 || index === 6) ? month.weekend : Theme.subtext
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
                        required property int index
                        readonly property bool weekend: month.mondayFirst ? index % 7 >= 5 : index % 7 === 0 || index % 7 === 6
                        required property var modelData
                        readonly property bool isSelected: month.selected !== null
                            && month.selected.year === modelData.year
                            && month.selected.month === modelData.month
                            && month.selected.day === modelData.day

                        width: month.cell
                        height: month.cell

                        Rectangle {
                            anchors.centerIn: parent
                            width: month.cell - 6
                            height: width
                            visible: !dayCell.modelData.today
                            radius: dayMouse.pressed ? 10 : width / 2
                            color: dayCell.isSelected
                                ? month.tone.accent
                                : Qt.alpha(month.tone.accent, dayMouse.containsMouse ? 0.14 : 0)
                            Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
                            scale: dayMouse.pressed ? 0.94 : 1.0

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }

                        Loader {
                            anchors.centerIn: parent
                            active: dayCell.modelData.today
                            sourceComponent: Matus.MaterialShape {
                                implicitSize: month.cell
                                shape: Matus.MaterialShape.Shape.Sunny
                                color: dayCell.isSelected ? month.tone.accent : Qt.alpha(month.tone.accent, 0.17)
                                scale: dayMouse.pressed ? 0.92 : 1
                                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                            }
                        }

                        CalText {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: dayCell.modelData.marked ? -3 : 0
                            font.pixelSize: 16
                            weightAxis: dayCell.modelData.today ? 700 : (dayCell.isSelected ? 640 : 520)
                            tabular: true
                            color: dayCell.isSelected ? month.tone.onAccent
                                : dayCell.modelData.today ? month.tone.accent
                                : dayCell.weekend ? month.weekend : Theme.text
                            opacity: dayCell.modelData.other && !dayCell.isSelected && !dayCell.modelData.today
                                ? (dayMouse.containsMouse ? 0.86 : 0.54) : 1
                            text: String(dayCell.modelData.day)
                        }

                        // Subtle reminder dot indicator
                        Rectangle {
                            visible: dayCell.modelData.marked
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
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
                            Accessible.role: Accessible.Button
                            Accessible.name: new Date(dayCell.modelData.year, dayCell.modelData.month, dayCell.modelData.day).toLocaleDateString(I18n.locale, "dddd, d MMMM yyyy")
                            onClicked: month.picked(dayCell.modelData.year, dayCell.modelData.month, dayCell.modelData.day)
                        }
                    }
                }
            }
        }
    }
}
