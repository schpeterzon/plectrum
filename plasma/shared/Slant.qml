import QtQuick

// A rectangle leaning to the right by osu!'s angle. Its vertical middle stays where it is.
Rectangle {
    id: box
    property real lean: 0.2
    antialiasing: true
    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -box.lean, 0, box.lean * box.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
}
