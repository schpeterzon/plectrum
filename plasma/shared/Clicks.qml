import QtQuick

// Where somebody clicks the desktop: a ring, the skin's 300, its lighting, or nothing.
Item {
    id: clicks
    property var look
    property real u: 1
    property string style: "ring"           // ring, hit, light, off
    property bool calm: false
    property int next: 0
    readonly property var hit: look ? look.pic("hit300") : null
    readonly property var light: look ? look.pic("lighting") : null
    function at(x, y) {
        if (style === "off") return;
        const r = pool.itemAt(next);
        next = (next + 1) % pool.count;
        if (r) r.show(x, y);
    }
    Repeater {
        id: pool
        model: clicks.style === "off" ? 0 : 8
        Item {
            id: one
            property real t: 1
            property color tint: "white"
            function show(px, py) { x = px; y = py; tint = clicks.look.combo(clicks.next); go.restart(); }
            visible: t < 1
            NumberAnimation { id: go; target: one; property: "t"; from: 0; to: 1; duration: clicks.style === "hit" ? 700 : 450 }
            Rectangle {
                visible: clicks.style === "ring"
                anchors.centerIn: parent
                width: 64 * clicks.u * (0.3 + one.t); height: width; radius: width / 2
                color: "transparent"
                border { width: 3 * clicks.u; color: clicks.look.c.accent }
                opacity: (1 - one.t) * (clicks.calm ? 0.5 : 0.9)
            }
            Item {          // the 300: pops in, waits, fades while drifting up a little
                visible: clicks.style === "hit"
                anchors.centerIn: parent
                readonly property real pop: Math.min(1, one.t / 0.18)
                scale: 0.6 + 0.4 * (1 - Math.pow(1 - pop, 3)) + (pop >= 1 ? 0.06 * Math.sin(Math.min(1, (one.t - 0.18) / 0.15) * Math.PI) : 0)
                opacity: one.t < 0.55 ? 1 : 1 - (one.t - 0.55) / 0.45
                transform: Translate { y: -one.t * 18 * clicks.u }
                Image {
                    visible: !!clicks.hit
                    anchors.centerIn: parent
                    width: (clicks.hit ? Math.min(160, clicks.hit.w) : 0) * 0.72 * clicks.u; height: clicks.hit ? width * clicks.hit.h / clicks.hit.w : 0
                    source: clicks.style === "hit" && clicks.hit ? clicks.hit.src : ""
                    mipmap: true
                }
                Text {
                    visible: !clicks.hit
                    anchors.centerIn: parent
                    text: "300"
                    font { family: clicks.look.round; weight: 700; pixelSize: 44 * clicks.u; italic: true }
                    color: "#66ccff"; style: Text.Outline; styleColor: "#1f3d66"
                }
            }
            Image {         // lighting: a burst of light in the combo colour's place
                visible: clicks.style === "light" && !!clicks.light
                anchors.centerIn: parent
                width: (clicks.light ? Math.min(260, clicks.light.w) : 0) * 0.8 * clicks.u * (0.8 + one.t * 0.6); height: clicks.light ? width * clicks.light.h / clicks.light.w : 0
                source: clicks.style === "light" && clicks.light ? clicks.light.src : ""
                opacity: (1 - one.t) * (clicks.calm ? 0.5 : 0.9)
                mipmap: true
            }
            Glow {
                visible: clicks.style === "light" && !clicks.light
                anchors.centerIn: parent
                width: 150 * clicks.u * (0.8 + one.t * 0.6); height: width
                edge: 0.05
                tint: one.tint
                power: (1 - one.t) * (clicks.calm ? 0.4 : 0.8)
            }
        }
    }
}
