import QtQuick

// A switch for the settings panels. `ui` gives look, link and u (the panel itself).
Item {
    id: sw
    property var ui
    property string text
    property string hint: ""
    property bool on
    signal flip(bool value)
    width: parent ? parent.width : 400; height: hint ? Math.max(64 * ui.u, words.height + 14 * ui.u) : 42 * ui.u
    opacity: enabled ? 1 : 0.5
    Accessible.name: text
    Accessible.role: Accessible.CheckBox
    Accessible.checked: on
    Column {
        id: words
        anchors { left: parent.left; right: knob.left; rightMargin: 16 * sw.ui.u; verticalCenter: parent.verticalCenter }
        Text { width: parent.width; text: sw.text; elide: Text.ElideRight; font { family: sw.ui.look.font; weight: 600; pixelSize: 22 * sw.ui.u } color: "white"; opacity: area.containsMouse ? 1 : 0.88 }
        Text { width: parent.width; visible: sw.hint !== ""; text: sw.hint; wrapMode: Text.Wrap; font { family: sw.ui.look.font; weight: 600; pixelSize: 16 * sw.ui.u } color: sw.ui.look.c.dim }
    }
    Rectangle {
        id: knob
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 58 * sw.ui.u; height: 24 * sw.ui.u; radius: height / 2
        color: sw.on ? sw.ui.look.c.accent : "transparent"
        border { width: 4 * sw.ui.u; color: sw.ui.look.c.accent }
        scale: area.containsMouse ? 1.08 : 1
        Behavior on color { ColorAnimation { duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutElastic } }
    }
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onEntered: sw.ui.link.sound("hover", 2)
        onClicked: { sw.ui.link.sound("select", sw.on ? 0 : 3); sw.flip(!sw.on); if (sw.ui.touched) sw.ui.touched(); }
    }
}
