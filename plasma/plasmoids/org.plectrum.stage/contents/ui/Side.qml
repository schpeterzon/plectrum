import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "shared"

/*
 * A screen other than the main one. The main menu stays on the main screen; this one shows one thing, picked by
 * right-clicking it: osu!'s song select, a leaderboard of the apps you use, the visualiser, the day's results, a big
 * clock, the song playing, or just the triangles. "Customise this screen…" picks the visualiser's style and a skin for
 * this screen alone; "Move things on this screen" lets you drag what is on it.
 * The triangles carry on from the screens next to it and move with the main screen's, and the song can be dragged
 * here from the main screen to show it big.
 */
Item {
    id: side

    property rect usable: Qt.rect(0, 0, width, height)
    property bool asleep: false
    property bool ownWallpaper: false
    property string role: "songs"           // songs, board, visualiser, calm, results, clock, playing
    property var conf: ({})                 // this screen's settings (the plasmoid's configuration)
    property var roles: []
    property bool hour12: false
    property bool editing: false            // moving things around
    property bool customising: false        // the panel on the right is out
    readonly property var layout: { try { return JSON.parse(conf.layout || "{}") || {}; } catch (e) { return {}; } }
    function place(name, x, y) {
        const l = Object.assign({}, layout);
        l[name] = [(x - usable.x) / Math.max(1, usable.width), (y - usable.y) / Math.max(1, usable.height)];
        conf.layout = JSON.stringify(l);
    }
    function customise() { customising = true; editing = false; link.sound("open"); }
    function arrange() { editing = true; customising = false; link.sound("open"); }
    // the visualiser, as this screen has it
    readonly property string vstyle: conf.vis || "bars"
    readonly property real power: ({ calm: 0.6, normal: 1, wild: 1.6 })[conf.visStrength] || 1
    readonly property var colours: {
        const a = String(look.c.accent);
        if (conf.visColour === "accent") return [a, Qt.lighter(a, 1.35).toString(), look.deepen(a, 0.62).toString(), "#ffffff"];
        if (conf.visColour === "picture" && np && np.pal && np.pal.length) return np.pal;
        return look.c.combo;
    }
    // a skin for this screen alone (its pictures and colours; band/skin.py builds it)
    property var screenLook: null
    readonly property string screenSkin: conf.screenSkin || ""
    onScreenSkinChanged: { screenLook = null; if (screenSkin) link.send({ c: "screenlook", id: screenSkin }); }
    property string screenName: ""
    property int screenIndex: 1
    property point origin: Qt.point(0, 0)
    property size desktop: Qt.size(width, height)
    property point desk: Qt.point(0, 0)
    property size desks: Qt.size(1, 1)
    Travel { id: travel; on: link.config.glide !== false; desk: side.desk; desks: side.desks }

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
    readonly property var lookNow: look
    readonly property var linkNow: link
    readonly property QtObject ui: QtObject { readonly property var look: side.lookNow; readonly property var link: side.linkNow; readonly property real u: side.u }    // for the shared buttons
    property point lean: Qt.point(0, 0)
    property point leanTo: Qt.point(0, 0)

    onViewChanged: ask()
    function ask() {
        if (view === "songs") link.send({ c: "lib" });
        else if (view === "board") link.send({ c: "board" });
    }

    // the skin of this screen: its own or the desktop's. A new one spreads from the middle (Wash.qml)
    readonly property var wanted: side.screenSkin && side.screenLook ? side.screenLook : link.look
    property var worn: null
    property Item wash: null
    onWantedChanged: {
        const l = wanted, mid = Qt.point(width / 2, height / 2);
        if (!worn || !l || !wash || asleep || !visible || link.config.wave === false) worn = l;
        else wash.start(() => { side.worn = l; wash.tint = look.c.accent; }, mid, mid, null);
    }
    Look { id: look; skin: side.worn }
    // what this screen shows and how, for the desktop's settings, which can change it from the main screen
    readonly property var report: ({
        no: side.screenIndex, name: side.screenName, role: side.role,
        conf: { vis: conf.vis, visCount: conf.visCount, visHeight: conf.visHeight, visMirror: conf.visMirror, visColour: conf.visColour,
                visStrength: conf.visStrength, visDim: conf.visDim, visBlur: conf.visBlur, maniaKeys: conf.maniaKeys,
                screenSkin: conf.screenSkin, layout: conf.layout }
    })
    onReportChanged: if (link.online) link.send(Object.assign({ c: "screen" }, report))
    Link {
        id: link
        frames: !side.asleep && side.visible && ["calm", "board", "results"].indexOf(side.view) < 0
        onFrame: f => {
            const b = f.q ? -1 : f.b / 1000;
            if (b >= 0 && side.beat >= 0 && b < side.beat - 0.5) side.onBeat(f);
            side.beat = b;
            side.kiai = !!f.k;
            if (f.q) return;
            if (f.m && (side.view === "visualiser" || side.view === "playing")) bars.feed(f.m);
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
            else if (m.t === "screenlook" && m.id === side.screenSkin) side.screenLook = m.look;
            else if (m.t === "screenset" && m.no === side.screenIndex) side.conf[m.k] = m.v;
            else if (m.t === "dim") {
                if (m.on && m.screen !== side.screenName) side.dimmedBy = m.screen || "?";
                else if (!m.on && (m.screen || "?") === side.dimmedBy) side.dimmedBy = "";
            }
        }
        onOnlineChanged: if (online) {
            if (side.screenIndex > 0) send({ c: "panel", screen: side.screenIndex, name: side.screenName });
            side.ask();
            if (side.screenSkin) send({ c: "screenlook", id: side.screenSkin });
            send(Object.assign({ c: "screen" }, side.report));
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
        if (view === "visualiser") { visuals.beat(f, n, length, amp); disc.thump(amp, length); }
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
            if (!bars.still) { bars.step(dt); if (side.view === "visualiser") visuals.frame(); }
        }
        function wake() { if (speed < 0.02) speed = 0.02; }
    }

    // ------------------------------------------------------------------ backdrop
    Item {
        anchors.fill: parent
        visible: !side.ownWallpaper
        layer.enabled: side.view === "visualiser" && (side.conf.visBlur || 0) > 0.01
        layer.effect: MultiEffect { blurEnabled: true; blur: side.conf.visBlur || 0; blurMax: 64; autoPaddingEnabled: false }
        Field { anchors.fill: parent; visible: !photo.ready && beatmap.cover < 1; look: look; unit: side.u; time: side.time; pulse: side.pulse; origin: Qt.point(side.origin.x + travel.x * 134, side.origin.y + travel.y * 134) }
        Image {
            id: photo
            readonly property bool ready: status === Image.Ready && String(source) !== ""
            readonly property real zoom: travel.many ? 0.05 : 0.02
            x: (parent.width - width) / 2 + side.lean.x * parent.width * 0.01 - travel.acrossX * parent.width * 0.015
            y: (parent.height - height) / 2 + side.lean.y * parent.height * 0.01 - travel.acrossY * parent.height * 0.015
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
                  : (side.view === "visualiser" || side.view === "playing") && side.np && side.np.wide ? side.np.art : ""
            duration: 1200
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "#0d0a14"
        opacity: ({ songs: 0.62, board: 0.55, visualiser: side.conf.visDim ?? 0.35, calm: photo.ready || side.ownWallpaper ? 0.12 : 0,
                    results: 0.6, clock: 0.4, playing: 0.55 })[side.view] || 0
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

        Block {
            id: card
            name: "card"; label: "player card"; host: side
            width: cardInside.width; height: cardInside.height
            defX: side.usable.x + 70 * side.u; defY: side.usable.y + 70 * side.u
            Card {
                id: cardInside
                look: look; link: link; u: side.u * 1.35
                shown: board.shown
                onOpen: link.send({ c: "run", what: "users" })
            }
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
        readonly property bool round: side.vstyle === "ring"
        readonly property bool doubled: !round && !!side.conf.visMirror
        anchors.fill: parent
        line: round ? 0 : 1
        count: round ? 200 : side.conf.visCount || 200
        mirror: doubled ? 1 : 0
        centre: round ? Qt.point(disc.x + disc.width / 2, disc.y + disc.height / 2)
              : Qt.point(side.usable.x + side.usable.width / 2, doubled ? side.usable.y + side.usable.height / 2 : side.usable.y + side.usable.height - 24 * side.u)
        radius: round ? disc.width / 2 * disc.give * 0.97 : side.usable.width * 0.47
        reach: round ? disc.width * 0.5 * Math.sqrt(side.power) : side.usable.height * (side.conf.visHeight || 0.42) * (doubled ? 0.5 : 1) * Math.sqrt(side.power)
        cap: Math.max(2, 5 * side.u)
        colours: side.colours
        strength: (round ? 0.4 : 0.5) * Math.min(1.5, side.power)
        visible: side.view === "visualiser" && (side.vstyle === "bars" || round) && !still
    }
    Item {          // the ring style: the song's picture in a circle, with the bars around it
        id: disc
        property real give: 1
        function thump(amp, length) { giveIn.to = 1 - 0.03 * amp * side.power; giveOut.duration = length * 2; giving.restart(); }
        SequentialAnimation {
            id: giving
            NumberAnimation { id: giveIn; target: disc; property: "give"; duration: 60; easing.type: Easing.OutQuad }
            NumberAnimation { id: giveOut; target: disc; property: "give"; to: 1; easing.type: Easing.OutQuint }
        }
        readonly property real d: Math.min(side.usable.width, side.usable.height) * 0.36
        width: d; height: d
        x: side.usable.x + (side.usable.width - d) / 2; y: side.usable.y + (side.usable.height - d) / 2
        visible: side.view === "visualiser" && side.vstyle === "ring"
        scale: give * (1 + side.pulse * 0.02)
        Image { id: discArt; anchors.fill: parent; source: side.np && side.np.art ? side.np.art : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: false; sourceSize: Qt.size(width, height) }
        Rounded { anchors.fill: parent; source: discArt; radius: width / 2; visible: discArt.status === Image.Ready }
        Rectangle {
            anchors.fill: parent; radius: width / 2
            visible: discArt.status !== Image.Ready
            color: look.c.b5
            Glyph { anchors.centerIn: parent; width: parent.width * 0.3; name: "disc"; ink: String(look.c.accent) }
        }
        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border { width: 8 * side.u; color: "white" } opacity: 0.9 }
    }
    Visuals {
        id: visuals
        anchors.fill: parent
        visible: side.view === "visualiser" && ["wave", "fountain", "mania", "judge"].indexOf(side.vstyle) >= 0
        look: look; u: side.u; usable: side.usable
        style: side.vstyle
        colours: side.colours
        power: side.power
        keys: side.conf.maniaKeys === 7 ? 7 : 4
        playing: side.playing
        kiai: side.kiai
        levels: bars.now
        song: side.np ? (side.np.title || "") + "\n" + (side.np.artist || "") : ""
    }
    Block {
        id: song
        name: "song"; label: "song"; host: side
        readonly property bool shown: side.view === "visualiser" && (!!side.np || side.editing)     // while moving things, even with no song
        defX: side.usable.x + 80 * side.u; defY: side.usable.y + 80 * side.u
        width: Math.min(side.usable.width - 160 * side.u, Math.max(songName.implicitWidth, songBy.implicitWidth) + 130 * side.u)
        height: 170 * side.u
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
        Glyph { y: 22 * side.u; width: 64 * side.u; name: side.playing ? "music" : "pause"; ink: String(look.c.accent) }
        Column {
            x: 110 * side.u; width: parent.width - x
            Text { id: songName; width: parent.width; text: side.np ? side.np.title : side.editing ? "Song title" : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 700; pixelSize: 72 * side.u } color: "white"; style: Text.Raised; styleColor: "#70000000" }
            Text { id: songBy; width: parent.width; text: side.np ? side.np.artist || side.np.player || "" : side.editing ? "Artist" : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 600; pixelSize: 40 * side.u } color: look.c.dim; style: Text.Raised; styleColor: "#70000000" }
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
            text: "back to " + ({ songs: "the song list", board: "the leaderboard", calm: "calm", results: "the results", clock: "the clock", playing: "now playing" })[side.role]
            font { family: look.font; weight: 700; pixelSize: 22 * side.u }
            color: "white"
        }
    }

    // ------------------------------------------------------------------ results, a big clock, the song playing
    Results { anchors.fill: parent; look: look; link: link; host: side; u: side.u; usable: side.usable; shown: side.view === "results" }
    BigClock { anchors.fill: parent; look: look; host: side; u: side.u; usable: side.usable; shown: side.view === "clock"; hour12: side.hour12; pulse: side.pulse }
    Playing { anchors.fill: parent; look: look; link: link; host: side; u: side.u; usable: side.usable; shown: side.view === "playing"; pulse: side.pulse; bpm: side.bpm; kiai: side.kiai }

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
    // ------------------------------------------------------------------ customising this screen
    Item {          // moving things: a bar at the bottom to finish (the song block starts at the top)
        anchors.horizontalCenter: parent.horizontalCenter
        y: side.editing ? side.usable.y + side.usable.height - height - 40 * side.u : side.height + 20
        Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } }
        width: editRow.implicitWidth + 60 * side.u; height: 80 * side.u
        Slant { anchors.fill: parent; radius: 14 * side.u; color: look.c.accent }
        Slant { x: 8 * side.u; width: parent.width - x; height: parent.height; radius: 14 * side.u; color: look.c.b5 }
        Row {
            id: editRow
            anchors.centerIn: parent
            spacing: 14 * side.u
            Glyph { anchors.verticalCenter: parent.verticalCenter; width: 26 * side.u; name: "move"; ink: String(look.c.accent) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Drag things where you want them"; font { family: look.font; weight: 700; pixelSize: 24 * side.u } color: "white" }
            Pill { anchors.verticalCenter: parent.verticalCenter; ui: side.ui; icon: "undo"; text: "Put back"; tone: 1; onClicked: side.conf.layout = "{}" }
            Pill { anchors.verticalCenter: parent.verticalCenter; ui: side.ui; icon: "check"; text: "Done"; strong: true; onClicked: side.editing = false }
        }
    }
    MouseArea {     // a click beside the panel closes it
        anchors.fill: parent
        visible: side.customising
        onClicked: side.customising = false
    }
    ScreenPanel {
        x: side.customising ? side.usable.x + side.usable.width - width : side.width + 30
        y: side.usable.y; height: side.usable.height
        look: look; link: link; conf: side.conf; u: side.u
        shown: side.customising
        roles: side.roles.map(r => [r[0], r[1]])
        role: side.role
        onClose: { side.customising = false; link.sound("back"); }
        onMove: side.arrange()
    }
    Rectangle {         // a menu is up on another screen
        anchors.fill: parent
        color: "#0d0a14"
        opacity: side.dimmedBy ? 0.6 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
}
