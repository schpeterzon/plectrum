import QtQuick

// A slanted tab standing in the footer, or the skin's picture for it. Sits on the bottom edge of its parent.
MouseArea {
    id: b
    property var look
    property var link
    property real u: 1
    property real k: 1              // one osu! pixel
    property var art: null
    property var over: null
    property real tall: 110         // in osu! pixels; a few skins draw wallpaper-sized buttons
    property string name
    property string glyph
    property string tone
    property bool big: false
    readonly property real fit: art ? Math.min(k, Math.min(tall, 190) * k / art.h, (big ? 330 : 110) * k / art.w) : 1
    signal hit
    anchors.bottom: parent.bottom
    width: art ? art.w * fit : (big ? 240 : 200) * u
    height: art ? art.h * fit : 94 * u
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    Accessible.name: name
    Accessible.role: Accessible.Button
    onEntered: link.sound("hover", 2)
    onClicked: hit()
    Slant {
        visible: !b.art
        y: (b.containsMouse ? -9 : 0) * b.u; width: parent.width; height: parent.height + 20 * b.u
        radius: 14 * b.u
        color: b.big ? b.tone : b.look.c.b3
        Behavior on y { NumberAnimation { duration: 480; easing.type: Easing.OutElastic } }
        Rectangle { visible: !b.big; x: 12 * b.u; width: parent.width - 24 * b.u; height: 6 * b.u; radius: 3 * b.u; y: 8 * b.u; color: b.tone }
        Rectangle { anchors.fill: parent; radius: parent.radius; antialiasing: true; color: "white"; opacity: b.pressed ? 0.25 : b.containsMouse ? 0.1 : 0 }
    }
    Row {
        visible: !b.art
        anchors.centerIn: parent
        anchors.verticalCenterOffset: (b.containsMouse ? -5 : 2) * b.u
        spacing: 13 * b.u
        Glyph { anchors.verticalCenter: parent.verticalCenter; width: 25 * b.u; name: b.glyph; ink: b.big ? "#ffffff" : b.tone }
        Text { text: b.name; font { family: b.look.font; weight: 700; pixelSize: 25 * b.u } color: "white" }
    }
    Image { visible: !!b.art; anchors.fill: parent; source: b.art ? b.art.src : ""; mipmap: true; opacity: b.over || !b.containsMouse ? 1 : 0.85 }
    Image { visible: !!b.art && !!b.over; anchors.fill: parent; source: b.over ? b.over.src : ""; mipmap: true; opacity: b.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
}
