import QtQuick

// One key of the password: a hit circle with its number. It never knows which key it was.
Item {
    id: hit
    property var look
    property real u: 1
    property int no: 0
    property real to: 0                 // where it belongs in the row
    property string end: ""             // "", "back" (taken back), "miss" or "clear"
    property int wait: 0
    readonly property color tone: look.combo(no)
    signal gone()
    width: 113 * u; height: width
    x: to - width / 2; y: -height / 2
    Behavior on x { enabled: hit.end === "" && enter.done; NumberAnimation { duration: 280; easing.type: Easing.OutQuint } }

    Disc { anchors.fill: parent; look: hit.look; tone: hit.tone }
    Text {
        visible: !digits.visible
        anchors.centerIn: parent
        text: hit.no + 1
        font { family: hit.look.round; weight: 600; pixelSize: (hit.no > 8 ? 46 : 53) * hit.u }
        color: "white"
    }
    Row {
        id: digits
        visible: !!hit.look.pic("digit0")
        anchors.centerIn: parent
        height: 46 * hit.u
        Repeater {
            model: digits.visible ? String(hit.no + 1).split("") : []
            Image {
                required property string modelData
                readonly property var d: hit.look.pic("digit" + modelData)
                height: digits.height; width: d ? height * d.w / d.h : 0
                source: d ? d.src : ""; mipmap: true
            }
        }
    }
    Rectangle {
        id: ring
        anchors.centerIn: parent
        width: parent.width; height: width; radius: width / 2
        color: "transparent"
        border { width: 6 * hit.u; color: "white" }
        opacity: 0
    }
    ParallelAnimation {
        id: enter
        property bool done: false
        running: true
        onFinished: done = true
        NumberAnimation { target: hit; property: "scale"; from: 0.4; to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
        NumberAnimation { target: hit; property: "opacity"; from: 0; to: 1; duration: 90 }
        SequentialAnimation {
            ParallelAnimation {
                NumberAnimation { target: ring; property: "scale"; from: 2.1; to: 1; duration: 170 }
                NumberAnimation { target: ring; property: "opacity"; from: 0; to: 0.9; duration: 170 }
            }
            ParallelAnimation {
                NumberAnimation { target: ring; property: "scale"; to: 1.5; duration: 250; easing.type: Easing.OutCubic }
                NumberAnimation { target: ring; property: "opacity"; to: 0; duration: 250; easing.type: Easing.OutCubic }
            }
        }
    }
    onEndChanged: { enter.stop(); ring.opacity = 0; if (end === "back") back.start(); else if (end === "miss") miss.start(); else if (end === "clear") clear.start(); }
    SequentialAnimation {
        id: back
        ParallelAnimation {
            NumberAnimation { target: hit; property: "scale"; to: 0; duration: 150; easing.type: Easing.InQuad }
            NumberAnimation { target: hit; property: "opacity"; to: 0; duration: 150 }
        }
        ScriptAction { script: hit.gone() }
    }
    SequentialAnimation {
        id: miss
        PauseAnimation { duration: hit.wait }
        ParallelAnimation {
            NumberAnimation { target: hit; property: "y"; to: 350 * hit.u; duration: 600; easing.type: Easing.InCubic }
            NumberAnimation { target: hit; property: "rotation"; to: (hit.no % 2 ? 1 : -1) * (25 + hit.no * 5); duration: 600; easing.type: Easing.InCubic }
            SequentialAnimation { PauseAnimation { duration: 400 } NumberAnimation { target: hit; property: "opacity"; to: 0; duration: 200 } }
        }
        ScriptAction { script: hit.gone() }
    }
    SequentialAnimation {
        id: clear
        PauseAnimation { duration: hit.wait }
        ParallelAnimation {
            NumberAnimation { target: hit; property: "scale"; to: 1.7; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: hit; property: "opacity"; to: 0; duration: 280; easing.type: Easing.OutCubic }
        }
        ScriptAction { script: hit.gone() }
    }
}
