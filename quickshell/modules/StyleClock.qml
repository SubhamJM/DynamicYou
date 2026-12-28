pragma ComponentBehavior: Bound
import QtQuick
import "../"

Row {
    id: face
    required property string text
    property int pixelSize: 15
    property color color: Theme.text
    property color separatorColor: Prefs.islandClock === "iris" ? Theme.accent : color
    readonly property string family: Prefs.styleNumbers === "mono" ? "monospace" : Theme.face(Prefs.islandClock)
    readonly property bool rolling: Prefs.islandClock === "iris"
    readonly property bool dotted: Prefs.islandClock === "nothing"
    readonly property var parts: text.split(":")
    baselineOffset: hours.baselineOffset
    component Digits: Item {
        id: digits
        required property string value
        implicitWidth: face.rolling ? figure.implicitWidth : face.dotted ? grid.width : label.implicitWidth
        implicitHeight: face.rolling ? figure.implicitHeight : label.implicitHeight
        baselineOffset: face.rolling ? figure.item?.baselineOffset ?? 0 : label.baselineOffset
        Loader {
            id: figure
            active: face.rolling
            sourceComponent: IrisNumber {
                text: digits.value
                family: face.family
                pixelSize: face.pixelSize
                weight: Font.Normal
                axisWeight: Prefs.styleWeight
                letterSpacing: Theme.tracking
                color: face.color
                renderType: Text.NativeRendering
            }
        }
        Text {
            id: label
            visible: !face.dotted && !face.rolling
            text: digits.value
            font.family: face.family
            font.pixelSize: face.pixelSize
            font.letterSpacing: Theme.tracking
            font.features: Theme.numberFeatures
            font.variableAxes: Theme.styledAxes(({wght:400}))
            renderType: Text.NativeRendering
            color: face.color
        }
        Canvas {
            id: grid
            visible: face.dotted
            readonly property real unit: face.pixelSize/6
            property string value: digits.value
            property color ink: face.color
            width: Math.ceil((value.length*4-1)*unit); height: Math.ceil(unit*5)
            anchors.verticalCenter: parent.verticalCenter
            onValueChanged: requestPaint()
            onInkChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            onPaint: {
                const ctx=getContext("2d")
                ctx.clearRect(0,0,width,height)
                const patterns=["75557","26227","71747","71717","55711","74717","74757","71111","75757","75717"]
                ctx.fillStyle=ink
                ctx.beginPath()
                for(let i=0;i<value.length;i++){
                    const glyph=patterns[Number(value[i])] || "00000"
                    for(let y=0;y<5;y++) for(let x=0;x<3;x++) if(Number(glyph[y]) & (4>>x)){
                        const a=(4*i+x+0.5)*unit,b=(y+0.5)*unit
                        ctx.moveTo(a+unit*0.42,b)
                        ctx.arc(a,b,unit*0.42,0,Math.PI*2)
                    }
                }
                ctx.fill()
            }
        }
    }
    Digits { id: hours; value: face.parts[0] }
    Item {
        id: separator
        width: Prefs.clockPunctuation === "minimal" ? 5 : 7
        height: hours.height
        property real beat: 1
        opacity: Prefs.clockPunctuation === "minimal" ? 0
            : Prefs.clockPunctuation === "blink" ? (beat > 0.55 ? 1 : 0.12)
            : Prefs.clockPunctuation === "breathe" ? beat : 1
        SequentialAnimation on beat {
            running: separator.visible && ["blink","breathe"].includes(Prefs.clockPunctuation)
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.18; duration: Prefs.clockPunctuation === "blink" ? 500 : 1080; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: Prefs.clockPunctuation === "blink" ? 500 : 1080; easing.type: Easing.InOutSine }
        }
        Column {
            spacing: 4
            anchors.centerIn: parent
            Repeater { model: 2; Rectangle { width: 2.2; height: width; radius: width/2; color: face.separatorColor } }
        }
    }
    Digits { value: face.parts[1] ?? "00" }
}
