import QtQuick

/*
 * Six strings. Row 0 is the top of the screen (thin, treble), row 5 the bottom (thick, bass).
 * Each string is 8 standing waves: music drives them, plucks kick them, air slows them down.
 */
Item {
    id: harp

    property var look
    property real unit: 1
    property real cx: width / 2
    property real cy: height / 2
    property real discRadius: 0         // strings step around a disc this big
    property real pitch: 22 * unit      // spacing as a bundle
    property real lane: 110 * unit      // spacing when fanned out
    property real spread: 0             // 0 bundle .. 1 lanes (may overshoot)
    property real drop: 0
    property point bend: Qt.point(0, 1)
    property real thickness: 1
    property int focusRow: -1
    property var levels: null           // 48 band levels from the daemon, 0..100
    property bool still: true

    readonly property real gap: pitch + (lane - pitch) * spread

    // ---- geometry (the shader does the same sums, see string.vert)
    function offsetOf(row) { return (row - 2.5) * gap; }
    function radiusOf(row) {
        const b = Math.abs(offsetOf(row)), rank = row < 3 ? 2 - row : row - 3;
        return discRadius > 0 ? Math.max(b, discRadius + (rank + 0.8) * pitch) : b;
    }
    property real fillet: 150 * unit

    function axisDrop(x) {
        const t = Math.max(0, Math.min(1, (x - bend.x) / (bend.y - bend.x)));
        return drop * (1 - t * t * (3 - 2 * t));
    }
    function yAt(row, x) {
        const b = Math.abs(offsetOf(row)), R = radiusOf(row), F = fillet, side = row < 3 ? -1 : 1;
        const D = Math.sqrt(Math.max((R + F) * (R + F) - (b + F) * (b + F), 0));
        const dx = Math.abs(x - cx), join = D * R / (R + F);
        let h = b;
        if (dx < join)
            h = Math.sqrt(R * R - dx * dx);
        else if (dx < D)
            h = b + F - Math.sqrt(Math.max(F * F - (D - dx) * (D - dx), 0));
        return cy + side * h + axisDrop(x);
    }

    // ---- physics
    property var _a: new Float64Array(48)       // driven by music
    property var _p: new Float64Array(48)       // plucked
    property var _ph: Float64Array.from({ length: 48 }, () => Math.random() * 6.28)
    property var _clock: new Float64Array(6)

    function pluck(row, frac, px) {
        const s = 5 - row, at = Math.max(0.06, Math.min(0.94, frac));
        for (let k = 0; k < 8; ++k) {
            const n = k + 1;
            const shape = 2 * Math.sin(n * Math.PI * at) / (n * n * Math.PI * Math.PI * at * (1 - at));
            _p[s * 8 + k] = _p[s * 8 + k] * 0.25 + px * shape;
        }
        _clock[s] = 0;
        still = false;
    }
    function strum(px) { for (let r = 0; r < 6; ++r) pluck(r, 0.2 + 0.1 * r, px); }

    function step(dt) {
        let most = 0;
        const room = unit * (1 + 1.1 * Math.max(0, Math.min(1, spread))), up = 1 - Math.pow(0.45, dt * 60), down = 1 - Math.pow(0.88, dt * 60);
        for (let s = 0; s < 6; ++s) {
            const item = ribbons.itemAt(5 - s), hz = 3.6 + s * 0.75, reach = (21 - s * 2.4) * room, q = [], a = [];
            _clock[s] += dt;
            for (let k = 0; k < 8; ++k) {
                const i = s * 8 + k;
                let t = levels ? Math.pow(levels[i] / 100, 1.25) * reach / Math.sqrt(k + 1) : 0;
                if (focusRow === 5 - s && k < 3)
                    t = Math.max(t, 7 * unit / (k + 1));
                _a[i] += (t - _a[i]) * (t > _a[i] ? up : down);
                _p[i] *= Math.exp(-dt * (1.5 + s * 0.22 + k * 0.8));
                _ph[i] += dt * 6.2832 * hz * (1 + 0.42 * k);
                q.push(_a[i] * Math.sin(_ph[i]) + _p[i] * Math.cos(_clock[s] * 6.2832 * hz * (k + 1) * 0.9));
                a.push(_a[i] * 0.8 + Math.abs(_p[i]) * 0.6);
                most = Math.max(most, a[k]);
            }
            if (!item)
                continue;
            item.q0 = Qt.vector4d(q[0], q[1], q[2], q[3]);
            item.q1 = Qt.vector4d(q[4], q[5], q[6], q[7]);
            item.a0 = Qt.vector4d(a[0], a[1], a[2], a[3]);
            item.a1 = Qt.vector4d(a[4], a[5], a[6], a[7]);
        }
        still = most < 0.08;
    }

    Repeater {
        id: ribbons
        model: 6
        StringRibbon {
            required property int index
            anchors.fill: parent
            tint: harp.look.strings[5 - index]
            opacity: harp.focusRow >= 0 && harp.focusRow !== index ? 0.45 : 1
            Behavior on opacity { NumberAnimation { duration: 180 } }
            glow: harp.focusRow === index ? 1 : 0
            Behavior on glow { NumberAnimation { duration: 180 } }
            thick: (5.5 + index * 1.3) * harp.unit * harp.thickness
            centre: Qt.point(harp.cx, harp.cy)
            span: Qt.point(-4, width + 4)
            bend: harp.bend
            drop: harp.drop
            fillet: harp.fillet
            offset: harp.offsetOf(index)
            radius: harp.radiusOf(index)
        }
    }
}
