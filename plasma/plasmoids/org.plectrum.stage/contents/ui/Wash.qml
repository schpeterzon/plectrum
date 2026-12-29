import QtQuick
import "shared"

// A new skin washes over the desktop in a ring from where you clicked. It keeps one picture of the old look, lets the
// new one go on underneath, and opens a round hole in the old one.
Item {
    id: wash
    property Item of: null                  // what to take the picture of
    property color tint: "white"
    readonly property bool busy: step > 0
    property int step: 0                    // 1 taking the picture, 2 waiting for the new background, 3 running
    property real p: 0
    property point at: Qt.point(width / 2, height / 2)
    property point goal: Qt.point(0, 0)     // the circle: it takes a knock when the ring gets there
    property var change: null
    property var hit: null
    readonly property real far: Math.hypot(Math.max(at.x, width - at.x), Math.max(at.y, height - at.y)) + 40
    readonly property real radius: step === 3 ? far * (1 - Math.pow(1 - p, 2.4)) : -60
    visible: busy                           // also while the picture is taken: what is not shown takes none

    // change() puts the new look on; loaded() says whether its background is there; done with the old one, hit() is the circle's turn
    function start(change, at, goal, hit) {
        if (busy) end();
        wash.change = change; wash.at = at; wash.goal = goal; wash.hit = hit;
        step = 1;
        past.sourceItem = of;
        past.scheduleUpdate();
        late.restart();                     // a desktop that is not being drawn takes no picture
    }
    function taken() {
        if (step !== 1) return;
        late.stop();
        step = 2;
        change(); change = null;
        ready.waited = 0;
        ready.restart();
    }
    function end() {
        run.stop(); late.stop(); ready.stop();
        if (change) { const c = change; change = null; c(); }
        if (hit) { const h = hit; hit = null; h(); }
        step = 0;
        past.sourceItem = null;
    }
    onRadiusChanged: if (step === 3 && hit && radius > Math.hypot(goal.x - at.x, goal.y - at.y)) { const h = hit; hit = null; h(); }

    ShaderEffectSource { id: past; anchors.fill: parent; live: false; visible: false; onScheduledUpdateCompleted: wash.taken() }
    Timer { id: late; interval: 400; onTriggered: wash.end() }
    Timer {
        id: ready
        property int waited: 0
        interval: 50; repeat: true
        onTriggered: if (++waited > 12 || !wash.of || wash.of.dressing !== true) { stop(); wash.step = 3; run.restart(); }
    }
    NumberAnimation { id: run; target: wash; property: "p"; from: 0; to: 1; duration: 1150; onFinished: wash.end() }
    ShaderEffect {
        anchors.fill: parent
        property var old: past
        property real radius: wash.radius
        property size size: Qt.size(width, height)
        property point at: wash.at
        property color tint: wash.tint
        property real shine: wash.step === 3 ? Math.pow(1 - wash.p, 0.8) : 0
        property real line: Math.max(3, wash.height / 150)
        fragmentShader: "shared/shaders/wash.frag.qsb"
    }
}
