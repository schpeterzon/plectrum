import QtQuick
import QtQuick.Window

// The big circle. Without a skin it is a white ring with triangles inside, with one it is the skin's hit circle.
Item {
    id: circle
    property var look
    property real time: 0
    property real flash: 0
    property string label: ""           // "21:47"
    property real beat: -1              // 0..1 inside the current beat, -1 without one
    property bool approaching: false
    readonly property var art: large("circle")
    readonly property bool ownDigits: !!look.pic("digit0")
    readonly property var ring: large("approach")
    function large(key) { return look.pic(key + "Big") || look.pic(key); }      // drawn for this size by band/sharp.py
    height: width

    Fine {
        visible: !!circle.ring && circle.approaching && circle.beat >= 0
        anchors.centerIn: parent
        width: circle.ring ? circle.width * circle.ring.w / 118 * (1 + 0.85 * (1 - circle.beat)) : 0
        height: width
        picture: circle.ring ? circle.ring.src : ""
        opacity: Math.min(0.8, circle.beat * 1.6)
    }
    ShaderEffect {
        anchors.fill: parent
        visible: !circle.art
        property real time: circle.time
        property real px: width * Screen.devicePixelRatio
        property real flash: circle.flash
        property color tint: circle.look.custom ? circle.look.c.accent : "#f963a6"
        fragmentShader: Qt.resolvedUrl("shaders/logo.frag.qsb")
    }
    Fine {
        id: plate
        anchors.centerIn: parent
        width: circle.width * (circle.look.skin && circle.look.skin.circle || 1); height: width
        picture: circle.art ? circle.art.src : ""
    }
    Fine { anchors.fill: plate; z: circle.look.skin && circle.look.skin.overlayAbove ? 2 : 0; picture: circle.look.pic("overlay") ? circle.large("overlay").src : "" }
    Text {
        z: 1
        visible: !circle.ownDigits
        anchors { centerIn: parent; verticalCenterOffset: -circle.width * 0.01 }
        text: circle.label
        font { family: circle.look.round; weight: 600; pixelSize: Math.max(1, circle.width * (circle.label.length > 4 ? 0.315 : 0.35)); letterSpacing: -circle.width * 0.006 }
        color: "white"
        style: circle.art ? Text.Outline : Text.Normal
        styleColor: "#30000000"
        renderType: Text.CurveRendering
    }
    Row {       // the skin's own numbers
        id: numbers
        z: 1
        visible: circle.ownDigits
        anchors.centerIn: parent
        height: circle.width * 0.30
        spacing: height * 0.04
        scale: Math.min(1, circle.width * 0.72 / Math.max(1, width))
        Repeater {
            model: circle.ownDigits ? circle.label.split("") : []
            Item {
                required property string modelData
                readonly property var d: circle.large("digit" + modelData)
                height: numbers.height
                width: d ? height * d.w / d.h : height * 0.24
                Fine { anchors { fill: parent; margins: -(parent.d && parent.d.room || 0) * numbers.height } picture: parent.d ? parent.d.src : "" }
                Repeater {
                    model: parent.d ? 0 : 2
                    Rectangle { required property int index; width: numbers.height * 0.15; height: width; radius: width / 2; x: (parent.width - width) / 2; y: numbers.height * (index ? 0.66 : 0.24) }
                }
            }
        }
    }
}
