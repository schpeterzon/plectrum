import QtQuick
import "shared"

// The approach circle: the skin's in the given colour, or a plain ring.
Item {
    id: ring
    property var look
    property color tone: "white"
    property real size: 40                  // across, where the hit circle's edge would be
    readonly property var art: look.pic("approachplain")
    width: size; height: size

    Rectangle {
        anchors.fill: parent
        visible: !ring.art
        radius: width / 2
        color: "transparent"
        border { width: Math.max(1.5, ring.size * 0.055); color: Qt.lighter(ring.tone, 1.25) }
    }
    Image {
        id: pic
        anchors.centerIn: parent
        width: ring.art ? ring.size * ring.art.w / 118 : 0; height: width
        source: ring.art ? ring.art.src : ""
        mipmap: true
        visible: false
    }
    ShaderEffect {
        anchors.fill: pic
        visible: !!ring.art
        property var source: pic
        property color tint: ring.tone
        property real flash: 0
        fragmentShader: Qt.resolvedUrl("shared/shaders/tint.frag.qsb")
    }
}
