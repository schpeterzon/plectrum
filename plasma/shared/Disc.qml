import QtQuick

// A small hit circle in any colour: the skin's, or Plectrum's own ring with triangles.
Item {
    id: disc
    property var look
    property color tone: "white"
    property real flash: 0
    readonly property var plain: look.pic("plain")          // the skin's circle before it gets a combo colour
    readonly property var art: plain || look.pic("circle")
    readonly property real k: look.skin && look.skin.circle || 1

    ShaderEffect {
        anchors.fill: parent
        visible: !disc.art
        property real time: 7
        property real px: width * Screen.devicePixelRatio
        property real flash: disc.flash
        property color tint: disc.tone
        fragmentShader: Qt.resolvedUrl("shaders/logo.frag.qsb")
    }
    Image {
        id: under
        anchors.centerIn: parent
        width: parent.width * disc.k; height: width
        source: disc.art ? disc.art.src : ""
        mipmap: true
        visible: !!disc.art && !disc.plain
    }
    ShaderEffect {
        anchors.fill: under
        visible: !!disc.plain
        property var source: under
        property color tint: disc.tone
        property real flash: disc.flash
        fragmentShader: Qt.resolvedUrl("shaders/tint.frag.qsb")
    }
    Image { anchors.fill: under; visible: !!disc.art; source: disc.look.pic("overlay") ? disc.look.pic("overlay").src : ""; mipmap: true }
}
