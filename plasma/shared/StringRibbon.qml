import QtQuick

ShaderEffect {
    property real radius: 0
    property real offset: 0
    property real fillet: 150
    property vector4d q0
    property vector4d q1
    property vector4d a0
    property vector4d a1
    property color tint: "white"
    property point centre
    property point span: Qt.point(0, width)
    property point bend: Qt.point(0, 1)
    property real drop: 0
    property real thick: 8
    property real glow: 0

    mesh: GridMesh { resolution: Qt.size(260, 1) }
    vertexShader: Qt.resolvedUrl("shaders/string.vert.qsb")
    fragmentShader: Qt.resolvedUrl("shaders/string.frag.qsb")
}
