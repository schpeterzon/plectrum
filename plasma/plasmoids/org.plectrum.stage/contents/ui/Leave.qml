import QtQuick
import "shared"

// osu!'s pause screen. A skin brings its own buttons; a small label says what they do here.
Item {
    id: leave
    property var look
    property var link
    property real u: 1
    property real k: 1
    property bool shown: false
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
    Column {
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -50 * leave.u }
        spacing: 34 * leave.u
        Repeater {
            model: [{ text: "continue", tip: "back to the desktop", icon: "play", art: "pauseStay", tone: "#7fb800", run: "" },
                    { text: "restart", tip: "hold to restart the computer", icon: "restart", art: "pauseRetry", tone: "#e09400", run: "requestReboot" },
                    { text: "shut down", tip: "hold to shut down", icon: "power", art: "pauseQuit", tone: "#d92f6d", run: "requestShutdown" }]
            HoldButton {
                required property var modelData
                required property int index
                width: 640 * leave.u; height: 128 * leave.u
                art: leave.look.pic(modelData.art)
                text: modelData.text; tip: modelData.tip; icon: modelData.icon; tone: modelData.tone
                number: index
                hold: modelData.run !== ""
                onDone: hold ? leave.confirmed(modelData.run) : leave.stay()
            }
        }
    }
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 90 * leave.u }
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
            readonly property real fit: b.art ? Math.min(leave.k, b.width * 1.2 / b.art.w, b.height * 1.35 / b.art.h) : 1
            visible: !!b.art
            anchors.centerIn: parent
            width: b.art ? b.art.w * fit : 0; height: b.art ? b.art.h * fit : 0
            source: b.art ? b.art.src : ""
            mipmap: true
        }
        Rectangle { visible: !!b.art; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } width: parent.width * 0.7 * Math.min(1, b.charge); height: 8 * leave.u; radius: height / 2; color: leave.look.c.accent }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 2 * leave.u }
            text: b.tip
            opacity: b.containsMouse || b.art ? 0.9 : 0
            font { family: leave.look.font; weight: 600; pixelSize: 20 * leave.u }
            color: "white"; style: Text.Outline; styleColor: "#50000000"
        }
    }
}
