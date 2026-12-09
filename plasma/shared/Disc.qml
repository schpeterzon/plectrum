import QtQuick

ShaderEffect {
    id: disc
    property var look
    property string cover: ""
    property real angle: 0
    property real beat: -1
    property real pulse: 0
    property real hover: 0
    readonly property real px: Math.max(width / 2, 1)
    readonly property real hasArt: image.status === Image.Ready ? 1 : 0
    readonly property real aspect: image.implicitHeight > 0 ? image.implicitWidth / image.implicitHeight : 1
    readonly property color vinyl: look.ink
    readonly property color cream: look.cream
    readonly property color accent: look.strings[2]
    readonly property color label: look.strings[0]
    // The shader samples the Image itself. Going through a ShaderEffectSource that is not in the
    // item tree makes plasmashell crash when it quits (Plasma 6.3, Qt 6.8).
    readonly property var art: image
    readonly property alias image: image

    fragmentShader: Qt.resolvedUrl("shaders/disc.frag.qsb")

    Image {
        id: image
        width: 512; height: 512
        visible: false
        source: disc.cover
        sourceSize: Qt.size(640, 640)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
    }
}
