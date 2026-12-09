import QtQuick
import QtQuick.Shapes

Shape {
    id: glyph
    property string name: "play"
    property color color: "white"
    readonly property var paths: ({
        play: "M7 4 L20 12 L7 20 Z", pause: "M6 4 H10 V20 H6 Z M14 4 H18 V20 H14 Z",
        next: "M5 5 L15 12 L5 19 Z M16.5 5 H19.5 V19 H16.5 Z", prev: "M19 5 L9 12 L19 19 Z M4.5 5 H7.5 V19 H4.5 Z",
        songs: "M9 4 L20 2 V16 A3.4 3 0 1 1 17.4 13.1 V7 L11.6 8 V18.5 A3.4 3 0 1 1 9 15.6 Z",
        sound: "M3 9 H7 L12 5 V19 L7 15 H3 Z M14.5 9 H16.5 V15 H14.5 Z M18.5 6 H20.5 V18 H18.5 Z",
        mute: "M3 9 H7 L12 5 V19 L7 15 H3 Z M14.5 9.4 L15.9 8 L22 14.6 L20.6 16 Z M20.6 8 L22 9.4 L15.9 16 L14.5 14.6 Z",
        close: "M5 7 L7 5 L12 10 L17 5 L19 7 L14 12 L19 17 L17 19 L12 14 L7 19 L5 17 L10 12 Z"
    })
    implicitWidth: 24
    implicitHeight: 24
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: glyph.color
        strokeColor: glyph.color
        strokeWidth: 1.4
        joinStyle: ShapePath.RoundJoin
        scale: Qt.size(glyph.width / 24, glyph.height / 24)
        PathSvg { path: glyph.paths[glyph.name] || "" }
    }
}
