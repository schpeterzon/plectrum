import QtQuick

// Drifting triangles in the colours of the skin.
ShaderEffect {
    property var look
    property real time: 0
    property real unit: 1
    property real pulse: 0
    property color deep: look.c.deep
    property color mid: look.c.mid
    property color warm: look.c.warm
    property size size: Qt.size(width, height)
    property point origin: Qt.point(0, 0)       // where this screen sits on the whole desktop, so the triangles carry on across screens
    Behavior on deep { ColorAnimation { duration: 700 } }
    Behavior on mid { ColorAnimation { duration: 700 } }
    Behavior on warm { ColorAnimation { duration: 700 } }
    fragmentShader: Qt.resolvedUrl("shaders/field.frag.qsb")
}
