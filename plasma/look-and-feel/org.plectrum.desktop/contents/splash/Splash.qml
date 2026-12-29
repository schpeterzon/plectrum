import QtQuick
import "shared"

// The desktop's circle, in its place and its skin, beats while the session loads. KDE takes this window away with a
// fade once the desktop is there, so the circle simply turns into the clock.
Item {
    id: root
    property int stage: 0               // set by KDE: 3 at the start, 6 when the desktop is up
    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property var place: worn.at(Screen.name, width, height)
    property real time: 0

    Worn { id: worn; source: "../../../../../plectrum/Worn.qml" }
    Look { id: theme; skin: worn.look }

    FrameAnimation { running: true; onTriggered: root.time += Math.min(frameTime, 0.05) }
    Ground { anchors.fill: parent; look: theme; unit: root.u; time: root.time }

    Item {
        id: seat
        x: root.place.x - width / 2; y: root.place.y - height / 2
        width: root.place.size; height: width
        Rectangle {
            id: wave
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border { width: 7 * root.u; color: "white" }
            opacity: 0
        }
        Arc {
            id: arc
            anchors { fill: parent; margins: -22 * root.u }
            thick: 7 * root.u
            ink: theme.c.accent
            rest: "#30ffffff"
            value: reached
            property real reached: 0.06
            // KDE only names a few steps, so it keeps creeping on between them
            readonly property var steps: [0.1, 0.16, 0.24, 0.34, 0.58, 0.8, 1]
            readonly property real goal: steps[Math.max(0, Math.min(6, root.stage))]
            onGoalChanged: { creep.stop(); reach.restart(); }
            NumberAnimation { id: reach; target: arc; property: "reached"; to: arc.goal; duration: 420; easing.type: Easing.OutCubic; onFinished: if (arc.goal < 1) creep.restart() }
            NumberAnimation { id: creep; target: arc; property: "reached"; to: Math.min(0.97, arc.goal + 0.17); duration: 9000; easing.type: Easing.OutCubic }
        }
        Circle {
            id: logo
            anchors.fill: parent
            look: theme
            time: root.time * 1.6
        }
        SequentialAnimation {
            running: root.stage < 6; loops: Animation.Infinite
            NumberAnimation { target: logo; property: "scale"; to: 0.965; duration: 90; easing.type: Easing.OutQuad }
            ParallelAnimation {
                NumberAnimation { target: logo; property: "scale"; to: 1; duration: 710; easing.type: Easing.OutQuint }
                NumberAnimation { target: wave; property: "scale"; from: 1; to: 1.42; duration: 710; easing.type: Easing.OutCubic }
                NumberAnimation { target: wave; property: "opacity"; from: 0.4; to: 0; duration: 710; easing.type: Easing.OutQuad }
            }
        }
    }
    opacity: 0
    NumberAnimation on opacity { to: 1; duration: 260; easing.type: Easing.OutQuad }
}
