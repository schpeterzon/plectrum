import QtQuick
import org.kde.kirigami as Kirigami
import "shared"

/*
 * A screen other than the main one. The main menu stays on the main screen; this one shows one thing, picked by
 * right-clicking it: osu!'s song select, a leaderboard of the apps you use, the visualiser, or just the triangles.
 * The triangles carry on from the screens next to it and move with the main screen's, and the song can be dragged
 * here from the main screen to show it big.
 */
Item {
    id: side

    property rect usable: Qt.rect(0, 0, width, height)
    property bool asleep: false
    property bool ownWallpaper: false
    property string role: "songs"           // songs, board, visualiser, calm
    property string screenName: ""
    property int screenIndex: 1
    property point origin: Qt.point(0, 0)
    property size desktop: Qt.size(width, height)

    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property var np: link.np
    readonly property bool playing: !!np && np.playing
    property bool spotlight: false          // the song was dragged here: it shows, whatever the role
    readonly property string view: spotlight ? "visualiser" : role
    property real pulse: 0
    property real beat: -1
    property int beatNo: 0
    property bool kiai: false
    property real kiaiAmount: kiai && playing ? 1 : 0
    Behavior on kiaiAmount { NumberAnimation { duration: 600 } }
    property real time: 0
    property real bpm: 0
    property string dimmedBy: ""
    property double movedAt: 0
    property point lean: Qt.point(0, 0)
    property point leanTo: Qt.point(0, 0)

    onViewChanged: ask()
    function ask() {
        if (view === "songs") link.send({ c: "lib" });
        else if (view === "board") link.send({ c: "board" });
    }

    Look { id: look; skin: link.look }
    Link {
        id: link
        frames: !side.asleep && side.visible && side.view !== "calm"
        onFrame: f => {
            const b = f.q ? -1 : f.b / 1000;
            if (b >= 0 && side.beat >= 0 && b < side.beat - 0.5) side.onBeat(f);
            side.beat = b;
            side.kiai = !!f.k;
            if (f.q) return;
            if (f.m && side.view === "visualiser") bars.feed(f.m);
            side.pulse = Math.max(side.pulse, f.p / 100);
            side.bpm = f.s;
        }
        onMessage: m => {
            if (m.t === "lib") songs.fill(m);
            else if (m.t === "art") songs.got(m);
            else if (m.t === "next") upNext.list = m.list || [];
            else if (m.t === "board") { board.rows = m.rows || []; board.total = m.total || 0; }
            else if (m.t === "clock" && m.from !== side.screenName) sync.take(m.v);
            else if (m.t === "song") side.spotlight = m.screen === side.screenName;
            else if (m.t === "dim") {
                if (m.on && m.screen !== side.screenName) side.dimmedBy = m.screen || "?";
                else if (!m.on && (m.screen || "?") === side.dimmedBy) side.dimmedBy = "";
            }
        }
        onOnlineChanged: if (online) {
            if (side.screenIndex > 0) send({ c: "panel", screen: side.screenIndex, name: side.screenName });
            side.ask();
        }
    }
    function onBeat(f) {
        if (!playing) return;
        const meter = f.a || 4, n = f.n !== undefined ? f.n : (beatNo + 1) % meter;
        const length = f.l || (f.s > 0 ? 60000 / f.s : 500), amp = Math.max(0.7, Math.min(1, f.e / 50));
        beatNo = n;
        if (view === "songs") return;
        if (kiai ? n % 2 === 0 : n === 0) edges.flash(0, amp, length);
        if (kiai ? n % 2 === 1 : n === 0) edges.flash(1, amp, length);
        if (kiai && view === "visualiser") shine.go(amp, length);
    }

    // ------------------------------------------------------------------ time, kept with the main screen's
    QtObject {
        id: sync
        property bool live: false           // the main screen's clock is coming in
        property double at: 0
        property real v: 0
        property real rate: 0
        function take(t) {
            const now = Date.now();
            if (live && now - at < 3000 && now > at) rate = Math.max(0, Math.min(6, (t - v) / ((now - at) / 1000)));
            else rate = 1;
            at = now; v = t; live = true;
            if (Math.abs(t - side.time) > 4) side.time = t;          // far off (this screen just started): jump there
            stale.restart();
        }
    }
    Timer { id: stale; interval: 2500; onTriggered: sync.live = false }
    FrameAnimation {
        id: motor
        property real speed: 0
        running: side.visible && !side.asleep && (sync.live || side.playing || speed > 0.01 || !bars.still || side.pulse > 0.01)
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            if (sync.live) {        // where the main screen's clock is now, easing towards it
                const there = sync.v + sync.rate * (Date.now() - sync.at) / 1000;
                side.time += dt * sync.rate + (there - side.time) * Math.min(1, dt * 2);
                speed = sync.rate > 0.05 ? 1 : 0;
            } else {
                const awake = side.playing || Date.now() - side.movedAt < 12000;
                speed += ((awake ? 1 : 0) - speed) * Math.min(1, dt * 1.5);
                side.time += dt * speed * (1 + side.pulse * 1.6) * (1 + side.kiaiAmount * 0.8);
            }
            side.pulse *= Math.exp(-dt * 6);
            const f = 1 - Math.exp(-dt * 7);
            if (Math.abs(side.lean.x - side.leanTo.x) + Math.abs(side.lean.y - side.leanTo.y) > 0.0005)
                side.lean = Qt.point(side.lean.x + (side.leanTo.x - side.lean.x) * f, side.lean.y + (side.leanTo.y - side.lean.y) * f);
            if (!bars.still) bars.step(dt);
        }
        function wake() { if (speed < 0.02) speed = 0.02; }
    }

    // ------------------------------------------------------------------ backdrop
    Item {
        anchors.fill: parent
        visible: !side.ownWallpaper
        Field { anchors.fill: parent; visible: !photo.ready && beatmap.cover < 1; look: look; unit: side.u; time: side.time; pulse: side.pulse; origin: side.origin }
        Image {
            id: photo
            readonly property bool ready: status === Image.Ready && String(source) !== ""
            readonly property real zoom: 0.02
            x: -width * zoom / 2 + side.lean.x * width * zoom / 2; y: -height * zoom / 2 + side.lean.y * height * zoom / 2
            width: parent.width * (1 + zoom); height: parent.height * (1 + zoom)
            source: look.pic("background") ? look.pic("background").src : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            visible: beatmap.cover < 1
        }
        Backdrop {      // an osu! song's background: the one picked in the list, else the one playing
            id: beatmap
            x: photo.x; y: photo.y; width: photo.width; height: photo.height
            source: side.view === "songs" ? (songs.info && songs.info.wide ? songs.info.art : "")
                  : side.view === "visualiser" && side.np && side.np.wide ? side.np.art : ""
            duration: 1200
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "#0d0a14"
        opacity: ({ songs: 0.62, board: 0.55, visualiser: beatmap.ready ? 0.35 : photo.ready || side.ownWallpaper ? 0.15 : 0, calm: photo.ready || side.ownWallpaper ? 0.12 : 0 })[side.view] || 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }
    Rectangle {     // kiai: the screen flashes on the beat
        id: shine
        function go(amp, length) { flashing.from = 0.12 * amp; flashing.duration = length; flashing.restart(); }
        anchors.fill: parent
        color: "white"
        opacity: 0
        visible: opacity > 0.003
        NumberAnimation { id: flashing; target: shine; property: "opacity"; to: 0; easing.type: Easing.OutQuad }
    }
    Edges {
        id: edges
        anchors.fill: parent
        look: look; u: side.u; kiai: side.kiai
        loose: side.playing && side.beat < 0 && side.view === "visualiser" ? Math.min(0.5, side.pulse * side.pulse * 0.5) : 0
        leftOuter: side.origin.x < 1
        rightOuter: side.origin.x + side.width > side.desktop.width - 1
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: m => {
            side.movedAt = Date.now();
            side.leanTo = Qt.point(1 - 2 * m.x / width, 1 - 2 * m.y / height);
            motor.wake();
        }
        onClicked: side.forceActiveFocus()
    }

    // ------------------------------------------------------------------ song select
    Songs {
        id: songs
        x: side.usable.x; y: side.usable.y; width: side.usable.width; height: side.usable.height
        look: look; link: link
        np: side.np; playing: side.playing; bpm: side.bpm
        closable: false
        shown: side.view === "songs"
    }
    Item {          // what Plectrum's own player plays next, under the details
        id: upNext
        property var list: []
        readonly property real u: songs.u
        x: side.usable.x - 90 * u
        y: side.usable.y + side.usable.height - 96 * u - height
        width: 868 * u; height: (58 + Math.min(3, list.length) * 42) * u
        visible: songs.visible && list.length > 0
        opacity: songs.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        Slant { anchors.fill: parent; radius: 20 * upNext.u; color: look.c.b5; opacity: 0.94 }
        Text {
            x: 150 * upNext.u; y: 14 * upNext.u
            text: "up next"
            font { family: look.font; weight: 700; pixelSize: 21 * upNext.u; capitalization: Font.AllUppercase; letterSpacing: 2 * upNext.u }
            color: look.c.accent
        }
        Column {
            x: 150 * upNext.u; y: 48 * upNext.u
            width: parent.width - x - 60 * upNext.u
            Repeater {
                model: upNext.list.slice(0, 3)
                MouseArea {
                    id: next
                    required property var modelData
                    required property int index
                    width: parent.width; height: 42 * upNext.u
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: link.sound("hover", index)
                    onClicked: {
                        const at = songs.rows.findIndex(r => r.j === undefined && r.t === modelData[0] && r.a === modelData[1]);
                        if (at >= 0) { link.send({ c: "track", i: songs.rows[at].i }); link.sound("launch"); }
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 14 * upNext.u
                        Text { width: 26 * upNext.u; text: String(next.index + 1); font { family: look.font; weight: 700; pixelSize: 22 * upNext.u } color: look.c.dim }
                        Text {
                            width: next.width - 140 * upNext.u
                            text: next.modelData[0] + (next.modelData[1] ? "  ·  " + next.modelData[1] : "")
                            elide: Text.ElideRight; textFormat: Text.PlainText
                            font { family: look.font; weight: 600; pixelSize: 22 * upNext.u }
                            color: next.containsMouse ? look.c.accent : "white"
                        }
                        Text {
                            text: next.modelData[2] ? Math.floor(next.modelData[2] / 60) + ":" + String(Math.round(next.modelData[2]) % 60).padStart(2, "0") : ""
                            font { family: look.font; weight: 600; pixelSize: 20 * upNext.u }
                            color: look.c.dim
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ the leaderboard
    Item {
        id: board
        property var rows: []
        property int total: 0
        readonly property bool shown: side.view === "board"
        anchors.fill: parent
        visible: opacity > 0
        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 350 } }
        function hm(s) { const m = Math.round(s / 60), h = Math.floor(m / 60); return h ? h + "h " + String(m % 60).padStart(2, "0") + "m" : m + "m"; }
        readonly property var tones: ({ SS: "#ffe066", S: "#ffc23d", A: "#8bd93a", B: "#4fb3ff", C: "#c46bff", D: "#ff5a5a" })

        Card {
            id: card
            x: side.usable.x + 70 * side.u; y: side.usable.y + 70 * side.u
            look: look; link: link; u: side.u * 1.35
            shown: board.shown
            onOpen: link.send({ c: "run", what: "users" })
        }
        Column {
            x: card.x + 8 * side.u; y: card.y + card.height + 40 * side.u
            spacing: 4 * side.u
            Text { text: "in front today"; font { family: look.font; weight: 700; pixelSize: 22 * side.u; capitalization: Font.AllUppercase; letterSpacing: 2 * side.u } color: look.c.accent }
            Text { text: board.hm(board.total); font { family: look.round; weight: 600; pixelSize: 84 * side.u } color: "white"; style: Text.Raised; styleColor: "#60000000" }
            Text {
                width: 560 * side.u
                text: "Counted from the app in front, on this computer only."
                wrapMode: Text.WordWrap
                font { family: look.font; weight: 600; pixelSize: 19 * side.u }
                color: look.c.dim
            }
        }

        Item {
            id: table
            x: side.usable.x + Math.max(card.width + 140 * side.u, side.usable.width * 0.4)
            y: side.usable.y + 60 * side.u
            width: side.usable.x + side.usable.width - x - 60 * side.u
            height: side.usable.height - 120 * side.u
            Text {
                id: heading
                text: "Leaderboard"
                font { family: look.font; weight: 700; pixelSize: 44 * side.u }
                color: "white"
            }
            Text {
                anchors { left: heading.right; leftMargin: 18 * side.u; baseline: heading.baseline }
                text: "today, by time in front"
                font { family: look.font; weight: 600; pixelSize: 22 * side.u }
                color: look.c.dim
            }
            Text {
                y: heading.height + 40 * side.u
                width: parent.width
                visible: board.rows.length === 0
                text: "Nothing here yet. The apps you use show up here, with the time each one spends in front."
                wrapMode: Text.WordWrap
                font { family: look.font; weight: 600; pixelSize: 24 * side.u }
                color: look.c.dim
            }
            Column {
                y: heading.height + 26 * side.u
                width: parent.width
                spacing: 10 * side.u
                Repeater {
                    model: board.rows
                    MouseArea {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property color tone: board.tones[modelData.grade] || "white"
                        width: parent.width; height: 92 * side.u
                        hoverEnabled: true
                        cursorShape: modelData.id ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onEntered: link.sound("hover", index % 4)
                        onClicked: if (modelData.id) link.send({ c: "open", app: modelData.id })
                        scale: pressed ? 0.98 : 1
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                        // they come in one after another, as osu!'s scores do
                        opacity: board.shown ? 1 : 0
                        transform: Translate { x: board.shown ? 0 : 120 * side.u; Behavior on x { NumberAnimation { duration: 500 + row.index * 60; easing.type: Easing.OutExpo } } }
                        Slant {
                            anchors.fill: parent
                            radius: 14 * side.u
                            color: row.containsMouse ? look.c.b3 : row.index === 0 ? look.deepen(look.c.accent, 0.24) : look.c.b5
                            opacity: 0.94
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                        Text {
                            x: 30 * side.u; anchors.verticalCenter: parent.verticalCenter
                            width: 50 * side.u
                            text: "#" + (row.index + 1)
                            font { family: look.font; weight: 700; pixelSize: 24 * side.u }
                            color: look.c.dim
                        }
                        Text {
                            id: grade
                            x: 92 * side.u; anchors.verticalCenter: parent.verticalCenter
                            width: 80 * side.u
                            horizontalAlignment: Text.AlignHCenter
                            text: row.modelData.grade
                            font { family: look.round; weight: 700; pixelSize: 50 * side.u; italic: true }
                            color: row.tone
                            style: Text.Outline; styleColor: Qt.darker(row.tone, 2.4)
                        }
                        Kirigami.Icon {
                            id: icon
                            x: 186 * side.u; anchors.verticalCenter: parent.verticalCenter
                            width: 58 * side.u; height: width
                            source: row.modelData.icon || "application-x-executable"
                        }
                        Column {
                            x: icon.x + icon.width + 20 * side.u
                            width: score.x - x - 20 * side.u
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2 * side.u
                            Text { width: parent.width; text: row.modelData.name; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 700; pixelSize: 28 * side.u } color: "white" }
                            Text {
                                width: parent.width
                                text: (row.modelData.streak > 1 ? row.modelData.streak + "x combo  ·  " : "") + row.modelData.share.toFixed(2) + "%"
                                elide: Text.ElideRight
                                font { family: look.font; weight: 600; pixelSize: 20 * side.u }
                                color: look.c.dim
                            }
                        }
                        Column {
                            id: score
                            anchors { right: parent.right; rightMargin: 34 * side.u; verticalCenter: parent.verticalCenter }
                            Text { anchors.right: parent.right; text: board.hm(row.modelData.today); font { family: look.round; weight: 600; pixelSize: 36 * side.u } color: "white" }
                            Text { anchors.right: parent.right; text: board.hm(row.modelData.week) + " this week"; font { family: look.font; weight: 600; pixelSize: 18 * side.u } color: look.c.dim }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ the visualiser
    Bars {
        id: bars
        anchors.fill: parent
        line: 1
        centre: Qt.point(side.usable.x + side.usable.width / 2, side.usable.y + side.usable.height - 24 * side.u)
        radius: side.usable.width * 0.47
        reach: side.usable.height * 0.42
        cap: Math.max(2, 5 * side.u)
        colours: look.c.combo
        strength: 0.5
        visible: side.view === "visualiser" && !still
    }
    Item {
        id: song
        readonly property bool shown: side.view === "visualiser" && !!side.np
        x: side.usable.x + 80 * side.u; y: side.usable.y + 80 * side.u
        width: Math.min(side.usable.width - 160 * side.u, Math.max(name.implicitWidth, by.implicitWidth) + 130 * side.u)
        height: 170 * side.u
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
        Glyph { y: 22 * side.u; width: 64 * side.u; name: side.playing ? "music" : "pause"; ink: String(look.c.accent) }
        Column {
            x: 110 * side.u; width: parent.width - x
            Text { id: name; width: parent.width; text: side.np ? side.np.title : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 700; pixelSize: 72 * side.u } color: "white"; style: Text.Raised; styleColor: "#70000000" }
            Text { id: by; width: parent.width; text: side.np ? side.np.artist || side.np.player || "" : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 600; pixelSize: 40 * side.u } color: look.c.dim; style: Text.Raised; styleColor: "#70000000" }
        }
    }
    Text {
        anchors.centerIn: parent
        visible: side.view === "visualiser" && !side.np
        text: "Play a song and it shows here."
        font { family: look.font; weight: 700; pixelSize: 30 * side.u }
        color: "white"; opacity: 0.55
        style: Text.Outline; styleColor: "#28000000"
    }
    MouseArea {         // dragged here: a way back to what this screen shows
        visible: side.spotlight && side.role !== "visualiser"
        anchors { right: parent.right; top: parent.top; rightMargin: side.width - side.usable.x - side.usable.width + 50 * side.u; topMargin: side.usable.y + 50 * side.u }
        width: back.implicitWidth + 60 * side.u; height: 54 * side.u
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { side.spotlight = false; link.sound("back"); }
        Rectangle { anchors.fill: parent; radius: height / 2; color: parent.containsMouse ? look.c.accent : look.c.b5; opacity: 0.94 }
        Text {
            id: back
            anchors.centerIn: parent
            text: "back to " + ({ songs: "the song list", board: "the leaderboard", calm: "calm" })[side.role]
            font { family: look.font; weight: 700; pixelSize: 22 * side.u }
            color: "white"
        }
    }

    // ------------------------------------------------------------------ the song, dragged here from the main screen
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["application/x-plectrum-song"]
        onEntered: d => d.accept(Qt.CopyAction)
        onDropped: d => { d.accept(Qt.CopyAction); side.spotlight = true; link.send({ c: "song", screen: side.screenName }); link.sound("select"); }
    }
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border { width: 6 * side.u; color: look.c.accent }
        opacity: drop.containsDrag ? 0.9 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }
    Rectangle {         // a menu is up on another screen
        anchors.fill: parent
        color: "#0d0a14"
        opacity: side.dimmedBy ? 0.6 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
}
