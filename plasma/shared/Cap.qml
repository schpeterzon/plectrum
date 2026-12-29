import QtQuick

// A key and what it does.
Row {
    id: cap
    property var ui
    property string key
    property string text
    spacing: 10 * ui.u
    Rectangle {
        width: Math.max(height, name.implicitWidth + 22 * cap.ui.u); height: 36 * cap.ui.u; radius: 9 * cap.ui.u
        color: cap.ui.look.c.b3
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 5 * cap.ui.u; radius: 3 * cap.ui.u; color: "#40000000" }
        Text { id: name; anchors.centerIn: parent; anchors.verticalCenterOffset: -cap.ui.u; text: cap.key; font { family: cap.ui.look.font; weight: 700; pixelSize: 19 * cap.ui.u } color: "white" }
    }
    Text { anchors.verticalCenter: parent.verticalCenter; text: cap.text; font { family: cap.ui.look.font; weight: 600; pixelSize: 21 * cap.ui.u } color: cap.ui.look.c.dim }
}
