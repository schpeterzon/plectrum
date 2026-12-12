import QtQuick

// One of the desktop's mods: the skin's icon for it, or osu!'s shape and colours drawn here.
Item {
    id: badge
    property var look
    property string mod: "HD"
    property real size: 40                  // height
    readonly property var pic: look ? look.pic("mod" + mod) : null
    // the colours osu!lazer gives each kind of mod
    readonly property color tone: ({ EZ: "#b2ff66", DC: "#b2ff66", HR: "#ff6666", DT: "#ff6666", NC: "#ff6666", HD: "#ff6666", FL: "#ff6666", RX: "#66ccff", AP: "#66ccff" })[mod] || "#ffcc22"
    width: pic ? size * pic.w / pic.h : size * 1.45; height: size
    Image { anchors.fill: parent; visible: !!badge.pic; source: badge.pic ? badge.pic.src : ""; mipmap: true }
    Rectangle {
        anchors.fill: parent
        visible: !badge.pic
        radius: height * 0.3
        color: Qt.darker(badge.tone, 2.6)
        border { width: Math.max(1, badge.size * 0.07); color: badge.tone }
        Text { anchors.centerIn: parent; text: badge.mod; font { family: badge.look ? badge.look.round : ""; weight: 700; pixelSize: badge.size * 0.46 } color: badge.tone }
    }
}
