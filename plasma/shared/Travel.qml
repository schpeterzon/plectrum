import QtQuick

// Going to another virtual desktop: how far the picture behind the windows has moved along, a little and slower than they do.
QtObject {
    id: travel
    property bool on: true
    property point desk: Qt.point(0, 0)         // column and row
    property size desks: Qt.size(1, 1)
    readonly property bool many: on && desks.width * desks.height > 1
    property real x: on ? desk.x : 0
    property real y: on ? desk.y : 0
    // -1 to 1, from the first desktop to the last
    readonly property real acrossX: many && desks.width > 1 ? 2 * x / (desks.width - 1) - 1 : 0
    readonly property real acrossY: many && desks.height > 1 ? 2 * y / (desks.height - 1) - 1 : 0
    signal went(real dx, real dy)
    property point last: Qt.point(0, 0)
    property bool started: false
    onDeskChanged: {
        const dx = Math.sign(desk.x - last.x), dy = Math.sign(desk.y - last.y);
        last = desk;
        if (on && started && (dx || dy)) went(dx, dy);
    }
    Component.onCompleted: { last = desk; started = true; }
    Behavior on x { enabled: travel.started; NumberAnimation { duration: 800; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: travel.started; NumberAnimation { duration: 800; easing.type: Easing.OutCubic } }
}
