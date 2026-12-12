import QtQuick

// A slider for the settings panels. `shown` turns the value into the text on the right.
Item {
    id: sl
    property var ui
    property string text
    property real from: 0
    property real to: 1
    property real step: 0
    property real value: 0
    property var shown: v => String(Math.round(v))
    signal moved(real value)
    signal done(real value)                 // let go: for settings that cost something to change
    property real live: value
    onValueChanged: if (!area.pressed) live = value
    width: parent ? parent.width : 400; height: 50 * ui.u
    readonly property real at: to > from ? Math.max(0, Math.min(1, (live - from) / (to - from))) : 0
    Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - groove.width - 20 * sl.ui.u; text: sl.text; elide: Text.ElideRight; font { family: sl.ui.look.font; weight: 600; pixelSize: 22 * sl.ui.u } color: "white"; opacity: 0.88 }
    Text {
        anchors { right: groove.left; rightMargin: 14 * sl.ui.u; verticalCenter: parent.verticalCenter }
        text: sl.shown(sl.live)
        font { family: sl.ui.look.font; weight: 700; pixelSize: 18 * sl.ui.u } color: sl.ui.look.c.dim
    }
    Rectangle {
        id: groove
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 220 * sl.ui.u; height: 10 * sl.ui.u; radius: height / 2
        color: sl.ui.look.c.b3
        Rectangle { width: parent.width * sl.at; height: parent.height; radius: parent.radius; color: sl.ui.look.c.accent }
        Rectangle { x: (parent.width - width) * sl.at; anchors.verticalCenter: parent.verticalCenter; width: 44 * sl.ui.u; height: 24 * sl.ui.u; radius: height / 2; color: sl.ui.look.c.accent; scale: area.containsMouse ? 1.08 : 1; Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } } }
        MouseArea {
            id: area
            anchors { fill: parent; margins: -14 * sl.ui.u }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            function set(x) {
                let v = sl.from + Math.max(0, Math.min(1, (x - 14 * sl.ui.u) / groove.width)) * (sl.to - sl.from);
                if (sl.step > 0) v = sl.from + Math.round((v - sl.from) / sl.step) * sl.step;
                if (v !== sl.live) { sl.live = v; sl.moved(v); }
                if (sl.ui.touched) sl.ui.touched();
            }
            onPressed: m => set(m.x)
            onPositionChanged: m => { if (pressed) set(m.x); }
            onReleased: { sl.ui.link.sound("select", 1); sl.done(sl.live); }
        }
    }
}
