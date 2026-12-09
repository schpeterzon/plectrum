import QtQuick
import org.kde.kirigami as Kirigami

// One panel on the wheel of SongSelect.qml.
MouseArea {
    id: plate
    property var host
    property var line
    property bool chosen: false
    property bool small: false
    property string title
    property string under: ""
    property var icon: ""
    property string thumb: ""               // a cover picture, shown instead of the icon
    readonly property bool lit: containsMouse && (small || line.hot)
    readonly property var art: host.look.pic(chosen ? "panel" : small ? "panelSub" : "panelSet")
    readonly property color ink: art ? (chosen ? host.look.skin.activeText : host.look.skin.inactiveText) : "white"
    // under the pointer: the row slides out past where it rests, a light sweeps over it, its icon jumps
    property real pop: 0
    property real sweep: 1
    onLitChanged: if (lit) { popOut.stop(); popIn.restart(); shineRun.restart(); } else { popIn.stop(); popOut.restart(); }
    NumberAnimation { id: popIn; target: plate; property: "pop"; to: 1; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
    NumberAnimation { id: popOut; target: plate; property: "pop"; to: 0; duration: 260; easing.type: Easing.OutCubic }
    NumberAnimation { id: shineRun; target: plate; property: "sweep"; from: 0; to: 1; duration: 820; easing.type: Easing.InOutSine }
    width: parent.width + 160 * host.u
    height: (small ? 60 : 96) * host.u
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    x: (90 + (small ? 74 : 40) + line.bow * 70 - (chosen ? small ? 18 : 60 : 0)) * host.u
    Behavior on x { enabled: host.shown && !host.list.moving; NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }
    transform: [
        Translate { x: -plate.pop * (plate.small ? 18 : 34) * plate.host.u },
        Scale { origin.y: plate.height / 2; xScale: 1 + plate.pop * 0.012; yScale: 1 + plate.pop * (plate.small ? 0.03 : 0.05) }
    ]
    scale: pressed ? 0.985 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Slant {
        visible: !plate.art
        anchors.fill: parent
        radius: 16 * host.u
        color: Qt.lighter(line.own, 1.05)
        Rectangle {         // the coloured edge is what this one leaves uncovered
            x: (plate.chosen && !plate.small ? 40 : 12) * host.u
            width: parent.width - x; height: parent.height
            radius: parent.radius
            antialiasing: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: plate.small ? (plate.chosen ? host.look.c.b2 : host.look.c.b4) : host.look.deepen(line.own, plate.chosen ? 0.24 : 0.15) }
                GradientStop { position: 0.8; color: plate.small ? (plate.chosen ? host.look.c.b2 : host.look.c.b4) : host.look.deepen(line.own, plate.chosen ? 0.40 : 0.25) }
            }
            Behavior on x { NumberAnimation { duration: 300; easing.type: Easing.OutExpo } }
        }
        ShaderEffect {
            anchors.fill: parent
            visible: plate.pop > 0.01 || shineRun.running
            property real glow: Math.max(0, plate.pop)
            property real sweep: plate.sweep
            property real w: width
            property real h: height
            property real radius: parent.radius
            fragmentShader: Qt.resolvedUrl("shaders/shinebox.frag.qsb")
        }
    }
    Image {
        id: artwork
        visible: !!plate.art
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height * 1.10
        width: plate.art ? Math.max(parent.width * 0.75, height * plate.art.w / plate.art.h) : 0
        source: plate.art ? plate.art.src : ""
        opacity: plate.lit || plate.chosen ? 1 : 0.88
        Behavior on opacity { NumberAnimation { duration: 200 } }
        mipmap: true
    }
    // Beside the picture, never inside it: an effect that reads an item it sits in keeps that item tied to a
    // closed window, and Plasma then crashes when it quits (Qt 6.8 to 6.10).
    ShaderEffect {
        anchors.fill: artwork
        visible: artwork.visible && artwork.status === Image.Ready && (plate.pop > 0.01 || shineRun.running)
        opacity: artwork.opacity
        property real glow: Math.max(0, plate.pop)
        property real sweep: plate.sweep
        property real w: width
        property real h: height
        property var src: artwork
        fragmentShader: Qt.resolvedUrl("shaders/shine.frag.qsb")
    }
    Kirigami.ShadowedImage {
        id: cover
        visible: !plate.small && plate.thumb !== "" && status === Image.Ready
        x: 62 * host.u; anchors.verticalCenter: parent.verticalCenter
        width: 66 * host.u; height: width
        radius: 8 * host.u
        shadow { size: 10 * host.u; color: "#60000000" }
        source: plate.thumb
        sourceSize: Qt.size(128, 128)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        scale: 1 + plate.pop * 0.1
        rotation: plate.pop * -3
    }
    Kirigami.Icon {
        id: icon
        visible: !plate.small && !cover.visible && valid
        x: 66 * host.u; anchors.verticalCenter: parent.verticalCenter
        width: 56 * host.u; height: width
        source: plate.icon || ""
        fallback: ""
        animated: false
        Kirigami.Theme.inherit: false
        Kirigami.Theme.textColor: plate.ink
        scale: 1 + plate.pop * 0.16
        rotation: plate.pop * -4
    }
    Glyph {
        visible: plate.small; x: 64 * host.u; anchors.verticalCenter: parent.verticalCenter; width: 24 * host.u; name: "play"; ink: String(plate.ink)
        scale: 1 + plate.pop * 0.25
    }
    Column {
        // the text stops where a skin's panel picture usually has its own drawing on the right
        readonly property real room: plate.art && !plate.small ? 250 : 40
        x: (plate.small ? 104 : cover.visible ? 152 : icon.visible ? 146 : 66) * host.u + plate.pop * 6 * host.u
        anchors.verticalCenter: parent.verticalCenter
        width: host.list.width - (plate.small ? 104 : cover.visible ? 152 : icon.visible ? 146 : 66) * host.u - plate.x - room * host.u
        Text { width: parent.width; text: plate.title; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: host.look.font; weight: 700; pixelSize: (plate.small ? 24 : 30) * host.u } color: plate.ink }
        Text { width: parent.width; visible: text !== ""; text: plate.under !== plate.title ? plate.under : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: host.look.font; weight: 600; pixelSize: 21 * host.u } color: plate.ink; opacity: 0.82 + plate.pop * 0.18 }
    }
}
