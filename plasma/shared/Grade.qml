import QtQuick

// A grade as osu! gives it: the skin's ranking picture, or the letter in osu!'s colours.
Item {
    id: g
    property var look
    property real u: 1
    property string grade: ""               // SS, S, A, B, C, D (SSH and SH: silver, with Hidden)
    property real size: 120
    readonly property var pic: look && grade ? look.pic("rank" + grade) : null
    readonly property color tone: ({ SS: "#ffe066", SSH: "#e0e8f0", S: "#ffc23d", SH: "#d0d8e0", A: "#8bd93a", B: "#4fb3ff", C: "#c46bff", D: "#ff5a5a" })[grade] || "white"
    visible: grade !== ""
    width: pic ? size * pic.w / pic.h : letter.implicitWidth; height: size
    Image { anchors.fill: parent; visible: !!g.pic; source: g.pic ? g.pic.src : ""; mipmap: true; fillMode: Image.PreserveAspectFit }
    Text {
        id: letter
        visible: !g.pic
        anchors.centerIn: parent
        text: g.grade.replace("H", "")
        font { family: g.look ? g.look.round : ""; weight: 700; pixelSize: g.size * 0.9; italic: true }
        color: g.tone; style: Text.Outline; styleColor: Qt.darker(g.tone, 2.4)
        renderType: g.size > 160 ? Text.CurveRendering : Text.QtRendering       // this large the usual way shows corners
    }
}
