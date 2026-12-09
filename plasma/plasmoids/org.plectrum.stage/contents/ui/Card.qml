import QtQuick
import org.kde.coreaddons as KCoreAddons
import "shared"

// The top left of osu!'s main menu: your player card, and a few lines about the computer under it.
// The level comes from the time spent at this desktop (not on the lock screen): level 2 after half an hour,
// 3 after two hours, 5 after eight, each one further away than the last.
Item {
    id: card
    property var look
    property var link
    property real u: 1
    property bool shown: true
    signal open

    KCoreAddons.KUser { id: user }
    readonly property var stats: link.stats || ({ minutes: 0, plays: 0, songs: 0, since: 0 })
    readonly property int level: 1 + Math.floor(Math.sqrt(stats.minutes / 30))
    readonly property real progress: (stats.minutes - 30 * Math.pow(level - 1, 2)) / (30 * (Math.pow(level, 2) - Math.pow(level - 1, 2)))
    readonly property string name: user.fullName || user.loginName || "you"
    property double now: Date.now()
    onStatsChanged: now = Date.now()
    Timer { interval: 30000; running: card.shown; repeat: true; triggeredOnStart: true; onTriggered: card.now = Date.now() }

    function span(seconds) {
        const m = Math.floor(seconds / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
        const part = (n, one) => n + " " + one + (n === 1 ? "" : "s");
        if (d) return part(d, "day") + ", " + part(h % 24, "hour");
        if (h) return part(h, "hour") + ", " + part(m % 60, "minute");
        return part(Math.max(1, m), "minute");
    }
    function hm(minutes) { const h = Math.floor(minutes / 60); return h ? h + "h " + String(minutes % 60).padStart(2, "0") + "m" : minutes + "m"; }

    width: 440 * u; height: lines.y + lines.height
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 350 } }
    transform: Translate { x: card.shown ? 0 : -80 * card.u; Behavior on x { NumberAnimation { duration: 600; easing.type: Easing.OutExpo } } }

    MouseArea {
        id: face
        width: parent.width; height: 118 * card.u
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: card.link.sound("hover", 3)
        onClicked: { card.link.sound("select"); card.open(); }
        scale: pressed ? 0.97 : containsMouse ? 1.025 : 1
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
        Accessible.role: Accessible.Button
        Accessible.name: card.name + ", level " + card.level

        Rectangle {
            anchors.fill: parent
            radius: 14 * card.u
            color: card.look.c.b6
            opacity: 0.88
            border { width: face.containsMouse ? 2 * card.u : 0; color: card.look.c.accent }
        }
        Item {         // the picture, or the first letter of your name
            id: pic
            x: 12 * card.u; y: 12 * card.u
            width: parent.height - 24 * card.u; height: width
            Rectangle {
                anchors.fill: parent; radius: 12 * card.u
                color: card.look.c.accent
                visible: avatar.status !== Image.Ready
                Text { anchors.centerIn: parent; text: card.name.charAt(0).toUpperCase(); font { family: card.look.font; weight: 700; pixelSize: 52 * card.u } color: "white" }
            }
            Image {
                id: avatar
                anchors.fill: parent
                source: user.faceIconUrl
                sourceSize: Qt.size(192, 192)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Rounded { anchors.fill: parent; source: avatar; radius: 12 * card.u; visible: avatar.status === Image.Ready }
        }
        Column {
            x: pic.x + pic.width + 16 * card.u
            width: parent.width - x - 18 * card.u
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3 * card.u
            Text { width: parent.width; text: card.name; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: card.look.font; weight: 700; pixelSize: 26 * card.u } color: "white" }
            Text { text: "Time here: " + card.hm(card.stats.minutes); textFormat: Text.PlainText; font { family: card.look.font; weight: 600; pixelSize: 17 * card.u } color: card.look.c.dim }
            Text { text: "Songs played: " + card.stats.plays.toLocaleString(Qt.locale(), "f", 0); textFormat: Text.PlainText; font { family: card.look.font; weight: 600; pixelSize: 17 * card.u } color: card.look.c.dim }
            Row {
                spacing: 10 * card.u
                Text { id: lv; text: "Lv" + card.level; font { family: card.look.font; weight: 700; pixelSize: 17 * card.u } color: "white" }
                Rectangle {
                    anchors.verticalCenter: lv.verticalCenter
                    width: 170 * card.u; height: 8 * card.u; radius: height / 2
                    color: "#33ffffff"
                    Rectangle {
                        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, card.progress))); height: parent.height; radius: height / 2
                        color: card.look.c.accent
                        Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutExpo } }
                    }
                }
            }
        }
    }
    Column {        // as osu! tells you how many beatmaps you have and how long it has been running
        id: lines
        x: 6 * card.u
        y: face.height + 12 * card.u
        spacing: 2 * card.u
        Text {
            visible: card.stats.songs > 0
            text: "You have " + card.stats.songs.toLocaleString(Qt.locale(), "f", 0) + (card.stats.songs === 1 ? " song" : " songs") + " to play!"
            textFormat: Text.PlainText
            font { family: card.look.font; weight: 600; pixelSize: 17 * card.u }
            color: "white"; style: Text.Raised; styleColor: "#60000000"
        }
        Text {
            visible: card.stats.since > 0
            text: "Plasma has been running for " + card.span(Math.max(0, card.now / 1000 - card.stats.since)) + "."
            textFormat: Text.PlainText
            font { family: card.look.font; weight: 600; pixelSize: 17 * card.u }
            color: "white"; style: Text.Raised; styleColor: "#60000000"
        }
    }
}
