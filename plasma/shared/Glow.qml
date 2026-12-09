import QtQuick

// The light around the circle. Make it about twice the circle's size and centre it on the circle.
ShaderEffect {
    property real edge: 0.5         // the circle's radius as a part of half this width
    property real power: 0
    property color tint: "white"
    visible: power > 0.005
    fragmentShader: Qt.resolvedUrl("shaders/glow.frag.qsb")
}
