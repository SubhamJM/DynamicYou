import QtQuick
import QtTest
import "../../modules/RulerMath.js" as Measure

TestCase {
    name: "ScreenRuler"
    readonly property var box: ({a: {x: 132, y: 72}, b: {x: 12, y: 12}, line: false})
    function test_scaling() {
        compare(Measure.outputSize({width:1920,height:1080,transform:1},0,0,1), {w:1080,h:1920})
        compare(Measure.outputSize(null,1600,900,1.2), {w:1920,h:1080})
        compare(Measure.point(10,20,1.2,1.2,1920,1080), {x:12,y:24})
        compare(Measure.point(-1,900,1.2,1.2,1920,1080), {x:0,y:1080})
        compare(Measure.label(box,1,1,"px"),"120 × 60 px")
        compare(Measure.label(box,1.2,1.2,"dp"),"100 × 50 dp")
    }
    function test_fractional_edges() {
        const gap = {a:Measure.point(344,221,1.2,1.2,1080,660),
                     b:Measure.point(372,221,1.2,1.2,1080,660),line:true}
        compare(Measure.label(gap,1,1,"px"),"33 px   ·   0°")
        compare(Measure.label(gap,1.2,1.2,"dp"),"28 dp   ·   0°")
    }
    function test_movement() {
        const moved = Measure.move(box,200,-200,180,150)
        compare(moved.a, {x:180,y:60})
        compare(moved.b, {x:60,y:0})
        compare(Measure.label(moved,1,1,"px"),"120 × 60 px")
        compare(Measure.hit(box,{x:70,y:35},6),"move")
        compare(Measure.hit(box,{x:132,y:12},6),"ab")
        compare(Measure.hit(box,{x:12,y:72},6),"ba")
        compare(Measure.hit(box,{x:170,y:80},6),"")
    }
    function test_distance() {
        const m = {a:{x:0,y:40},b:{x:30,y:0},line:true}
        compare(Measure.label(m,1,1,"px"),"50 px   ·   53.1°")
        compare(Measure.hit(m,{x:15,y:20},4),"move")
        compare(Measure.hit(m,{x:0,y:0},4),"")
        compare(Measure.axis(m.a,m.b),{x:0,y:0})
        compare(Measure.axis(m.a,{x:72,y:38}),{x:72,y:40})
    }
}
