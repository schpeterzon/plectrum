import QtQuick
import QtQuick.Shapes

// A ring that fills up.
Shape {
    id: arc
    property real value: 0              // 0..1
    property real thick: 6
    property color ink: "white"
    property color rest: "transparent"
    readonly property real r: Math.max(0, (Math.min(width, height) - thick) / 2)
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeColor: arc.rest; strokeWidth: arc.thick; fillColor: "transparent"
        PathAngleArc { centerX: arc.width / 2; centerY: arc.height / 2; radiusX: arc.r; radiusY: arc.r; startAngle: 0; sweepAngle: 360 }
    }
    ShapePath {
        strokeColor: arc.value > 0.001 ? arc.ink : "transparent"; strokeWidth: arc.thick; fillColor: "transparent"; capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: arc.width / 2; centerY: arc.height / 2; radiusX: arc.r; radiusY: arc.r; startAngle: -90; sweepAngle: 360 * Math.min(1, arc.value) }
    }
}
