import QtQuick

// The sides of the screen light up with the music: on the beat when we know it, else with every punch. Only the outer
// sides of the whole desktop do: with two screens side by side, the seam between them stays dark.
Item {
    id: edges
    property var look
    property real u: 1
    property bool kiai: false
    property real loose: 0                  // a glow that follows the music's punches, when there is no beat to flash on
    property bool leftOuter: true
    property bool rightOuter: true
    function flash(side, amp, length) { const e = side ? right : left; e.peak = (kiai ? 0.75 : 0.45) * amp; e.fade = length; e.go.restart(); }

    Edge { id: left; index: 0; outer: edges.leftOuter }
    Edge { id: right; index: 1; outer: edges.rightOuter }
    component Edge: Rectangle {
        id: edge
        required property int index
        property bool outer: true
        property real glow: 0
        property real peak: 0
        property real fade: 500
        readonly property alias go: going
        SequentialAnimation {
            id: going
            NumberAnimation { target: edge; property: "glow"; to: edge.peak; duration: 65; easing.type: Easing.OutQuad }
            NumberAnimation { target: edge; property: "glow"; to: 0; duration: edge.fade; easing.type: Easing.InQuad }
        }
        x: index ? parent.width - width : 0
        width: 320 * edges.u; height: parent.height
        opacity: Math.max(glow, edges.loose)
        visible: outer && opacity > 0.003
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: edge.index ? 1 : 0; color: edges.look.combo(edge.index) }
            GradientStop { position: edge.index ? 0 : 1; color: "transparent" }
        }
    }
}
