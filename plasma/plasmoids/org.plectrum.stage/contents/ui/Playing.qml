import QtQuick
import "shared"

// The song playing, big: its picture, its name, how far in, and the buttons.
Item {
    id: pl
    property var look
    property var link
    property var host
    property real u: 1
    property rect usable
    property bool shown: false
    property real pulse: 0
    property real bpm: 0
    property bool kiai: false
    readonly property var np: link.np
    readonly property bool playing: !!np && np.playing
    function clock(s) { s = Math.max(0, Math.round(s)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    property real at: 0
    Timer { interval: 500; running: pl.shown; repeat: true; triggeredOnStart: true; onTriggered: pl.at = pl.link.position() }
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 350 } }

    Text {
        anchors.centerIn: parent
        visible: !pl.np
        text: "Play a song and it shows here."
        font { family: pl.look.font; weight: 700; pixelSize: 30 * pl.u } color: "white"; opacity: 0.55
    }
    Block {
        name: "player"; label: "now playing"; host: pl.host
        visible: !!pl.np || pl.host.editing
        width: Math.min(pl.usable.width * 0.86, 1500 * pl.u); height: 520 * pl.u
        defX: pl.usable.x + (pl.usable.width - width) / 2; defY: pl.usable.y + (pl.usable.height - height) / 2
        Item {
            id: cover
            width: parent.height; height: width
            scale: 1 + pl.pulse * 0.03
            Image { id: art; anchors.fill: parent; source: pl.np && pl.np.art ? pl.np.art : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: false; sourceSize: Qt.size(width, height) }
            Rounded { anchors.fill: parent; source: art; radius: 28 * pl.u; visible: art.status === Image.Ready }
            Rectangle {
                anchors.fill: parent; radius: 28 * pl.u
                visible: art.status !== Image.Ready
                color: pl.look.c.b5
                Glyph { anchors.centerIn: parent; width: parent.width * 0.3; name: "disc"; ink: String(pl.look.c.accent) }
            }
        }
        Column {
            x: cover.width + 60 * pl.u; width: parent.width - x
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10 * pl.u
            Text { width: parent.width; text: pl.np ? pl.np.title : ""; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap; textFormat: Text.PlainText; font { family: pl.look.font; weight: 700; pixelSize: 76 * pl.u } color: "white"; style: Text.Raised; styleColor: "#70000000" }
            Text { width: parent.width; text: pl.np ? pl.np.artist || pl.np.player || "" : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: pl.look.font; weight: 600; pixelSize: 40 * pl.u } color: pl.look.c.dim }
            Row {
                spacing: 12 * pl.u
                visible: pl.bpm > 0 || pl.kiai
                Rectangle { visible: pl.bpm > 0; width: bpmText.implicitWidth + 28 * pl.u; height: 40 * pl.u; radius: height / 2; color: pl.look.c.b5; Text { id: bpmText; anchors.centerIn: parent; text: Math.round(pl.bpm) + " bpm"; font { family: pl.look.font; weight: 700; pixelSize: 20 * pl.u } color: "white" } }
                Rectangle { visible: pl.kiai; width: kiaiText.implicitWidth + 28 * pl.u; height: 40 * pl.u; radius: height / 2; color: pl.look.c.accent; Text { id: kiaiText; anchors.centerIn: parent; text: "kiai"; font { family: pl.look.font; weight: 700; pixelSize: 20 * pl.u } color: "#1a1420" } }
            }
            Item { width: 1; height: 16 * pl.u }
            Item {
                width: parent.width; height: 34 * pl.u
                visible: !!pl.np && pl.np.len > 0
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8 * pl.u; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.16) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * (pl.np && pl.np.len ? Math.min(1, pl.at / pl.np.len) : 0); height: 8 * pl.u; radius: height / 2
                    color: pl.look.c.accent
                    Behavior on width { NumberAnimation { duration: 500 } }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !!pl.np && pl.np.seek
                    cursorShape: Qt.PointingHandCursor
                    onClicked: m => { pl.link.player("seek", Math.max(0, Math.min(1, m.x / width)) * pl.np.len); pl.link.sound("select", 2); }
                }
            }
            Text { text: pl.np && pl.np.len ? pl.clock(pl.at) + " / " + pl.clock(pl.np.len) : ""; font { family: pl.look.font; weight: 700; pixelSize: 22 * pl.u } color: pl.look.c.dim }
            Row {
                spacing: 14 * pl.u
                Repeater {
                    model: [["prev", "prev"], [pl.playing ? "pause" : "play", "toggle"], ["next", "next"]]
                    Rectangle {
                        id: btn
                        required property var modelData
                        required property int index
                        width: (index === 1 ? 84 : 68) * pl.u; height: width; radius: width / 2
                        color: btnArea.containsMouse ? pl.look.c.accent : pl.look.c.b5
                        scale: btnArea.pressed ? 0.92 : btnArea.containsMouse ? 1.08 : 1
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                        Accessible.name: modelData[1]
                        Accessible.role: Accessible.Button
                        Glyph { anchors.centerIn: parent; width: parent.width * 0.36; name: btn.modelData[0]; ink: btnArea.containsMouse ? "#1a1420" : "white" }
                        MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: pl.link.sound("hover", btn.index); onClicked: { pl.link.player(btn.modelData[1]); pl.link.sound("select", btn.index); } }
                    }
                }
            }
        }
    }
}
