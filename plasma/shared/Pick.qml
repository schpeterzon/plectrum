import QtQuick
import QtQuick.Shapes

// A guitar pick, point down.
Shape {
    id: pick
    property color color: "white"
    property color outline: "transparent"
    property real outlineWidth: 0
    implicitWidth: 40
    implicitHeight: width * 1.14
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: pick.color
        strokeColor: pick.outline
        strokeWidth: pick.outlineWidth > 0 ? pick.outlineWidth : -1
        joinStyle: ShapePath.RoundJoin
        scale: Qt.size(pick.width / 100, pick.width / 100)
        PathSvg { path: "M50 2 C72 2 92 7 97 22 C102 38 78 86 62 107 C55 116 45 116 38 107 C22 86 -2 38 3 22 C8 7 28 2 50 2 Z" }
    }
}
