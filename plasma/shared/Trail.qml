import QtQuick

// What follows the pointer over the desktop: the skin's cursor trail, smoke that drifts, the skin's own smoke picture,
// a comet, the combo colours, or nothing.
// add() it every place the pointer goes.
Item {
    id: trail
    property var look
    property real u: 1
    property string style: "skin"           // skin, smoke, puffs, comet, combo, off
    property int length: 5                  // 1 to 10: how long it lingers
    property bool calm: false               // the Relax mod: softer and slower
    readonly property var art: look ? look.pic("trail") : null
    readonly property var smoke: look ? look.pic("smoke") : null
    readonly property string kind: style === "skin" ? (art ? "skin" : "comet") : style === "puffs" ? (smoke ? "puffs" : "smoke") : ["smoke", "comet", "combo"].indexOf(style) >= 0 ? style : "off"
    readonly property int life: Math.round((kind === "skin" ? 90 + length * 26 : kind === "puffs" ? 260 + length * 110 : 70 + length * 42) * (calm ? 1.4 : 1))
    property int next: 0
    property int count: 0
    property point last: Qt.point(-1, -1)

    function add(x, y) {
        if (kind === "off") return;
        if (wind.item) { wind.item.add(x, y); return; }
        const gap = (kind === "puffs" ? 15 : kind === "skin" ? 7 : 4) * u, d = Math.hypot(x - last.x, y - last.y);
        if (last.x >= 0 && d < 400)
            for (let s = gap; s <= d; s += gap * Math.max(1, d / gap / 16)) put(last.x + (x - last.x) * s / d, last.y + (y - last.y) * s / d);
        if (d >= gap || last.x < 0) last = Qt.point(x, y);
    }
    function lose() { last = Qt.point(-1, -1); if (wind.item) wind.item.lose(); }
    function put(px, py) { const p = pool.itemAt(next); next = (next + 1) % pool.count; ++count; if (p) p.show(px, py); }

    Loader {
        id: wind
        anchors.fill: parent
        active: trail.kind === "smoke"
        sourceComponent: Smoke { u: trail.u; calm: trail.calm; life: (0.8 + trail.length * 0.4) * (trail.calm ? 1.3 : 1); tint: trail.look ? trail.look.c.accent : "#ff66ab" }
    }
    Repeater {
        id: pool
        model: trail.kind === "off" || trail.kind === "smoke" ? 0 : 140
        Item {
            id: puff
            property real t: 1                  // 0 when it appears, 1 when it has gone
            property real turn: 0
            property color tint: "white"
            function show(px, py) {
                x = px; y = py;
                turn = Math.random() * 360;
                tint = trail.kind === "combo" ? trail.look.combo(Math.floor(trail.count / 12)) : trail.look.c.accent;
                go.duration = trail.life;
                go.restart();
            }
            visible: t < 1
            NumberAnimation { id: go; target: puff; property: "t"; from: 0; to: 1; easing.type: Easing.Linear }
            Image {         // the skin's cursortrail
                visible: trail.kind === "skin"
                anchors.centerIn: parent
                width: Math.min(90, trail.art ? trail.art.w * 0.62 : 0) * trail.u; height: trail.art ? width * trail.art.h / trail.art.w : 0
                source: trail.kind === "skin" && trail.art ? trail.art.src : ""
                opacity: (1 - puff.t) * (trail.calm ? 0.5 : 0.75)
                mipmap: true
            }
            Image {         // cursor-smoke, as osu! leaves it when you hold a key
                visible: trail.kind === "puffs"
                anchors.centerIn: parent
                width: (trail.smoke ? Math.min(80, trail.smoke.w) : 0) * trail.u * (0.7 + puff.t * 1.1); height: trail.smoke ? width * trail.smoke.h / trail.smoke.w : 0
                source: trail.kind === "puffs" && trail.smoke ? trail.smoke.src : ""
                rotation: puff.turn + puff.t * 40
                opacity: (1 - puff.t) * 0.55
                mipmap: true
            }
            Rectangle {     // a comet: bright at the head, thinning out
                visible: trail.kind === "comet" || trail.kind === "combo"
                anchors.centerIn: parent
                width: 20 * trail.u * (1 - puff.t * 0.8); height: width; radius: width / 2
                color: puff.tint
                opacity: (1 - puff.t) * (trail.calm ? 0.45 : 0.8)
                border { width: Math.max(1, 3 * trail.u * (1 - puff.t)); color: Qt.rgba(1, 1, 1, 0.75) }
            }
        }
    }
}
