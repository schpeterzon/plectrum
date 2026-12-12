import QtQuick

// osu!'s visualiser, in the skin's colours. feed() it 200 levels now and then, step() it every frame.
ShaderEffect {
    id: bars
    property real radius: 100
    property real reach: 200
    property real strength: 0.2
    property real cap: 3                    // thickness of the little caps that hang at each bar's peak
    property real line: 0                   // 1: a row standing on a line, centre its middle and radius half its length
    property real count: 200                // along a line: how many bars (8 to 200)
    property real mirror: 0                 // along a line: 1 hangs a second row down from it
    property var colours: ["#ffffff"]
    property color c0: colours[0]
    property color c1: colours[1 % colours.length]
    property color c2: colours[2 % colours.length]
    property color c3: colours[3 % colours.length]
    property real spin: 0                   // the colours turn slowly round the circle
    property point centre: Qt.point(width / 2, height / 2)
    property var now: new Array(208).fill(0)
    property var peaks: new Array(208).fill(0)
    property var wait: new Array(208).fill(0)
    property int offset: 0
    property real clock: 0
    property var next: null
    property bool still: true
    property matrix4x4 a0; property matrix4x4 a1; property matrix4x4 a2; property matrix4x4 a3; property matrix4x4 a4; property matrix4x4 a5; property matrix4x4 a6
    property matrix4x4 a7; property matrix4x4 a8; property matrix4x4 a9; property matrix4x4 a10; property matrix4x4 a11; property matrix4x4 a12
    property matrix4x4 k0; property matrix4x4 k1; property matrix4x4 k2; property matrix4x4 k3; property matrix4x4 k4; property matrix4x4 k5; property matrix4x4 k6
    property matrix4x4 k7; property matrix4x4 k8; property matrix4x4 k9; property matrix4x4 k10; property matrix4x4 k11; property matrix4x4 k12

    function feed(levels) { next = levels; still = false; }
    function step(dt) {
        const a = now, k = peaks, w = wait;
        clock += dt;
        spin = (spin + dt * 0.018) % 1;
        if (clock > 0.05) {                 // the pattern walks around the circle, five bars at a time
            clock = 0;
            offset = (offset + 5) % 200;
            if (next) {
                for (let i = 0; i < 200; ++i) {
                    const j = (i + offset) % 200, v = next[i] / 255;
                    if (v > a[j]) a[j] = v;
                }
                next = null;
            }
        }
        let most = 0;
        for (let i = 0; i < 200; ++i) {     // long bars fall faster; the caps wait a moment, then drift down
            a[i] = Math.max(0, a[i] - dt * 2.4 * (a[i] + 0.03));
            if (a[i] >= k[i]) { k[i] = a[i]; w[i] = 0.16; }
            else if (w[i] > 0) w[i] -= dt;
            else k[i] = Math.max(a[i], k[i] - dt * (1.1 + k[i]));
            if (k[i] > most) most = k[i];
        }
        still = most < 0.01;
        for (let m = 0; m < 13; ++m) {
            bars["a" + m] = Qt.matrix4x4.apply(null, a.slice(m * 16, m * 16 + 16));
            bars["k" + m] = Qt.matrix4x4.apply(null, k.slice(m * 16, m * 16 + 16));
        }
    }
    mesh: GridMesh { resolution: Qt.size(2000, 1) }
    cullMode: ShaderEffect.NoCulling
    visible: !still
    vertexShader: Qt.resolvedUrl("shaders/bars.vert.qsb")
    fragmentShader: Qt.resolvedUrl("shaders/bars.frag.qsb")
}
