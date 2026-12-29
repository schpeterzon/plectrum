import QtQuick

// The desktop's background at rest, for the screens that come before it and over it: loading and locked.
Item {
    id: ground
    property var look
    property real unit: 1
    property real time: 0
    property real pulse: 0
    property string cover: ""           // the background of the osu! song that is playing
    readonly property bool pictured: photo.status === Image.Ready || beatmap.ready

    Rectangle { anchors.fill: parent; color: ground.look.c.b6 }
    Field { anchors.fill: parent; visible: photo.status !== Image.Ready && beatmap.cover < 1; look: ground.look; unit: ground.unit; time: ground.time; pulse: ground.pulse }
    Image {
        id: photo
        anchors.centerIn: parent
        width: parent.width * 1.02; height: parent.height * 1.02        // as the desktop keeps it, with room to move
        source: ground.look.pic("background") ? ground.look.pic("background").src : ""
        fillMode: Image.PreserveAspectCrop
        smooth: true
        visible: beatmap.cover < 1
    }
    Backdrop { id: beatmap; anchors.fill: photo; source: ground.cover; duration: 900 }
    Rectangle { anchors.fill: parent; color: "#0d0a14"; opacity: beatmap.ready ? 0.3 : photo.status === Image.Ready ? 0.12 : 0; Behavior on opacity { NumberAnimation { duration: 400 } } }
}
