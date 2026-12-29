import QtQuick
import "icons.js" as Icons

Image {
    id: glyph
    property string name: "play"
    property string ink: "#ffffff"
    readonly property bool drawn: Icons.drawn.yes
    source: drawn ? "" : Icons.svg(name, ink)
    sourceSize: Qt.size(Math.ceil(width), Math.ceil(width))
    width: 24
    height: width
    smooth: true
    Loader {
        active: glyph.drawn
        anchors.fill: parent
        source: "GlyphShape.qml"
        onLoaded: { item.name = Qt.binding(() => glyph.name); item.ink = Qt.binding(() => glyph.ink); }
    }
}
