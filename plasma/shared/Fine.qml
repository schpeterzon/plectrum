import QtQuick
import QtQuick.Window

// A picture that stays sharp at any size below its own. Mipmaps alone soften it whenever the size falls between two of them.
ShaderEffect {
    id: fine
    property alias picture: pic.source
    property var source: pic
    property vector2d px: Qt.vector2d(Math.max(1, width * Screen.devicePixelRatio), Math.max(1, height * Screen.devicePixelRatio))
    visible: pic.status === Image.Ready
    fragmentShader: Qt.resolvedUrl("shaders/fine.frag.qsb")
    Image { id: pic; visible: false; mipmap: true }
}
