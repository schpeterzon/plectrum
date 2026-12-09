import QtQuick
import "shared"

// Six strings run in while the session loads, and a plectrum keeps strumming them.
Rectangle {
    id: root
    property int stage: 0
    readonly property real u: Math.min(width / 1920, height / 1080)
    color: theme.ink

    Look { id: theme }
    onStageChanged: if (stage === 6) leave.start()

    ShaderEffect {
        anchors.fill: parent
        property real unit: root.u
        property real pulse: 0
        property real energy: 0.1
        property color core: theme.now.mid
        property color mid: theme.ink2
        property color edge: theme.ink
        property color ink: Qt.tint(theme.now.mid, Qt.alpha(theme.now.dot, 0.35))
        property size size: Qt.size(width, height)
        property point centre: Qt.point(width / 2, height / 2)
        fragmentShader: Qt.resolvedUrl("shared/shaders/burst.frag.qsb")
    }
    Item {
        id: curtain
        property real reach: Math.min(1, 0.25 + root.stage * 0.15)
        Behavior on reach { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        width: root.width * reach
        height: root.height
        clip: true
        Harp {
            id: harp
            width: root.width; height: root.height
            look: theme
            unit: root.u
            pitch: 34 * root.u
            thickness: 1.5
        }
    }
    Pick {
        id: pick
        property real was: y
        x: root.width * 0.5 - width / 2
        width: 92 * root.u; height: width * 1.14
        color: theme.cream
        outline: theme.ink; outlineWidth: 9
        onYChanged: {
            for (let r = 0; r < 6; ++r) {
                const line = harp.yAt(r, root.width / 2), tip = y + height, before = was + height;
                if ((before < line) !== (tip < line))
                    harp.pluck(r, 0.5, 30 * root.u);
            }
            was = y;
        }
        SequentialAnimation on y {
            loops: Animation.Infinite
            running: true
            NumberAnimation { from: root.height / 2 - 250 * root.u; to: root.height / 2 + 30 * root.u; duration: 420; easing.type: Easing.InOutQuad }
            PauseAnimation { duration: 180 }
            NumberAnimation { to: root.height / 2 - 250 * root.u; duration: 420; easing.type: Easing.InOutQuad }
            PauseAnimation { duration: 180 }
        }
        SequentialAnimation on rotation {
            loops: Animation.Infinite
            running: true
            NumberAnimation { from: 14; to: -14; duration: 600; easing.type: Easing.InOutQuad }
            NumberAnimation { to: 14; duration: 600; easing.type: Easing.InOutQuad }
        }
    }
    FrameAnimation { running: true; onTriggered: harp.step(Math.min(frameTime, 0.05)) }
    NumberAnimation { id: leave; target: root; property: "opacity"; to: 0; duration: 350 }
}
