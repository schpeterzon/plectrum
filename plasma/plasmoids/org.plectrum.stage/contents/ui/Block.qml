import QtQuick
import "shared"

// Something on a side screen that can be moved: right-click the screen, "Move things on this screen", and drag it.
// Where it goes is kept per screen, as a share of the screen, so it stays put when the screen changes size.
Item {
    id: blk
    property string name
    property string label: name
    property var host                       // the side screen: editing, layout, usable, u, lookNow, linkNow, place()
    property real defX: 0
    property real defY: 0
    readonly property var at: host && host.layout ? host.layout[name] || null : null
    function home() {
        if (!host) return;
        x = at ? host.usable.x + at[0] * host.usable.width : defX;
        y = at ? host.usable.y + at[1] * host.usable.height : defY;
    }
    onAtChanged: home()
    onDefXChanged: home()
    onDefYChanged: home()
    Component.onCompleted: home()
    Rectangle {
        z: 10
        anchors { fill: parent; margins: -12 * blk.host.u }
        visible: blk.host.editing
        color: area.drag.active ? "#30ffffff" : "#14ffffff"
        radius: 14 * blk.host.u
        border { width: 3 * blk.host.u; color: blk.host.lookNow.c.accent }
        Rectangle {
            x: 14 * blk.host.u; y: -height / 2
            width: tag.implicitWidth + 26 * blk.host.u; height: 36 * blk.host.u; radius: height / 2
            color: blk.host.lookNow.c.accent
            Row {
                id: tag
                anchors.centerIn: parent
                spacing: 8 * blk.host.u
                Glyph { anchors.verticalCenter: parent.verticalCenter; width: 16 * blk.host.u; name: "move"; ink: "#1a1420" }
                Text { text: blk.label; font { family: blk.host.lookNow.font; weight: 700; pixelSize: 17 * blk.host.u } color: "#1a1420" }
            }
        }
    }
    MouseArea {
        id: area
        z: 11
        anchors { fill: parent; margins: -12 * blk.host.u }
        visible: blk.host.editing
        drag.target: blk
        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: blk.host.linkNow.sound("hover", 2)
        onReleased: { blk.host.place(blk.name, blk.x, blk.y); blk.host.linkNow.sound("select", 1); }
    }
}
