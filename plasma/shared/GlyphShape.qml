import QtQuick
import QtQuick.Shapes
import "icons.js" as Icons

// An icon as a drawn shape, for the lock screen: KDE lets nothing there load addresses, not even the ones Glyph makes.
Shape {
    id: glyph
    property string name: "play"
    property color ink: "white"
    readonly property var s: Icons.shapes[name] || Icons.shapes.star
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: -1
        fillColor: glyph.ink
        fillRule: ShapePath.WindingFill
        PathSvg { path: glyph.s[1] }
    }
    transform: [
        Translate { x: (640 - glyph.s[0]) / 2; y: 64 },
        Scale { xScale: glyph.width / 640; yScale: xScale }
    ]
}
