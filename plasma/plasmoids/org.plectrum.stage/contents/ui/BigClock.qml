import QtQuick
import QtQuick.Shapes
import "shared"

// A big clock: the seconds go round like a spinner, and it gives a little on the beat.
Item {
    id: big
    property var look
    property var host
    property real u: 1
    property rect usable
    property bool shown: false
    property bool hour12: false
    property real pulse: 0
    property date now: new Date()
    Timer { interval: 250; running: big.shown; repeat: true; triggeredOnStart: true; onTriggered: big.now = new Date() }
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 350 } }

    Block {
        id: face
        name: "clock"; label: "clock"; host: big.host
        readonly property real d: Math.min(big.usable.width, big.usable.height) * 0.72
        width: d; height: d
        defX: big.usable.x + (big.usable.width - d) / 2; defY: big.usable.y + (big.usable.height - d) / 2
        scale: 1 + big.pulse * 0.025
        readonly property real sec: (big.now.getSeconds() + big.now.getMilliseconds() / 1000) / 60
        Rectangle { anchors.fill: parent; radius: width / 2; color: big.look.c.b6; opacity: 0.55; border { width: 10 * big.u; color: Qt.rgba(1, 1, 1, 0.12) } }
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: big.look.c.accent; strokeWidth: 10 * big.u; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: face.d / 2; centerY: face.d / 2; radiusX: face.d / 2 - 5 * big.u; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * face.sec }
            }
        }
        Column {
            anchors.centerIn: parent
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(big.now, big.hour12 ? "h:mm" : "hh:mm")
                font { family: big.look.round; weight: 600; pixelSize: face.d * 0.27 } color: "white"
                style: Text.Raised; styleColor: "#60000000"
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (big.hour12 ? Qt.formatTime(big.now, "ap").toLowerCase() + "  ·  " : "") + big.now.toLocaleDateString(big.look.words, "dddd d MMMM").toLowerCase()
                font { family: big.look.font; weight: 700; pixelSize: face.d * 0.05 } color: big.look.c.dim
            }
        }
    }
}
