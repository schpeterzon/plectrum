import QtQuick
import QtQuick.Shapes
import "shared"

// osu!'s volume meters. Scroll on the desktop and they come in from the left: the speakers, then the music and
// Plectrum's own sounds. Point at a meter to scroll that one; click the big one to mute.
Item {
    id: meters
    property var look
    property var link
    property real u: 1
    property bool allowed: true

    property int master: 50
    property bool off: false
    property int music: -1                  // -1: the player cannot say
    property int effects: 55
    property string aim: "master"
    property double mine: 0                 // until then the numbers are ours, not the daemon's echo
    property real acc: 0
    property var pending: ({})

    function sync() {
        if (Date.now() < mine) return;
        if (link.vol) { master = link.vol.master; off = link.vol.off; }
        if (link.config.volume !== undefined) effects = link.config.volume;
        music = link.np && link.np.vol !== undefined ? link.np.vol : -1;
    }
    Connections {
        target: meters.link
        function onVolChanged() { meters.sync(); }
        function onConfigChanged() { meters.sync(); }
        function onNpChanged() { meters.sync(); }
    }
    Component.onCompleted: sync()

    // wheel: angleDelta.y; a notch of a mouse wheel (120) is 5 %, a touchpad gets there in small steps
    function scroll(dy, which) {
        if (!allowed) return;
        hold.restart();
        const key = which || (hover.hovered ? aim : "master");
        if (key === "music" && music < 0) return;
        if (key !== aim && !hover.hovered) aim = key;
        acc += dy;
        const n = Math.trunc(acc / 24);
        if (!n) return;
        acc -= n * 24;
        const now = key === "master" ? master : key === "music" ? music : effects;
        const v = Math.max(0, Math.min(key === "master" ? Math.max(100, now) : 100, now + n));
        if (v === now) { bump.target = meterOf(key); bump.restart(); return; }
        if (key === "master") { master = v; if (v > 0) off = false; }
        else if (key === "music") music = v;
        else effects = v;
        pending[key] = v;
        mine = Date.now() + 900;
        if (!flush.running) flush.start();
    }
    function toggleMute() {
        hold.restart();
        off = !off;
        mine = Date.now() + 900;
        link.send({ c: "vol", k: "mute", v: 0 });
        link.sound(off ? "back" : "select");
    }
    function meterOf(key) { return key === "master" ? big : key === "music" ? tune : fx; }
    Timer {     // a fast wheel sends at most one number every 70 ms, the latest
        id: flush
        interval: 70
        onTriggered: { for (const k in meters.pending) meters.link.send({ c: "vol", k: k, v: meters.pending[k] }); meters.pending = {}; }
    }
    Timer { id: hold; interval: 1600 }
    readonly property bool up: allowed && (hold.running || hover.hovered)
    onUpChanged: if (!up) aim = "master"

    property real open: up ? 1 : 0
    Behavior on open { NumberAnimation { duration: meters.up ? 420 : 300; easing.type: meters.up ? Easing.OutExpo : Easing.InCubic } }
    visible: open > 0.01

    Rectangle {         // a dark shade from the left edge, like osu!'s
        id: shade
        width: 460 * meters.u; height: parent.height
        x: -(1 - meters.open) * width * 0.6
        opacity: meters.open
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#c0000000" }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    Item {
        id: panel
        x: 70 * meters.u - (1 - meters.open) * 260 * meters.u
        anchors.verticalCenter: parent.verticalCenter
        width: 300 * meters.u; height: column.height
        opacity: meters.open
        HoverHandler { id: hover }
        Column {
            id: column
            spacing: 26 * meters.u
            Meter { id: big; key: "master"; label: meters.off ? "muted" : "master"; size: 200 * meters.u; value: meters.off ? 0 : meters.master; tone: meters.look.c.accent; order: 0 }
            Row {
                spacing: 30 * meters.u
                x: 10 * meters.u
                Meter { id: tune; key: "music"; label: "music"; size: 120 * meters.u; value: Math.max(0, meters.music); tone: meters.look.combo(1); order: 1; opacity: meters.music < 0 ? 0.35 : 1 }
                Meter { id: fx; key: "effects"; label: "effects"; size: 120 * meters.u; value: meters.effects; tone: meters.look.combo(2); order: 2 }
            }
        }
    }
    SequentialAnimation {       // already at the end: a little knock
        id: bump
        property Item target: big
        NumberAnimation { target: bump.target; property: "knock"; to: 1; duration: 60 }
        NumberAnimation { target: bump.target; property: "knock"; to: 0; duration: 380; easing.type: Easing.OutElastic }
    }

    component Meter: Item {
        id: m
        property string key
        property string label
        property real size
        property real value
        property color tone
        property int order
        property real knock: 0
        readonly property bool aimed: meters.aim === key && meters.up
        property real shown: value
        Behavior on shown { NumberAnimation { duration: 300; easing.type: Easing.OutQuint } }
        readonly property real ring: size * 0.085
        width: size; height: size + 40 * meters.u
        // in one after another
        transform: Translate { x: -(1 - meters.open) * (60 + m.order * 50) * meters.u; y: m.knock * -6 * meters.u }
        scale: aimed ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2 } }

        Rectangle {
            width: m.size; height: width; radius: width / 2
            color: meters.look.c.b6
            opacity: 0.92
            border { width: m.aimed ? 3 * meters.u : 0; color: Qt.rgba(1, 1, 1, 0.25) }
        }
        Shape {
            width: m.size; height: m.size
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, 0.1)
                strokeWidth: m.ring
                fillColor: "transparent"
                PathAngleArc { centerX: m.size / 2; centerY: m.size / 2; radiusX: m.size / 2 - m.ring; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: m.shown < 0.5 ? "transparent" : m.tone
                strokeWidth: m.ring
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc { centerX: m.size / 2; centerY: m.size / 2; radiusX: m.size / 2 - m.ring; radiusY: radiusX; startAngle: -90; sweepAngle: 359.9 * Math.min(1, m.shown / 100) }
            }
            ShapePath {     // past 100 %: a second lap in white
                strokeColor: m.shown <= 100 ? "transparent" : "white"
                strokeWidth: m.ring * 0.45
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc { centerX: m.size / 2; centerY: m.size / 2; radiusX: m.size / 2 - m.ring; radiusY: radiusX; startAngle: -90; sweepAngle: 359.9 * Math.max(0, Math.min(1, (m.shown - 100) / 100)) }
            }
        }
        Text {
            width: m.size; height: m.size
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: m.key === "music" && meters.music < 0 ? "–" : Math.round(m.shown)
            visible: !(m.key === "master" && meters.off)
            font { family: meters.look.font; weight: 700; pixelSize: m.size * 0.3 }
            color: "white"
        }
        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            y: m.size / 2 - width / 2
            width: m.size * 0.3
            name: "mute"
            visible: m.key === "master" && meters.off
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: m.size + 8 * meters.u
            text: m.label
            font { family: meters.look.font; weight: 700; pixelSize: 22 * meters.u }
            color: m.aimed ? "white" : meters.look.c.dim
        }
        MouseArea {
            width: m.size; height: m.size
            hoverEnabled: true
            cursorShape: m.key === "master" ? Qt.PointingHandCursor : Qt.ArrowCursor
            onEntered: { if (meters.aim !== m.key) meters.link.sound("hover", m.order); meters.aim = m.key; meters.acc = 0; hold.restart(); }
            onWheel: w => meters.scroll(w.angleDelta.y * (w.inverted ? -1 : 1), m.key)
            onClicked: if (m.key === "master") meters.toggleMute()
        }
    }
}
