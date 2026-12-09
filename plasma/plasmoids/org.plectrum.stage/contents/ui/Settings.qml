import QtQuick
import "shared"

// Slides in from the left, like osu!'s.
Item {
    id: panel
    property var look
    property var link
    property real u: 1
    property bool shown: false
    property bool ownWallpaper: false
    property bool hour12: false
    property bool trail: true
    readonly property alias picker: picker
    signal touched
    signal configure(string key, bool value)
    signal system

    width: 620 * u
    visible: x > -width
    enabled: shown
    Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutExpo } }

    Rectangle { anchors.fill: parent; color: panel.look.c.b5 }
    Rectangle { anchors.left: parent.right; width: 26 * panel.u; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#70000000" } GradientStop { position: 1; color: "transparent" } } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: panel.touched(); onWheel: w => panel.touched() }

    component Heading: Row {
        property string icon
        property string text
        spacing: 14 * panel.u
        Glyph { anchors.verticalCenter: parent.verticalCenter; width: 27 * panel.u; name: parent.icon; ink: String(panel.look.c.accent) }
        Text { text: parent.text; font { family: panel.look.font; weight: 700; pixelSize: 30 * panel.u } color: "white" }
    }
    component Switch: Item {
        id: sw
        property string text
        property bool on
        signal flip(bool value)
        width: parent.width; height: 42 * panel.u
        Accessible.name: text
        Accessible.role: Accessible.CheckBox
        Accessible.checked: on
        Text { anchors.verticalCenter: parent.verticalCenter; text: sw.text; font { family: panel.look.font; weight: 600; pixelSize: 22 * panel.u } color: "white"; opacity: area.containsMouse ? 1 : 0.88 }
        Rectangle {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: 58 * panel.u; height: 24 * panel.u; radius: height / 2
            color: sw.on ? panel.look.c.accent : "transparent"
            border { width: 4 * panel.u; color: panel.look.c.accent }
            scale: area.containsMouse ? 1.08 : 1
            Behavior on color { ColorAnimation { duration: 160 } }
            Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutElastic } }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: panel.link.sound("hover", 2); onClicked: { panel.link.sound("select", sw.on ? 0 : 3); sw.flip(!sw.on); panel.touched(); } }
    }

    Column {
        id: head
        x: 36 * panel.u; y: 28 * panel.u; width: parent.width - 72 * panel.u
        spacing: 12 * panel.u
        Text { text: "settings"; font { family: panel.look.font; weight: 700; pixelSize: 46 * panel.u } color: "white" }
        Heading { icon: "palette"; text: "Skin" }
    }
    SkinList {
        id: picker
        anchors { top: head.bottom; topMargin: 14 * panel.u; left: head.left; right: head.right; bottom: rest.top; bottomMargin: 22 * panel.u }
        look: panel.look; link: panel.link; u: panel.u
        onTouched: panel.touched()
    }
    Column {
        id: rest
        anchors { left: head.left; right: head.right; bottom: parent.bottom; bottomMargin: 26 * panel.u }
        Heading { icon: "sound"; text: "Sound" }
        Item {
            width: parent.width; height: 50 * panel.u
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Desktop sounds"; font { family: panel.look.font; weight: 600; pixelSize: 22 * panel.u } color: "white" }
            Rectangle {
                id: groove
                readonly property real level: (panel.link.config.volume ?? 55) / 100
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 270 * panel.u; height: 10 * panel.u; radius: height / 2
                color: panel.look.c.b3
                Rectangle { width: parent.width * groove.level; height: parent.height; radius: parent.radius; color: panel.look.c.accent }
                Rectangle { x: (parent.width - width) * groove.level; anchors.verticalCenter: parent.verticalCenter; width: 48 * panel.u; height: 24 * panel.u; radius: height / 2; color: panel.look.c.accent }
                MouseArea {
                    anchors { fill: parent; margins: -14 * panel.u }
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    function set(x) { panel.link.send({ c: "set", k: "volume", v: Math.round(Math.max(0, Math.min(1, (x - 14 * panel.u) / groove.width)) * 100) }); panel.touched(); }
                    onPressed: m => set(m.x)
                    onPositionChanged: m => set(m.x)
                }
            }
        }
        Switch { text: "Mute desktop sounds"; on: panel.link.muted; onFlip: v => panel.link.send({ c: "mute", on: v }) }
        Switch { text: "Sounds for windows"; on: !!panel.link.config.window_sounds; onFlip: v => panel.link.send({ c: "set", k: "window_sounds", v: v }) }
        Item { width: 1; height: 14 * panel.u }
        Heading { icon: "sliders"; text: "Desktop" }
        Switch { text: "Pointer from the skin"; on: panel.link.config.skin_cursor !== false; onFlip: v => panel.link.send({ c: "set", k: "skin_cursor", v: v }) }
        Switch { text: "Pointer trail on the desktop"; on: panel.trail; onFlip: v => panel.configure("trail", v) }
        Switch { text: "Show my own wallpaper"; on: panel.ownWallpaper; onFlip: v => panel.configure("ownWallpaper", v) }
        Switch { text: "12-hour clock"; on: panel.hour12; onFlip: v => panel.configure("hour12", v) }
        Item { width: 1; height: 14 * panel.u }
        Rectangle {
            width: parent.width; height: 58 * panel.u; radius: 12 * panel.u
            color: sys.containsMouse ? panel.look.c.b2 : panel.look.c.b3
            Text { anchors.centerIn: parent; text: "KDE System Settings"; font { family: panel.look.font; weight: 700; pixelSize: 22 * panel.u } color: "white" }
            MouseArea { id: sys; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: panel.link.sound("hover", 1); onClicked: { panel.link.sound("launch"); panel.system(); } }
        }
    }
}
