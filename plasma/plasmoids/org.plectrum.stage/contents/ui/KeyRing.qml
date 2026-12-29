import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "shared"

// The volume and brightness keys: a ring that comes in from the left, as on the desktop.
Item {
    id: ring
    property var look
    property real u: 1
    property bool up: false
    property string kind: "volume"
    property string label: ""
    property real value: 0
    readonly property bool off: value <= 0 && kind !== "brightness" && kind !== "keyboard"
    readonly property color tone: ({ volume: look.c.accent, microphone: look.combo(1), player: look.combo(2) })[kind] || look.combo(3)
    property real shown: 0
    Behavior on shown { enabled: ring.up; NumberAnimation { duration: 300; easing.type: Easing.OutQuint } }
    onValueChanged: shown = value
    function hit() { knock.restart(); }
    // another one than the ring just showed: it turns over instead of sliding from 30 % volume to 80 % brightness
    function swap() { turn.restart(); }

    Item {
        id: disc
        width: 214 * ring.u; height: width
        x: ring.up ? 54 * ring.u : -width - 20 * ring.u
        y: parent.height - height - 54 * ring.u
        Behavior on x { NumberAnimation { duration: ring.up ? 450 : 350; easing.type: ring.up ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 } }
        property real knocked: 1
        property real turned: 1
        scale: knocked * turned
        SequentialAnimation {
            id: knock
            NumberAnimation { target: disc; property: "knocked"; to: 1.05; duration: 50 }
            NumberAnimation { target: disc; property: "knocked"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
        }
        NumberAnimation { id: turn; target: disc; property: "turned"; from: 0.84; to: 1; duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.6 }

        Rectangle {
            anchors.fill: parent
            radius: width / 2; color: ring.look.c.b6; opacity: 0.96
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 1; shadowColor: "#b0000000"; shadowVerticalOffset: 6 * ring.u }
        }
        Shape {
            id: shape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            readonly property real line: 17 * ring.u
            readonly property real r: width / 2 - line * 1.05
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, 0.12); strokeWidth: shape.line; fillColor: "transparent"
                PathAngleArc { centerX: disc.width / 2; centerY: centerX; radiusX: shape.r; radiusY: shape.r; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: ring.shown < 0.5 ? "transparent" : ring.tone; strokeWidth: shape.line; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                PathAngleArc { centerX: disc.width / 2; centerY: centerX; radiusX: shape.r; radiusY: shape.r; startAngle: -90; sweepAngle: 359.9 * Math.min(1, ring.shown / 100) }
            }
            ShapePath {         // past 100 %: a second lap in white
                strokeColor: ring.shown <= 100.5 ? "transparent" : "white"; strokeWidth: shape.line * 0.4; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                PathAngleArc { centerX: disc.width / 2; centerY: centerX; radiusX: shape.r; radiusY: shape.r; startAngle: -90; sweepAngle: 359.9 * Math.max(0, Math.min(1, (ring.shown - 100) / 100)) }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !ring.off
            text: Math.round(ring.shown)
            font { family: ring.look.round; weight: 600; pixelSize: Math.max(1, 62 * ring.u) }
            color: "white"
        }
        Glyph {
            anchors.centerIn: parent
            visible: ring.off
            width: 62 * ring.u
            name: ring.kind === "microphone" ? "micoff" : "mute"
        }
        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 41 * ring.u
            width: 24 * ring.u
            opacity: 0.75
            name: ({ volume: "sound", brightness: "sun", keyboard: "keyboard", microphone: "mic", player: "music" })[ring.kind] || "sound"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 148 * ring.u
            width: Math.min(implicitWidth, 100 * ring.u)
            elide: Text.ElideRight
            text: ring.off ? "muted" : ring.label
            font { family: ring.look.font; weight: 700; pixelSize: Math.max(1, 17 * ring.u) }
            color: "white"; opacity: 0.75
        }
    }
}
