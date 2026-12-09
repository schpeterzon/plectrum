import QtQuick

// Triangles thrown off the circle: on a strong beat, and when somebody clicks it.
Item {
    id: sparks
    property point centre
    property real radius: 100
    property real unit: 1
    property var colours: ["#ffffff"]
    property int next: 0

    function burst(n, power) {
        for (let i = 0; i < n; ++i) {
            const s = pool.itemAt(next);
            next = (next + 1) % pool.count;
            if (s) s.fly(Math.max(0, Math.min(1, power)));
        }
    }
    Repeater {
        id: pool
        model: 48
        ShaderEffect {
            id: s
            property real px: width
            property real fill: 0.1
            property color tint: "white"
            property real fx; property real fy; property real tx; property real ty
            property real turn: 0
            property int life: 900
            width: 20; height: width
            opacity: 0
            visible: opacity > 0.01
            fragmentShader: Qt.resolvedUrl("shaders/spark.frag.qsb")
            function fly(power) {
                const a = Math.random() * Math.PI * 2, start = sparks.radius * (0.98 + Math.random() * 0.06),
                      far = start + sparks.radius * (0.35 + Math.random() * 0.75) * (0.6 + power);
                width = (12 + Math.random() * 28 * (0.5 + power)) * sparks.unit;
                tint = sparks.colours[Math.floor(Math.random() * sparks.colours.length)];
                fill = Math.random() < 0.3 ? 0.4 : 0.06;
                fx = sparks.centre.x + Math.cos(a) * start - width / 2; fy = sparks.centre.y + Math.sin(a) * start - width / 2;
                tx = sparks.centre.x + Math.cos(a) * far - width / 2; ty = sparks.centre.y + Math.sin(a) * far - width / 2;
                rotation = Math.random() * 360;
                turn = (Math.random() - 0.5) * 300;
                life = 650 + Math.random() * 650;
                go.restart();
            }
            ParallelAnimation {
                id: go
                NumberAnimation { target: s; property: "x"; from: s.fx; to: s.tx; duration: s.life; easing.type: Easing.OutCubic }
                NumberAnimation { target: s; property: "y"; from: s.fy; to: s.ty; duration: s.life; easing.type: Easing.OutCubic }
                NumberAnimation { target: s; property: "rotation"; to: s.rotation + s.turn; duration: s.life; easing.type: Easing.OutQuad }
                NumberAnimation { target: s; property: "scale"; from: 1; to: 0.35; duration: s.life; easing.type: Easing.InQuad }
                SequentialAnimation {
                    NumberAnimation { target: s; property: "opacity"; from: 0; to: 0.95; duration: 60 }
                    NumberAnimation { target: s; property: "opacity"; to: 0; duration: s.life - 60; easing.type: Easing.InQuad }
                }
            }
        }
    }
}
