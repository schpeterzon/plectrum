import QtQuick
import "shared"

// The break itself, as between two parts of a map: black bars, a line that runs out, and arrows when it is about to go on
Item {
    id: rest
    property var owner
    property bool main: true
    property bool on: false
    property real u: 1
    readonly property var look: owner.skin
    readonly property real remains: owner.remains
    readonly property bool soon: on && remains <= Math.min(10, owner.now.secs * 0.2)
    readonly property var today: (owner.link.stats || {}).today || {}
    function span(m) { return m >= 60 ? Math.floor(m / 60) + "h " + String(m % 60).padStart(2, "0") + "m" : m + "m"; }

    focus: true
    property real began: 0
    property real touched: 0
    onOnChanged: if (on) began = touched = Date.now()
    // any key goes on, but not the rest of the word you were typing
    function skip() {
        const now = Date.now(), typing = now - touched < 700 || now - began < 1200;
        touched = now;
        if (on && !typing) owner.over();
    }
    Keys.onPressed: e => { e.accepted = true; if (!e.isAutoRepeat) skip(); }
    MouseArea { anchors.fill: parent; onClicked: if (rest.on && Date.now() - rest.began > 1200) rest.owner.over() }

    Rectangle { anchors.fill: parent; color: "#08060d"; opacity: rest.on ? 0.8 : 0; Behavior on opacity { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } } }
    component Bar: Rectangle {
        width: parent.width; height: Math.ceil(parent.height * 0.14)
        color: "#0c0a13"
        property real out: rest.on ? 0 : 1
        Behavior on out { NumberAnimation { duration: 800; easing.type: Easing.OutQuint } }
    }
    Bar { y: -height * 1.01 * out }
    Bar {
        y: parent.height - height + height * 1.01 * out
        Text {
            anchors.centerIn: parent
            visible: rest.main
            text: "Any key goes on"
            font { family: rest.look.font; weight: 600; pixelSize: Math.max(1, 20 * rest.u) }
            color: "white"; opacity: 0.55
        }
    }

    Item {
        anchors.fill: parent
        visible: rest.main && opacity > 0
        opacity: rest.on ? 1 : 0
        scale: rest.on ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: 450 } }
        Behavior on scale { NumberAnimation { duration: 700; easing.type: Easing.OutQuint } }

        Rectangle {
            id: line
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.3
            width: Math.max(height, parent.width * 0.44 * Math.max(0, rest.remains / (rest.owner.now.secs || 1)))
            Behavior on width { NumberAnimation { duration: 110 } }
            height: 16 * rest.u; radius: height / 2
            color: rest.look.c.accent
            Rectangle { anchors { fill: parent; margins: -7 * rest.u } radius: height / 2; color: parent.color; opacity: 0.18 }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.33
            readonly property int secs: Math.max(0, Math.ceil(rest.remains))
            Repeater {
                model: 3 + String(Math.floor(parent.secs / 60)).length
                Text {
                    required property int index
                    readonly property string all: Math.floor(parent.secs / 60) + ":" + String(parent.secs % 60).padStart(2, "0")
                    readonly property bool colon: text === ":"
                    text: all[index] || ""
                    width: (colon ? 82 : 158) * rest.u          // every digit as wide, so it does not wobble
                    horizontalAlignment: Text.AlignHCenter
                    font { family: rest.look.round; weight: 600; pixelSize: Math.max(1, 262 * rest.u) }
                    color: "white"
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.64
            text: rest.soon ? "Get ready" : "Look at something far away"
            font { family: rest.look.font; weight: 600; pixelSize: Math.max(1, 36 * rest.u) }
            color: "white"; opacity: 0.9
        }

        component Fact: Column {
            property string name
            property string value
            property bool end: false
            width: parent.width
            Text { width: parent.width; horizontalAlignment: end ? Text.AlignRight : Text.AlignLeft; text: name; font { family: rest.look.font; weight: 600; pixelSize: Math.max(1, 25 * rest.u) } color: "white"; opacity: 0.7 }
            Text { width: parent.width; horizontalAlignment: end ? Text.AlignRight : Text.AlignLeft; text: value; font { family: rest.look.round; weight: 600; pixelSize: Math.max(1, 52 * rest.u) } color: "white" }
        }
        component Side: Column {
            y: parent.height * 0.36
            width: parent.width * 0.21
            spacing: 26 * rest.u
            opacity: rest.soon ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 300 } }
        }
        Side {
            x: parent.width * 0.07
            Fact { name: rest.owner.now.first ? "Since you logged in" : "Since your last break"; value: rest.span(rest.owner.now.since || 0) }
            Fact { name: "Today"; value: rest.span(rest.today.minutes || 0) }
        }
        Side {
            x: parent.width * 0.72
            Fact { end: true; name: "Songs today"; value: rest.today.plays || 0 }
            Fact { end: true; visible: (rest.owner.link.stats || {}).accuracy !== null && (rest.owner.link.stats || {}).accuracy !== undefined; name: "Commands right"; value: Math.round((rest.owner.link.stats || {}).accuracy || 0) + "%" }
        }

        // about to go on: arrows from both sides
        component Arrow: Glyph {
            property real sway: 0
            name: "play"; ink: rest.look.c.accent
            width: 130 * rest.u; height: width
            y: (parent.height - height) / 2
            opacity: rest.soon ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            SequentialAnimation on sway {
                running: rest.soon; loops: Animation.Infinite
                NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 420; easing.type: Easing.InOutSine }
            }
        }
        Arrow { x: parent.width * 0.07 + 34 * rest.u * sway }
        Arrow { x: parent.width * 0.93 - width - 34 * rest.u * sway; rotation: 180 }
    }
}
