import QtQuick
import "icons.js" as Icons

Image {
    property string name: "play"
    property string ink: "#ffffff"
    source: Icons.svg(name, ink)
    sourceSize: Qt.size(Math.ceil(width), Math.ceil(width))
    width: 24
    height: width
    smooth: true
}
