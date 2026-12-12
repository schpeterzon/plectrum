import QtQuick
import QtQuick.Shapes
import "shared"

/*
 * The visualiser's other styles (the bars and the ring are Bars itself): a waveform, a kiai fountain, mania lanes and
 * judgements. They move with the music's beat: an osu! song's own timing when it has one, else the beat heard.
 */
Item {
    id: vis
    property var look
    property real u: 1
    property rect usable: Qt.rect(0, 0, width, height)
    property string style: "wave"           // wave, fountain, mania, judge
    property var colours: ["#ffffff"]
    property real power: 1                  // calm 0.6, normal 1, wild 1.6
    property int keys: 4                    // mania: 4 or 7 lanes
    property bool playing: false
    property bool kiai: false
    property var levels: []                 // Bars.now: 200 levels, 0 to 1
    property string song: ""                // a new song starts the judgements again
    onSongChanged: judge.reset()
    function fade(c, a) { const q = Qt.color(c); return Qt.rgba(q.r, q.g, q.b, a); }
    function tone(i) { return colours[((i % colours.length) + colours.length) % colours.length]; }

    // every frame (wave), every beat (the rest)
    function frame() { if (style === "wave") wave.draw(); }
    function beat(f, n, length, amp) {
        if (!playing) return;
        if (style === "fountain") fountain.throwUp(n, amp);
        else if (style === "mania") mania.beat(n, length);
        else if (style === "judge") judge.beat(f.e || 0, n);
    }

    // ------------------------------------------------------------------ waveform: the music's shape, mirrored
    Shape {
        id: wave
        visible: vis.style === "wave"
        anchors.fill: parent
        property var upper: []
        property var lower: []
        property var upper2: []
        function draw() {
            const l = vis.levels, n = 64, w = vis.usable.width, x0 = vis.usable.x, mid = vis.usable.y + vis.usable.height / 2;
            const reach = vis.usable.height * 0.34 * Math.sqrt(vis.power), t = [], b = [], t2 = [];
            for (let i = 0; i <= n; ++i) {
                // the low notes in the middle, the high ones out at the sides, like a mirror
                const k = Math.abs(i - n / 2) / (n / 2), j = Math.min(199, Math.floor(k * 120));
                let v = 0;
                for (let d = -2; d <= 2; ++d) v += (l[Math.max(0, Math.min(199, j + d))] || 0) / 5;
                const edge = Math.sin(Math.PI * i / n), x = x0 + w * i / n, y = v * reach * (0.35 + 0.65 * edge);
                t.push(Qt.point(x, mid - y)); b.push(Qt.point(x, mid + y)); t2.push(Qt.point(x, mid - y * 0.55));
            }
            upper = t; lower = b; upper2 = t2;
        }
        ShapePath {
            strokeColor: vis.tone(0); strokeWidth: 5 * vis.u; fillColor: vis.fade(vis.tone(0), 0.16)
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathPolyline { path: wave.upper }
        }
        ShapePath {
            strokeColor: vis.tone(1); strokeWidth: 5 * vis.u; fillColor: vis.fade(vis.tone(1), 0.16)
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathPolyline { path: wave.lower }
        }
        ShapePath {
            strokeColor: Qt.rgba(1, 1, 1, 0.7); strokeWidth: 2.5 * vis.u; fillColor: "transparent"
            PathPolyline { path: wave.upper2 }
        }
    }

    // ------------------------------------------------------------------ kiai fountain: triangles thrown up on the beat
    Item {
        id: fountain
        visible: vis.style === "fountain"
        anchors.fill: parent
        property int next: 0
        function throwUp(n, amp) {
            const many = Math.round((vis.kiai ? 16 : n === 0 ? 7 : 3) * vis.power * amp);
            for (let i = 0; i < many; ++i) {
                const p = drops.itemAt(next);
                next = (next + 1) % drops.count;
                if (p) p.fly(amp);
            }
        }
        Repeater {
            id: drops
            model: vis.style === "fountain" ? 160 : 0
            Item {
                id: drop
                property real t: 1
                property real x0; property real dx; property real rise; property real spin
                property color tint: "white"
                function fly(amp) {
                    x0 = vis.usable.x + vis.usable.width * (0.5 + (Math.random() - 0.5) * (vis.kiai ? 0.9 : 0.5));
                    dx = (Math.random() - 0.5) * vis.usable.width * 0.25;
                    rise = vis.usable.height * (0.35 + Math.random() * 0.45) * Math.min(1.25, amp * Math.sqrt(vis.power));
                    spin = (Math.random() - 0.5) * 720;
                    tint = vis.tone(Math.floor(Math.random() * 8));
                    life.duration = 1100 + Math.random() * 700;
                    life.restart();
                }
                visible: t < 1
                // up fast, slowing at the top, then falling: a throw
                x: x0 + dx * t
                y: vis.usable.y + vis.usable.height + 20 * vis.u - rise * 4 * t * (1 - t)
                rotation: spin * t
                opacity: t < 0.75 ? 1 : (1 - t) * 4
                NumberAnimation { id: life; target: drop; property: "t"; from: 0; to: 1; easing.type: Easing.Linear }
                Shape {
                    width: 26 * vis.u; height: width
                    x: -width / 2; y: -height / 2
                    ShapePath {
                        strokeColor: "white"; strokeWidth: 2 * vis.u; fillColor: vis.fade(drop.tint, 0.8)
                        startX: 13 * vis.u; startY: 0
                        PathLine { x: 26 * vis.u; y: 24 * vis.u }
                        PathLine { x: 0; y: 24 * vis.u }
                        PathLine { x: 13 * vis.u; y: 0 }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ mania: notes fall onto the line on the beat
    Item {
        id: mania
        visible: vis.style === "mania"
        anchors.fill: parent
        readonly property real lane: Math.min(110 * vis.u, vis.usable.width * 0.6 / vis.keys)
        readonly property real x0: vis.usable.x + (vis.usable.width - lane * vis.keys) / 2
        readonly property real line: vis.usable.y + vis.usable.height - 170 * vis.u
        property int next: 0
        property int last: -1
        // the lane colours of osu!mania: the middle one stands out, the rest take turns
        function laneTone(i) {
            if (vis.keys % 2 === 1 && i === (vis.keys - 1) / 2) return vis.tone(2);
            return (i % 2 === 0) !== (i >= vis.keys / 2 && vis.keys % 2 === 0) ? "#ffffff" : vis.tone(1);
        }
        // which lane: the loudest part of the music, spread over the lanes, never twice in a row
        function pick() {
            const l = vis.levels, per = Math.floor(160 / vis.keys);
            let best = -1, most = -1;
            for (let k = 0; k < vis.keys; ++k) {
                let v = Math.random() * 0.05;
                for (let j = 0; j < per; j += 4) v += l[k * per + j] || 0;
                if (k !== last && v > most) { most = v; best = k; }
            }
            last = best;
            return best;
        }
        function drop(k, travel) { const p = notes.itemAt(next); next = (next + 1) % notes.count; if (p) p.fall(k, travel); }
        function beat(n, length) {
            const travel = Math.max(400, Math.min(1400, length * 2));    // two beats from the top to the line: it lands on the beat
            drop(pick(), travel);
            if (vis.kiai || vis.power > 1.3) { half.travel = travel; half.interval = length / 2; half.restart(); }
            if (vis.kiai && n === 0) drop(pick(), travel);              // a chord at the start of a bar
        }
        Timer { id: half; property int travel: 800; onTriggered: mania.drop(mania.pick(), travel) }
        Repeater {          // the lanes
            model: vis.keys
            Rectangle {
                id: laneBox
                required property int index
                property real lit: 0
                x: mania.x0 + index * mania.lane; y: vis.usable.y
                width: mania.lane; height: vis.usable.height
                color: Qt.rgba(0, 0, 0, 0.45)
                border { width: 1; color: "#30ffffff" }
                Rectangle {     // the light up the lane when a note lands
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: vis.usable.y + vis.usable.height - mania.line }
                    height: 280 * vis.u
                    opacity: laneBox.lit * 0.5
                    gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: mania.laneTone(laneBox.index) } }
                }
                Rectangle {     // the key at the bottom
                    y: mania.line - vis.usable.y + 6 * vis.u
                    x: 6 * vis.u; width: parent.width - 12 * vis.u; height: 70 * vis.u; radius: 10 * vis.u
                    color: laneBox.lit > 0.5 ? mania.laneTone(laneBox.index) : Qt.rgba(1, 1, 1, 0.12)
                    border { width: 2 * vis.u; color: mania.laneTone(laneBox.index) }
                }
                NumberAnimation { id: fade; target: laneBox; property: "lit"; from: 1; to: 0; duration: 260; easing.type: Easing.OutQuad }
                function hit() { fade.restart(); }
            }
            id: lanes
        }
        Rectangle { x: mania.x0; y: mania.line - 2 * vis.u; width: mania.lane * vis.keys; height: 4 * vis.u; color: "white"; opacity: 0.85 }
        Repeater {          // the notes
            id: notes
            model: vis.style === "mania" ? 48 : 0
            Rectangle {
                id: note
                property int lane: 0
                function fall(k, travel) { lane = k; going.duration = travel; going.restart(); }
                x: mania.x0 + lane * mania.lane + 6 * vis.u
                width: mania.lane - 12 * vis.u; height: 30 * vis.u; radius: 8 * vis.u
                color: mania.laneTone(lane)
                border { width: 2 * vis.u; color: Qt.darker(color, 1.6) }
                visible: going.running
                NumberAnimation {
                    id: going; target: note; property: "y"; from: vis.usable.y - 40 * vis.u; to: mania.line - note.height / 2
                    onFinished: { const l = lanes.itemAt(note.lane); if (l) l.hit(); judgeAt.show(); }
                }
            }
        }
        Text {          // osu!mania's judgement over the lanes
            id: judgeAt
            function show() { pop.restart(); }
            anchors.horizontalCenter: parent.horizontalCenter
            y: mania.line - 280 * vis.u
            text: "300"
            font { family: vis.look.round; weight: 700; pixelSize: 56 * vis.u; italic: true }
            color: "#66ccff"; style: Text.Outline; styleColor: "#1f3d66"
            opacity: 0
            NumberAnimation { id: pop; target: judgeAt; property: "opacity"; from: 1; to: 0; duration: 380; easing.type: Easing.InQuad }
        }
    }

    // ------------------------------------------------------------------ judgements: every beat scored, with a combo
    Item {
        id: judge
        visible: vis.style === "judge"
        anchors.fill: parent
        property int combo: 0
        property int best: 0
        property var counts: [0, 0, 0, 0]       // 300, 100, 50, miss
        property string last: ""
        readonly property int total: counts[0] + counts[1] + counts[2] + counts[3]
        readonly property real accuracy: total ? (300 * counts[0] + 100 * counts[1] + 50 * counts[2]) / (300 * total) : 1
        readonly property string grade: total < 4 ? "" : accuracy === 1 ? "SS" : accuracy > 0.95 ? "S" : accuracy > 0.9 ? "A" : accuracy > 0.8 ? "B" : accuracy > 0.7 ? "C" : "D"
        property real level: 0                  // how loud this song's beats usually are
        function reset() { combo = 0; best = 0; counts = [0, 0, 0, 0]; level = 0; last = ""; }
        // a beat as loud as the song's usual beats is a 300, softer ones 100s and 50s, and one with no music under it a
        // miss: measured against the song itself, so a quiet song scores as well as a loud one
        function beat(energy, n) {
            level = level > 0 ? level * 0.9 + energy * 0.1 : energy;
            const r = energy / Math.max(level, 1), j = energy < 2 ? 3 : r >= 0.8 ? 0 : r >= 0.55 ? 1 : r >= 0.3 ? 2 : 3, c = counts.slice();
            c[j] += 1;
            counts = c;
            combo = j === 3 ? 0 : combo + 1;
            best = Math.max(best, combo);
            last = ["300", "100", "50", "miss"][j];
            shown.restart();
            if (j < 3) comboPop.restart();
        }
        readonly property var pics: ({ "300": vis.look.pic("hit300"), "100": vis.look.pic("hit100"), "50": vis.look.pic("hit50"), "miss": vis.look.pic("hit0") })
        readonly property var tones: ({ "300": "#66ccff", "100": "#88dd00", "50": "#ffcc22", "miss": "#ff4060" })
        Item {
            id: mark
            anchors.centerIn: parent
            property real t: 1
            visible: t < 1
            scale: t < 0.15 ? 0.6 + t / 0.15 * 0.5 : 1.1 - Math.min(0.1, t - 0.15)
            opacity: t < 0.6 ? 1 : (1 - t) / 0.4
            rotation: judge.last === "miss" ? 8 * t : 0
            NumberAnimation { id: shown; target: mark; property: "t"; from: 0; to: 1; duration: 650 }
            Image {
                readonly property var p: judge.pics[judge.last]
                visible: !!p
                anchors.centerIn: parent
                width: p ? Math.min(400, p.w) * 1.5 * vis.u : 0; height: p ? width * p.h / p.w : 0
                source: p ? p.src : ""
                mipmap: true
            }
            Text {
                visible: !judge.pics[judge.last]
                anchors.centerIn: parent
                text: judge.last
                font { family: vis.look.round; weight: 700; pixelSize: 120 * vis.u; italic: true }
                color: judge.tones[judge.last] || "white"; style: Text.Outline; styleColor: Qt.darker(color, 2.6)
            }
        }
        Text {          // the combo, bottom left, as osu! shows it
            id: comboText
            x: vis.usable.x + 50 * vis.u; y: vis.usable.y + vis.usable.height - height - 40 * vis.u
            text: judge.combo + "x"
            font { family: vis.look.round; weight: 700; pixelSize: 110 * vis.u }
            color: "white"; style: Text.Outline; styleColor: "#60000000"
            transformOrigin: Item.BottomLeft
            SequentialAnimation {
                id: comboPop
                NumberAnimation { target: comboText; property: "scale"; to: 1.18; duration: 60; easing.type: Easing.OutQuad }
                NumberAnimation { target: comboText; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutQuad }
            }
        }
        Column {        // accuracy and grade, top right
            anchors { right: parent.right; rightMargin: vis.width - vis.usable.x - vis.usable.width + 50 * vis.u }
            y: vis.usable.y + 40 * vis.u
            Text { anchors.right: parent.right; text: (judge.accuracy * 100).toFixed(2) + "%"; font { family: vis.look.round; weight: 600; pixelSize: 58 * vis.u } color: "white"; style: Text.Outline; styleColor: "#60000000" }
            Text { anchors.right: parent.right; text: judge.best + "x best · " + judge.counts[3] + " miss" + (judge.counts[3] === 1 ? "" : "es"); font { family: vis.look.font; weight: 700; pixelSize: 24 * vis.u } color: vis.look.c.dim }
            Grade { anchors.right: parent.right; look: vis.look; u: vis.u; grade: judge.grade; size: 120 * vis.u }
        }
    }
}
