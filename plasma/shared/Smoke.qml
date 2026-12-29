import QtQuick

// Smoke that the pointer leaves behind. It is a small wind tunnel on the graphics card: whatever moves drags a wake of
// whirls along (here, on the processor, at most 32 of them pushing each other around), the air between them carries the
// smoke, and the smoke of the last frame is where the next one starts. It rests as soon as the last of it has gone.
Item {
    id: smoke
    property real u: 1
    property real life: 2.4             // seconds until a trail has gone
    property bool calm: false
    property color tint: "#ff66ab"      // of fresh smoke
    property color pale: Qt.rgba(0.93, 0.92, 0.97, 1)
    property bool paused: false         // step() by hand
    readonly property bool alive: clock < end
    property real clock: 0
    property real end: -1
    property var whirls: []
    property var line: []               // where the pointer went since the last frame
    property var last: null             // the last place it was at,
    property var mid: null              // and how far the line has got: halfway there, so that corners come out round
    property bool blank: true           // the next frame starts from clear air
    property real quiet: 0
    property real walked: 0
    property real side: 1
    property real walk: 0
    property real gap: 40

    function add(x, y) {
        const d = last ? Math.hypot(x - last.x, y - last.y) : 0;
        if (last && d < 0.5) return;
        if (last && (d < 40 * u || quiet < 0.15 && d < 700 * u)) {
            const m = { x: (last.x + x) / 2, y: (last.y + y) / 2 };
            if (!line.length) line.push(mid);
            for (let i = 1; i <= 5; ++i) {
                const t = i / 5, s = 1 - t;
                line.push({ x: s * s * mid.x + 2 * s * t * last.x + t * t * m.x, y: s * s * mid.y + 2 * s * t * last.y + t * t * m.y });
            }
            mid = m;
        } else mid = { x: x, y: y };
        last = { x: x, y: y };
        quiet = 0;
        if (!alive) { whirls = []; blank = true; clock = 0; end = 0.2; }
    }
    function lose() { last = mid = null; }

    function step(dt) {
        clock += dt; quiet += dt;
        if (last && !line.length && quiet > 0.03 && Math.hypot(last.x - mid.x, last.y - mid.y) > 0.5) { line = [mid, last]; mid = last; }
        // eight points, evenly spread
        let far = 0, way = [0], at = [];
        for (let i = 1; i < line.length; ++i) way.push(far += Math.hypot(line[i].x - line[i - 1].x, line[i].y - line[i - 1].y));
        if (far > 0.3) {
            for (let i = 0, k = 1; i < 8; ++i) {
                const w = far * i / 7;
                while (k < way.length - 1 && way[k] < w) ++k;
                const t = Math.min(1, (w - way[k - 1]) / Math.max(0.001, way[k] - way[k - 1])), a = line[k - 1], b = line[k];
                at.push({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
            }
            const speed = far / dt / u;
            dye.path = Qt.matrix4x4(at[0].x, at[2].x, at[4].x, at[6].x, at[0].y, at[2].y, at[4].y, at[6].y, at[1].x, at[3].x, at[5].x, at[7].x, at[1].y, at[3].y, at[5].y, at[7].y);
            dye.amount = (calm ? 0.6 : 0.9) * (0.35 + 0.65 / (1 + speed / 2600));
            dye.gone = walk; walk = (walk + far) % (5000 * u);
            end = clock + life * 1.15;
            shed(at, far, speed);
            line = [];
        } else dye.amount = 0;
        blow(dt);
        dye.dt = dt; dye.soft = Math.min(0.5, dt * 1.4);
        dye.keep = Math.exp(-dt * 1.7 / life); dye.thin = dt * 0.14 / life; dye.cool = Math.exp(-dt * 3.2 / life);
        air.time = clock + 40;
        wind.scheduleUpdate();
        cloud.scheduleUpdate();
        dye.old = blank ? 0 : 1;
        blank = false;
    }
    // whirls, now left, now right of the way, as behind a post in a stream; together they pull the air along
    function shed(at, far, speed) {
        const pull = Math.min(210, speed * 0.22) * (calm ? 0.5 : 1);
        for (let i = 1; i < 8; ++i) {
            walked += far / 7;
            if (walked < gap || pull < 8) continue;
            side = Math.random() < 0.85 ? -side : side;
            const dx = (at[i].x - at[i - 1].x) / (far / 7), dy = (at[i].y - at[i - 1].y) / (far / 7), big = 0.7 + Math.random(), off = 15 * big * u * side;
            whirls.push({ x: at[i].x - dy * off, y: at[i].y + dx * off, g: side * pull * u * u * 2 * 45 * big / 6.2832, r: 15 * big * u, t: 0 });
            walked = 0; gap = Math.max(34 + 60 * Math.random(), speed * 0.02) * u;
        }
        while (whirls.length > 32) whirls.shift();
    }
    function blow(dt) {
        const n = whirls.length, p = [], old = 0.9 * Math.sqrt(life / 2.4), up = air.rise * dt;
        for (const a of whirls) {
            let vx = 0, vy = 0;
            for (const b of whirls) {
                const x = a.x - b.x, y = a.y - b.y, q = x * x + y * y;
                if (q < 0.01) continue;
                const k = b.now / q * (1 - Math.exp(-q / (b.r * b.r)));
                if (k) { vx -= y * k; vy += x * k; }
            }
            a.vx = vx; a.vy = vy;
        }
        for (let i = 0; i < n; ++i) {
            const a = whirls[i];
            a.t += dt; a.x += a.vx * dt; a.y += a.vy * dt - up;
            a.r = Math.sqrt(a.r * a.r + 500 * u * u * dt);
            a.now = a.g * Math.min(1, a.t / 0.05) * Math.exp(-a.t / old) * Math.min(1, (i + 33 - n) / 5);
        }
        whirls = whirls.filter(a => a.t < old * 4.5);
        for (let i = 0; i < 8; ++i) {
            const w = [0, 1, 2, 3].map(k => whirls[i * 4 + k]).map(a => a ? [a.x, a.y, a.now, 1 / (a.r * a.r)] : [0, 0, 0, 1]);
            air["w" + i] = Qt.matrix4x4(w[0][0], w[1][0], w[2][0], w[3][0], w[0][1], w[1][1], w[2][1], w[3][1], w[0][2], w[1][2], w[2][2], w[3][2], w[0][3], w[1][3], w[2][3], w[3][3]);
        }
    }

    FrameAnimation { running: smoke.alive && smoke.visible && !smoke.paused; onTriggered: smoke.step(Math.max(0.002, Math.min(frameTime, 0.034))) }

    readonly property real cell: Math.max(1.5, width / 1280, height / 1280)
    ShaderEffect {
        id: air
        width: smoke.width; height: smoke.height
        blending: false
        property real time: 0
        property real rise: 20 * smoke.u
        property real draught: (smoke.calm ? 14 : 24) * smoke.u
        property real unit: smoke.u
        property vector2d size: Qt.vector2d(width, height)
        property matrix4x4 w0
        property matrix4x4 w1
        property matrix4x4 w2
        property matrix4x4 w3
        property matrix4x4 w4
        property matrix4x4 w5
        property matrix4x4 w6
        property matrix4x4 w7
        fragmentShader: Qt.resolvedUrl("shaders/smokeflow.frag.qsb")
    }
    ShaderEffectSource {
        id: wind
        visible: false
        sourceItem: air; hideSource: true; live: false; smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(8, Math.ceil(smoke.width / smoke.cell / 5)), Math.max(8, Math.ceil(smoke.height / smoke.cell / 5)))
    }
    ShaderEffect {
        id: dye
        width: smoke.width; height: smoke.height
        blending: false
        property var source: cloud
        property var flow: wind
        property real time: air.time
        property real dt: 0.016
        property real wide: 11 * smoke.u
        property real gone: 0
        property real amount: 0
        property real keep: 1
        property real thin: 0
        property real cool: 1
        property real old: 0
        property real soft: 0
        property real swell: 160 * smoke.u * smoke.u / (6 * smoke.cell)      // at three pixels of the grid to either side
        property vector2d size: Qt.vector2d(width, height)
        property vector2d grid: Qt.vector2d(cloud.textureSize.width, cloud.textureSize.height)
        onGridChanged: smoke.blank = true
        property matrix4x4 path
        fragmentShader: Qt.resolvedUrl("shaders/smokedye.frag.qsb")
    }
    ShaderEffectSource {
        id: cloud
        visible: false
        sourceItem: dye; hideSource: true; live: false; recursive: true; smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(16, Math.ceil(smoke.width / smoke.cell)), Math.max(16, Math.ceil(smoke.height / smoke.cell)))
    }
    ShaderEffect {
        anchors.fill: parent
        visible: smoke.alive
        property var source: cloud
        property real dense: smoke.calm ? 0.8 : 1.15
        property vector2d grid: dye.grid
        property color tint: smoke.tint
        property color pale: smoke.pale
        fragmentShader: Qt.resolvedUrl("shaders/smoke.frag.qsb")
    }
}
