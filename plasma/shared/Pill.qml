import QtQuick

// A button for the settings panels: an icon and a word or two.
Rectangle {
    id: pill
    property var ui
    property string icon: ""
    property string text
    property bool strong: false
    property int tone: 0
    signal clicked
    width: row.implicitWidth + 40 * ui.u; height: 48 * ui.u; radius: 10 * ui.u
    color: strong ? (area.containsMouse ? Qt.lighter(ui.look.c.accent, 1.1) : ui.look.c.accent) : area.containsMouse ? ui.look.c.b2 : ui.look.c.b3
    Behavior on color { ColorAnimation { duration: 120 } }
    scale: area.pressed ? 0.95 : 1
    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
    opacity: enabled ? 1 : 0.45
    Accessible.name: text
    Accessible.role: Accessible.Button
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10 * pill.ui.u
        Glyph { visible: pill.icon !== ""; anchors.verticalCenter: parent.verticalCenter; width: 20 * pill.ui.u; name: pill.icon || "play"; ink: pill.strong ? "#1a1420" : String(pill.ui.look.c.accent) }
        Text { visible: pill.text !== ""; text: pill.text; font { family: pill.ui.look.font; weight: 700; pixelSize: 19 * pill.ui.u } color: pill.strong ? "#1a1420" : "white" }
    }
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onEntered: pill.ui.link.sound("hover", pill.tone)
        onClicked: { pill.ui.link.sound("select", pill.tone); pill.clicked(); if (pill.ui.touched) pill.ui.touched(); }
    }
}
