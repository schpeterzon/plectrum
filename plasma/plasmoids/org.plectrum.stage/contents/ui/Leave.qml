import QtQuick
import "shared"

// osu!'s pause screen. A skin brings its own buttons; a small label says what they do here.
// With the skin's buttons they sit where osu! puts them (a quarter, half and three quarters down the screen,
// at the skin's own size), because skins draw their pause-overlay around those places.
Item {
    id: leave
    property var look
    property var link
    property real u: 1
    property real k: 1
    property bool shown: false
    readonly property bool skinned: !!(look.pic("pauseStay") || look.pic("pauseRetry") || look.pic("pauseQuit"))
    signal stay
    signal plain(string what)
    signal confirmed(string what)

    opacity: shown ? 1 : 0
    visible: opacity > 0
    enabled: shown
    Behavior on opacity { NumberAnimation { duration: 260 } }

    MouseArea { anchors.fill: parent; onClicked: leave.stay() }
    Image {
        anchors.fill: parent
        readonly property var art: leave.look.pic("pauseOverlay")
        source: art ? art.src : ""
        fillMode: Image.PreserveAspectCrop
    }
    Item {
        anchors.fill: parent
        Repeater {
            model: [{ text: "continue", tip: "back to the desktop", icon: "play", art: "pauseStay", tone: "#7fb800", run: "" },
                    { text: "restart", tip: "hold to restart the computer", icon: "restart", art: "pauseRetry", tone: "#e09400", run: "requestReboot" },
                    { text: "shut down", tip: "hold to shut down", icon: "power", art: "pauseQuit", tone: "#d92f6d", run: "requestShutdown" }]
            HoldButton {
                required property var modelData
                required property int index
                art: leave.look.pic(modelData.art)
                // with art: the picture's size, but never wider than the screen or taller than its own quarter
                width: art ? Math.min(leave.width, art.w * leave.k) : 640 * leave.u
                height: art ? Math.min(leave.height * 0.2, art.h * leave.k) : 128 * leave.u
                readonly property real middle: leave.skinned ? leave.height * (0.25 + index * 0.25)
                                                             : leave.height / 2 - 50 * leave.u + (index - 1) * 162 * leave.u
                x: (leave.width - width) / 2
                y: middle - height / 2
                text: modelData.text; tip: modelData.tip; icon: modelData.icon; tone: modelData.tone
                number: index
                hold: modelData.run !== ""
                onDone: hold ? leave.confirmed(modelData.run) : leave.stay()
            }
        }
    }
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: (leave.skinned ? 44 : 90) * leave.u }     // lower, under the third of osu!'s places
        spacing: 26 * leave.u
        Repeater {
            model: [["lock", "lock", "lock"], ["sleep", "moon", "suspend"], ["log out", "logout", "requestLogout"]]
            HoldButton {
                required property var modelData
                required property int index
                width: 250 * leave.u; height: 74 * leave.u
                text: modelData[0]; icon: modelData[1]; tone: String(leave.look.c.b3)
                number: index + 3
                hold: index === 2
                tip: hold ? "hold to log out" : ""
                onDone: hold ? leave.confirmed(modelData[2]) : leave.plain(modelData[2])
            }
        }
    }

    component HoldButton: MouseArea {
        id: b
        property string text
        property string tip
        property string icon
        property string tone
        property var art: null
        property int number: 0
        property bool hold: false
        property real charge: 0
        readonly property bool big: height > 100 * leave.u
        signal done
        // they rise in one after another when the screen opens
        property real arrive: 0
        opacity: arrive
        transform: Translate { y: (1 - b.arrive) * 70 * leave.u }
        Connections { target: leave; function onShownChanged() { if (leave.shown) { b.arrive = 0; coming.restart(); } } }
        SequentialAnimation {
            id: coming
            PauseAnimation { duration: 40 + b.number * 55 }
            NumberAnimation { target: b; property: "arrive"; to: 1; duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        z: containsMouse ? 1 : 0        // its label goes over the next button, not under it
        Accessible.name: text
        Accessible.role: Accessible.Button
        scale: pressed ? 0.97 : containsMouse ? 1.06 : 1
        Behavior on scale { NumberAnimation { duration: 500; easing.type: Easing.OutElastic } }
        onEntered: leave.link.sound("hover", number)
        onClicked: if (!hold) { leave.link.sound("select", number); done(); }
        onPressed: if (hold) { charge = 0; wind.start(); }
        onReleased: letGo()
        onExited: letGo()
        onCanceled: letGo()
        function letGo() { if (wind.running) { wind.stop(); charge = 0; leave.link.sound("release"); } }
        Timer {         // hold to confirm
            id: wind
            interval: 85; repeat: true
            onTriggered: {
                b.charge += 0.1;
                leave.link.sound("charge", Math.round(b.charge * 10));
                if (b.charge >= 1) { stop(); leave.link.sound("launch"); b.done(); b.charge = 0; }
            }
        }
        Slant {
            visible: !b.art
            anchors.fill: parent
            radius: 14 * leave.u
            color: b.tone
            Rectangle { width: parent.width * Math.min(1, b.charge); height: parent.height; radius: parent.radius; antialiasing: true; color: "white"; opacity: 0.45; Behavior on width { NumberAnimation { duration: 85 } } }
            Rectangle { anchors.fill: parent; radius: parent.radius; antialiasing: true; color: "white"; opacity: b.containsMouse ? 0.12 : 0 }
        }
        Row {
            visible: !b.art
            anchors.centerIn: parent
            spacing: (b.big ? 22 : 14) * leave.u
            Glyph { anchors.verticalCenter: parent.verticalCenter; width: (b.big ? 44 : 26) * leave.u; name: b.icon }
            Text { text: b.text; font { family: leave.look.font; weight: 700; pixelSize: (b.big ? 42 : 25) * leave.u } color: "white" }
        }
        Image {
            readonly property real fit: b.art ? Math.min(leave.k, leave.width / b.art.w) : 1
            visible: !!b.art
            anchors.centerIn: parent
            width: b.art ? b.art.w * fit : 0; height: b.art ? b.art.h * fit : 0
            source: b.art ? b.art.src : ""
            mipmap: true
        }
        Rectangle { visible: !!b.art; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } width: parent.width * 0.7 * Math.min(1, b.charge); height: 8 * leave.u; radius: height / 2; color: leave.look.c.accent }
        Rectangle {         // under a skin's picture: on a dark pill, so it reads on any skin
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: (b.art ? 6 : 2) * leave.u }
            visible: b.tip !== ""
            width: tipText.width + 28 * leave.u; height: tipText.height + (b.art ? 10 : 0) * leave.u
            radius: height / 2
            color: b.art ? "#cc0d0a14" : "transparent"
            opacity: b.containsMouse || b.art ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Text {
                id: tipText
                anchors.centerIn: parent
                text: b.tip
                font { family: leave.look.font; weight: 600; pixelSize: 20 * leave.u }
                color: "white"; style: b.art ? Text.Normal : Text.Outline; styleColor: "#50000000"
            }
        }
    }
}
