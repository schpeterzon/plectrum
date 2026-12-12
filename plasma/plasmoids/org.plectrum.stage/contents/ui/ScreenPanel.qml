import QtQuick
import "shared"

// What one side screen shows and how: right-click it, "Customise this screen…". Slides in from the right.
Item {
    id: panel
    property var look
    property var link
    property var conf                       // this screen's settings (the plasmoid's configuration)
    property real u: 1
    property bool shown: false
    property var roles: []
    property string role: ""
    property var skins: []
    signal close
    signal move
    signal touched
    function put(key, value) { conf[key] = value; }

    width: 600 * u
    visible: x < parent.width
    enabled: shown
    Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutExpo } }
    Connections {
        target: panel.link
        function onMessage(m) { if (m.t === "skins") panel.skins = m.list; }
    }
    onShownChanged: if (shown) link.send({ c: "skins" })

    Rectangle { anchors.fill: parent; color: panel.look.c.b5 }
    Rectangle { anchors.right: parent.left; width: 26 * panel.u; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#70000000" } } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: w => w.accepted = false }

    Text { id: title; x: 36 * panel.u; y: 28 * panel.u; text: "this screen"; font { family: panel.look.font; weight: 700; pixelSize: 46 * panel.u } color: "white" }
    Pill { anchors { right: parent.right; rightMargin: 30 * panel.u; verticalCenter: title.verticalCenter } ui: panel; icon: "close"; text: "Done"; onClicked: panel.close() }
    Flickable {
        id: page
        anchors { top: title.bottom; topMargin: 14 * panel.u; left: parent.left; leftMargin: 36 * panel.u; right: parent.right; rightMargin: 36 * panel.u; bottom: parent.bottom; bottomMargin: 20 * panel.u }
        clip: true
        contentHeight: col.height + 20 * panel.u
        boundsBehavior: Flickable.StopAtBounds
        ScreenOptions {
            id: col
            width: page.width
            ui: panel; conf: panel.conf; roles: panel.roles; role: panel.role; skins: panel.skins
            onPut: (key, value) => panel.put(key, value)
            onMove: panel.move()
        }
    }
}
