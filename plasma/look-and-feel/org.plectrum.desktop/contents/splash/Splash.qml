import QtQuick
import "shared"

// The circle beats while the session loads. (The daemon is not up yet, so this one always wears the standard colours.)
Item {
    id: root
    property int stage: 0
    readonly property real u: Math.min(width / 1920, height / 1080)

    Look { id: theme }
    onStageChanged: if (stage === 6) leave.start()

    Rectangle { anchors.fill: parent; color: theme.c.b6 }
    Field { id: field; anchors.fill: parent; look: theme; unit: root.u; NumberAnimation on time { from: 0; to: 600; duration: 600000; running: true } }
    Rectangle {
        id: wave
        anchors.centerIn: parent
        width: 420 * root.u; height: width; radius: width / 2
        color: "transparent"
        border { width: 7 * root.u; color: "white" }
        ParallelAnimation {
            running: true; loops: Animation.Infinite
            NumberAnimation { target: wave; property: "scale"; from: 1; to: 1.5; duration: 900; easing.type: Easing.OutCubic }
            NumberAnimation { target: wave; property: "opacity"; from: 0.35; to: 0; duration: 900; easing.type: Easing.OutQuad }
        }
    }
    Circle {
        id: logo
        anchors.centerIn: parent
        width: 420 * root.u
        look: theme
        time: field.time * 2
        SequentialAnimation on scale {
            running: true; loops: Animation.Infinite
            NumberAnimation { from: 0.95; to: 1; duration: 900; easing.type: Easing.OutExpo }
        }
    }
    ParallelAnimation {
        id: leave
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: 350 }
        NumberAnimation { target: root; property: "scale"; to: 1.15; duration: 350; easing.type: Easing.InQuad }
    }
}
