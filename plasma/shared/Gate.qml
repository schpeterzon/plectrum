import QtQuick

// The circle with a lock on it, for the lock screen and the login screen: it makes room when somebody types, every key
// of the password is a hit circle, a wrong password misses them all, and the right one clears them. The screens
// themselves do the asking, and tell this only how many keys there are and what became of them.
Item {
    id: gate
    property var look
    property real u: 1
    property var place: ({ x: width / 2, y: height / 2, size: 500 * u })    // where the circle stands at rest
    property bool h12: false
    property string cover: ""
    property bool dressed: true             // the skin's background; without it, whatever is behind this shows
    property bool here: false               // somebody is typing
    property bool front: true               // this is the screen they look at
    property bool checking: false
    property int count: 0                   // keys of the password so far
    property string name: ""
    property string said: ""                // the line under the circles
    property string invite: ""              // what the circle says at rest
    property string icon: "lock"
    property bool begun: false              // the first picture is the desktop as it was, then it locks
    property bool leaving: false
    property real time: 0
    property real pulse: 0
    property var hits: []
    property real lift: 0                   // up, out of the way of a keyboard on the screen
    readonly property real middle: height / 2 - lift
    readonly property real nameY: middle + 62 * u
    readonly property real nameEnd: title.width / 2

    function miss() {
        hits.forEach((h, i) => { h.wait = i * 30; h.end = "miss"; });
        hits = [];
        wrong.restart();
    }
    function clear() {
        const each = Math.min(45, 320 / Math.max(1, hits.length));
        hits.forEach((h, i) => { h.wait = i * each; h.end = "clear"; });
        hits = [];
        leaving = true;
        right.restart();
    }
    Component.onCompleted: shut.start()

    // the triangles come to rest when nobody is there, as they do on the desktop
    property double movedAt: Date.now()
    property bool moving: true
    function touch() { movedAt = Date.now(); }
    Timer { interval: 1000; repeat: true; running: true; onTriggered: gate.moving = gate.here || Date.now() - gate.movedAt < 15000 }
    FrameAnimation {
        property real speed: 1
        running: gate.moving || speed > 0.01
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            speed += ((gate.moving ? 1 : 0) - speed) * Math.min(1, dt * 1.5);
            gate.time += dt * speed * (1 + gate.pulse * 1.6);
            gate.pulse *= Math.exp(-dt * 6);
        }
    }

    property real give: 1
    function beat() { beating.restart(); }
    SequentialAnimation {
        id: beating
        NumberAnimation { target: gate; property: "give"; to: 0.98; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: gate; property: "give"; to: 1; duration: 900; easing.type: Easing.OutQuint }
    }
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { const d = new Date(); if (d.getMinutes() !== gate.now.getMinutes() || d.getDate() !== gate.now.getDate()) gate.now = d; } }

    // ------------------------------------------------------------------ what you see
    Ground {
        anchors.fill: parent
        visible: gate.dressed
        look: gate.look; unit: gate.u; time: gate.time; pulse: gate.pulse
        cover: gate.cover
    }
    Rectangle {
        anchors.fill: parent
        color: "#0b0814"
        opacity: !gate.begun || gate.leaving ? 0 : gate.here ? 0.62 : 0.3
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
    }
    Rectangle { id: red; anchors.fill: parent; color: "#ff2f4e"; opacity: 0; visible: opacity > 0 }

    Item {
        id: seat
        property real up: gate.here ? 1 : 0             // out of the way of the password
        property real shake: 0
        Behavior on up { NumberAnimation { duration: 600; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }
        x: gate.place.x + (gate.width / 2 - gate.place.x) * up - width / 2 + shake * 39 * gate.u
        y: gate.place.y + (gate.middle - 175 * gate.u - gate.place.y) * up - height / 2
        width: gate.place.size; height: width
        scale: 1 + (330 * gate.u / Math.max(1, width) - 1) * up

        Rectangle {     // locked: a ring closes around the circle and stays
            id: ring
            property real near: 1.9
            anchors.centerIn: parent
            width: parent.width * near; height: width; radius: width / 2
            color: "transparent"
            border { width: 5 * gate.u; color: "white" }
            opacity: 0
        }
        Rectangle {     // KDE is checking: one approach ring after another
            id: asking
            anchors.fill: parent; radius: width / 2
            color: "transparent"
            border { width: 5 * gate.u; color: "white" }
            opacity: 0
            SequentialAnimation {
                running: gate.checking
                loops: Animation.Infinite
                onStopped: asking.opacity = 0
                PauseAnimation { duration: 260 }
                ParallelAnimation {
                    NumberAnimation { target: asking; property: "scale"; from: 1.9; to: 1.09; duration: 640 }
                    NumberAnimation { target: asking; property: "opacity"; from: 0; to: 0.7; duration: 420 }
                }
            }
        }
        Rectangle {     // unlocked, or a hit: it opens
            id: wave
            anchors.fill: parent; radius: width / 2
            color: "transparent"
            border { width: 8 * gate.u; color: "white" }
            opacity: 0
        }
        Circle {
            id: logo
            anchors.centerIn: parent
            width: parent.width
            scale: (1 - 0.035 * gate.pulse) * gate.give
            look: gate.look
            time: gate.time
            label: Qt.formatTime(gate.now, gate.h12 ? "h:mm ap" : "hh:mm").replace(/ ?[ap]\.?m\.?$/i, "")
        }
    }
    Text {      // where the desktop has it
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 60 * gate.u
        text: gate.now.toLocaleDateString(gate.look.words, "dddd d MMMM").toLowerCase()
        font { family: gate.look.font; weight: 700; pixelSize: 25 * gate.u }
        color: "white"
        style: Text.Outline; styleColor: "#28000000"
        opacity: 0.85
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: gate.place.y + gate.place.size / 2 + 54 * gate.u
        spacing: 12 * gate.u
        opacity: gate.begun && !gate.here && !gate.leaving && gate.invite ? 0.9 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        Glyph { width: 24 * gate.u; anchors.verticalCenter: parent.verticalCenter; name: gate.icon }
        Text {
            text: gate.invite
            font { family: gate.look.font; weight: 700; pixelSize: 23 * gate.u }
            color: "white"
        }
    }

    // ------------------------------------------------------------------ the password
    Item {
        id: desk
        anchors.fill: parent
        opacity: gate.here && gate.front ? 1 : 0
        visible: opacity > 0 || gate.leaving
        Behavior on opacity { enabled: !gate.leaving; NumberAnimation { duration: 260 } }
        Text {
            id: title
            anchors.horizontalCenter: parent.horizontalCenter
            y: gate.nameY
            text: gate.name
            textFormat: Text.PlainText
            font { family: gate.look.round; weight: 600; pixelSize: 39 * gate.u }
            color: "white"
            opacity: gate.leaving ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: gate.middle + 316 * gate.u
            width: Math.min(implicitWidth, gate.width * 0.7)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
            textFormat: Text.PlainText
            text: gate.said
            font { family: gate.look.font; weight: 700; pixelSize: 21 * gate.u }
            color: "white"
            opacity: gate.leaving ? 0 : 0.85
        }
        Item {      // the row of circles
            id: row
            x: gate.width / 2; y: gate.middle + 236 * gate.u
            Rectangle {     // where the first one goes
                x: -width / 2; y: -height / 2
                width: 101 * gate.u; height: width; radius: width / 2
                color: "transparent"
                border { width: 4 * gate.u; color: "white" }
                opacity: gate.count === 0 && !gate.leaving ? 0.28 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }
        }
        Text {
            id: combo
            x: 47 * gate.u; y: gate.height - height - 24 * gate.u
            transformOrigin: Item.BottomLeft
            text: gate.count ? gate.count + "x" : ""
            font { family: gate.look.round; weight: 600; pixelSize: 117 * gate.u }
            color: "white"
            style: Text.Outline; styleColor: "#30000000"
            SequentialAnimation {
                id: bump
                NumberAnimation { target: combo; property: "scale"; to: 1.18; duration: 50 }
                NumberAnimation { target: combo; property: "scale"; to: 1; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
            }
        }
        Text {
            id: miss
            anchors.horizontalCenter: parent.horizontalCenter
            y: gate.middle + 108 * gate.u
            text: "miss"
            font { family: gate.look.round; weight: 700; pixelSize: 47 * gate.u }
            color: "#ff4d5e"; style: Text.Outline; styleColor: "#60000000"
            opacity: 0
        }
    }
    Component { id: hitting; Hit {} }
    function lay() {
        const gap = Math.min(131, 1560 / Math.max(1, hits.length)) * u;
        hits.forEach((h, i) => h.to = (i - (hits.length - 1) / 2) * gap);
    }
    function sync() {       // as many circles as there are characters
        const n = Math.min(64, count), last = hits.length ? hits[hits.length - 1].to : 0;
        if (n === hits.length) { if (count > 64) bump.restart(); return; }
        while (hits.length > n) { const h = hits.pop(); h.end = "back"; }
        while (hits.length < n) {
            const h = hitting.createObject(row, { look: gate.look, u: Qt.binding(() => gate.u), no: hits.length, to: last + (hits.length ? 117 * u : 0) });
            h.gone.connect(() => h.destroy());
            hits.push(h);
            bump.restart();
        }
        lay();
    }
    onUChanged: lay()
    onCountChanged: sync()

    SequentialAnimation {       // the desktop, then it locks
        id: shut
        PauseAnimation { duration: 60 }
        ScriptAction { script: gate.begun = true }
        ParallelAnimation {
            NumberAnimation { target: ring; property: "near"; from: 1.9; to: 1.09; duration: 460; easing.type: Easing.OutCubic }
            NumberAnimation { target: ring; property: "opacity"; from: 0; to: 0.55; duration: 300 }
        }
    }
    ParallelAnimation {
        id: wrong
        SequentialAnimation {
            NumberAnimation { target: seat; property: "shake"; to: 1.1; duration: 70; easing.type: Easing.InOutQuad }
            NumberAnimation { target: seat; property: "shake"; to: -0.9; duration: 70; easing.type: Easing.InOutQuad }
            NumberAnimation { target: seat; property: "shake"; to: 0.6; duration: 70; easing.type: Easing.InOutQuad }
            NumberAnimation { target: seat; property: "shake"; to: -0.3; duration: 70; easing.type: Easing.InOutQuad }
            NumberAnimation { target: seat; property: "shake"; to: 0; duration: 70; easing.type: Easing.InOutQuad }
        }
        NumberAnimation { target: red; property: "opacity"; from: 0.28; to: 0; duration: 500; easing.type: Easing.OutCubic }
        SequentialAnimation {
            ParallelAnimation {
                NumberAnimation { target: miss; property: "opacity"; from: 0; to: 1; duration: 80 }
                NumberAnimation { target: miss; property: "scale"; from: 1.5; to: 1; duration: 220; easing.type: Easing.OutCubic }
            }
            PauseAnimation { duration: 350 }
            NumberAnimation { target: miss; property: "opacity"; to: 0; duration: 300 }
        }
    }
    ParallelAnimation {
        id: right
        NumberAnimation { target: wave; property: "scale"; from: 1; to: 1.8; duration: 600; easing.type: Easing.OutCubic }
        NumberAnimation { target: wave; property: "opacity"; from: 0.9; to: 0; duration: 600; easing.type: Easing.OutQuad }
        NumberAnimation { target: ring; property: "opacity"; to: 0; duration: 160 }
    }
}
