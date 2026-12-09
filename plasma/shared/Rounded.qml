import QtQuick

// Shows `source` (an item, e.g. an Image with PreserveAspectCrop) inside a rectangle with rounded corners.
Item {
    id: box
    property Item source
    property real radius: 8
    ShaderEffectSource { id: pic; sourceItem: box.source; hideSource: true; visible: false }
    ShaderEffect {
        anchors.fill: parent
        property var source: pic
        property size size: Qt.size(width, height)
        property real radius: box.radius
        fragmentShader: Qt.resolvedUrl("shaders/rounded.frag.qsb")
    }
}
