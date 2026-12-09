import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.sessions as Sessions
import "shared"

Item {
    id: stage

    property rect usable: Qt.rect(0, 0, width, height)
    property bool asleep: false
    property string finish: "sunburst"
    property bool coverColours: true
    property bool ownWallpaper: false
    property bool hoverStrum: true
    property bool hour12: false

    property string mode: "home"            // home, menu, leave, songs
    property string songsFrom: "home"
    readonly property bool fanned: mode === "menu" || mode === "leave"
    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property real margin: usable.x + 112 * u
    readonly property var np: link.np
    readonly property bool playing: !!np && np.playing
    property real pulse: 0
    property real energy: 0
    property real beat: -1
    property double idleSince: Date.now()

    Look { id: look; finish: stage.finish }
    Link {
        id: link
        frames: !stage.asleep && stage.visible
        onFrame: f => {
            harp.levels = f.q ? null : f.m;
            stage.energy = f.q ? 0 : f.e / 100;
            stage.beat = f.q ? -1 : f.b / 1000;
            if (!f.q) {
                stage.pulse = Math.max(stage.pulse, f.p / 100);
                tempo.bpm = f.s;
                harp.still = false;
            }
        }
        onMessage: m => {
            if (m.t === "hit") verdicts.show(m);
            else if (m.t === "lib") songs.fill(m);
        }
    }
    Sessions.SessionManagement { id: session }

    // ------------------------------------------------------------------ what each string does in a menu
    readonly property var menus: ({
        menu: [
            { text: "Apps", icon: "applications-all-symbolic", run: () => run("apps") },
            { text: "Files", icon: "folder-symbolic", run: () => run("files") },
            { text: "Web", icon: "internet-web-browser-symbolic", run: () => run("web") },
            { text: "Music", icon: "emblem-music-symbolic", stay: true, run: () => { link.send({ c: "lib", rescan: true }); go("songs"); } },
            { text: "Settings", icon: "configure-symbolic", run: () => run("settings") },
            { text: "Leave", icon: "system-shutdown-symbolic", stay: true, run: () => go("leave") }
        ],
        leave: [
            { text: "Lock", icon: "system-lock-screen-symbolic", run: () => session.lock() },
            { text: "Sleep", icon: "system-suspend-symbolic", run: () => session.suspend() },
            { text: "Log out", icon: "system-log-out-symbolic", hold: true, run: () => exit.start("requestLogout") },
            { text: "Restart", icon: "system-reboot-symbolic", hold: true, run: () => exit.start("requestReboot") },
            { text: "Shut down", icon: "system-shutdown-symbolic", hold: true, run: () => exit.start("requestShutdown") },
            { text: "Stay", icon: "go-previous-symbolic", stay: true, run: () => go("menu") }
        ]
    })
    property var items: menus.menu
    function run(what) { link.send({ c: "run", what: what }); }
    function go(to) {
        if (to === mode)
            return;
        const wasFanned = fanned;
        if (menus[to])
            items = menus[to];
        if (to === "songs")
            songsFrom = mode;
        else if (mode === "songs")
            forceActiveFocus();     // the search field had the keyboard
        mode = to;
        idleSince = Date.now();
        touch.hold = -1;
        touch.row = -1;
        touch.onDisc = false;
        settle.restart();
        harp.strum((to === "home" ? 10 : 26) * u);
        link.sound(to === "home" ? "back" : "open");
        if (wasFanned && menus[to])
            labels.swap();
    }
    function activate(row) {
        const it = items[row];
        harp.pluck(row, 0.3, 46 * u);
        if (!it.hold)
            link.sound(it.stay ? "select" : "launch", 5 - row);
        burstRing.fire(row);
        it.run();
        if (!it.stay && !it.hold)
            home.restart();
    }
    Timer { id: home; interval: 260; onTriggered: stage.go("home") }
    Timer {     // the strings moved under a pointer that did not
        id: settle; interval: 600
        onTriggered: if (touch.containsMouse && touch.hold < 0) { touch.row = touch.rowAt(touch.mouseX, touch.mouseY); touch.onDisc = touch.overDisc(touch.mouseX, touch.mouseY); }
    }
    Timer {     // drift back home when nobody is there
        interval: 1000; repeat: true; running: stage.mode !== "home"
        onTriggered: if (touch.hold < 0 && Date.now() - stage.idleSince > (stage.mode === "songs" ? 60000 : 15000)) stage.go("home")
    }
    SequentialAnimation {
        id: exit
        property string call
        function start(what) { call = what; link.send({ c: "winddown" }); restart(); }
        ParallelAnimation {
            NumberAnimation { target: curtain; property: "opacity"; to: 1; duration: 1700; easing.type: Easing.InQuad }
            NumberAnimation { target: harp; property: "spread"; to: 0; duration: 1400; easing.type: Easing.InBack }
        }
        ScriptAction { script: session[exit.call](Sessions.SessionManagement.ConfirmationMode.Skip) }
        PauseAnimation { duration: 6000 }       // still here? then the session said no
        PropertyAction { target: curtain; property: "opacity"; value: 0 }
        ScriptAction { script: { stage.mode = "menu"; stage.go("home"); } }
    }

    // ------------------------------------------------------------------ the clockwork
    FrameAnimation {
        running: stage.visible && !stage.asleep && (stage.playing || !harp.still || stage.pulse > 0.01 || disc.spin > 0.01 || stage.fanned)
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            harp.step(dt);
            stage.pulse *= Math.exp(-dt * 5.5);
            disc.spin += ((stage.playing ? 1 : 0) - disc.spin) * Math.min(1, dt * 2.2);
            disc.angle = (disc.angle - dt * disc.spin * 1.9) % 6.2831853;
        }
    }

    // ------------------------------------------------------------------ backdrop
    Kirigami.ImageColors { id: palette; source: disc.image }
    Connections { target: disc.image; function onStatusChanged() { if (disc.image.status === Image.Ready) palette.update(); } }
    ShaderEffect {
        id: backdrop
        readonly property bool tinted: stage.coverColours && disc.hasArt > 0 && !!stage.np && !stage.np.house && palette.dominant.a > 0
        function shade(l, s) {
            const c = palette.highlight.hslSaturation > palette.dominant.hslSaturation ? palette.highlight : palette.dominant;
            return Qt.hsla(Math.max(0, c.hslHue), Math.min(0.75, Math.max(c.hslSaturation, 0.1) * s), l, 1);
        }
        anchors.fill: parent
        visible: !stage.ownWallpaper
        property real unit: stage.u
        property real pulse: stage.pulse
        property real energy: stage.energy
        property color core: tinted ? shade(0.32, 1) : look.now.core
        property color mid: tinted ? shade(0.145, 0.95) : look.now.mid
        property color edge: look.ink
        property color ink: tinted ? shade(0.60, 1) : look.now.dot
        property size size: Qt.size(width, height)
        property point centre: Qt.point(harp.cx, harp.cy)
        Behavior on core { ColorAnimation { duration: 1400 } }
        Behavior on mid { ColorAnimation { duration: 1400 } }
        Behavior on ink { ColorAnimation { duration: 1400 } }
        fragmentShader: "shared/shaders/burst.frag.qsb"
    }
    Rectangle { anchors.fill: parent; color: look.ink; opacity: stage.ownWallpaper ? (stage.mode === "home" ? 0.35 : 0.72) : stage.fanned ? 0.28 : 0; Behavior on opacity { NumberAnimation { duration: 350 } } }

    // ------------------------------------------------------------------ strings and record
    Harp {
        id: harp
        anchors.fill: parent
        look: look
        unit: stage.u
        cx: stage.usable.x + stage.usable.width * (stage.mode === "home" ? 0.70 : 0.79) + (touch.px - 0.5) * -14 * stage.u
        cy: stage.usable.y + stage.usable.height * (stage.mode === "songs" ? 0.17 : stage.fanned ? 0.5 : 0.46) + (touch.py - 0.5) * -10 * stage.u
        drop: stage.mode === "home" ? 104 * stage.u : 0
        bend: Qt.point(stage.usable.x + stage.usable.width * 0.30, stage.usable.x + stage.usable.width * 0.56)
        lane: Math.min(122 * stage.u, stage.usable.height / 7.4)
        discRadius: disc.width / 2
        focusRow: touch.row
        Behavior on cx { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
        Behavior on cy { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
        Behavior on drop { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
    }
    states: State { name: "fanned"; when: stage.fanned; PropertyChanges { harp.spread: 1 } }
    transitions: [
        Transition { to: "fanned"; NumberAnimation { target: harp; property: "spread"; duration: 950; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.55 } },
        Transition { from: "fanned"; NumberAnimation { target: harp; property: "spread"; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
    ]
    Disc {
        id: disc
        property real spin: 0
        property real want: !stage.np ? 0 : (stage.mode === "home" ? 196 : stage.mode === "songs" ? 96 : 150) * stage.u * 2
        look: look
        cover: stage.np ? stage.np.art : ""
        beat: stage.playing ? stage.beat : -1
        pulse: stage.pulse
        hover: touch.onDisc ? 1 : 0
        x: harp.cx - width / 2
        y: harp.cy - height / 2
        width: want * (1 + 0.022 * stage.pulse)
        height: width
        visible: width > 2
        Behavior on want { NumberAnimation { duration: 900; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.6 } }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.34; height: width; radius: width / 2
            color: look.ink
            opacity: touch.onDisc && touch.hold < 0 ? 0.92 : 0
            scale: opacity > 0.5 ? 1 : 0.7
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 3 } }
            Glyph {
                anchors.centerIn: parent
                width: parent.width * 0.46; height: width
                name: stage.playing ? "pause" : "play"
                color: look.cream
            }
        }
    }
    Rectangle {         // shockwave from the chosen string
        id: burstRing
        function fire(row) { x = stage.margin + 60 * stage.u - width / 2; y = harp.yAt(row, stage.margin) - height / 2; border.color = look.strings[5 - row]; ringAnim.restart(); }
        width: 90 * stage.u; height: width; radius: width / 2
        color: "transparent"; border.width: 8 * stage.u
        opacity: 0
        ParallelAnimation {
            id: ringAnim
            NumberAnimation { target: burstRing; property: "scale"; from: 0.3; to: 7; duration: 620; easing.type: Easing.OutExpo }
            NumberAnimation { target: burstRing; property: "opacity"; from: 0.9; to: 0; duration: 620; easing.type: Easing.OutQuad }
        }
    }

    // ------------------------------------------------------------------ everything the pointer does
    MouseArea {
        id: touch
        property int row: -1
        property int hold: -1
        property real charge: 0
        property real lastX: -1
        property real lastY: -1
        property double lastT: 0
        property bool strummed: false
        property point from
        property real px: 0.5
        property real py: 0.5

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: row >= 0 || touch.onDisc ? Qt.PointingHandCursor : Qt.ArrowCursor

        property bool onDisc: false
        function overDisc(x, y) { return disc.visible && Math.hypot(x - harp.cx, y - harp.cy) < disc.width / 2; }
        function rowAt(x, y) {
            if (!stage.fanned || x > stage.usable.x + stage.usable.width * 0.62)
                return -1;
            for (let r = 0; r < 6; ++r) {
                const line = harp.yAt(r, x);
                if (y > line - harp.gap * 0.84 && y <= line + harp.gap * 0.16)
                    return r;
            }
            return -1;
        }
        function cross(x, y) {
            const now = Date.now(), dt = Math.max(now - lastT, 4);
            if (lastX >= 0 && dt < 120 && (stage.hoverStrum || pressed)) {
                const speed = Math.hypot(x - lastX, y - lastY) / dt / stage.u;
                for (let r = 0; r < 6; ++r) {
                    const a = lastY - harp.yAt(r, lastX), b = y - harp.yAt(r, x);
                    if (a * b < 0) {
                        const v = Math.min(1, 0.12 + speed / 5);
                        harp.pluck(r, x / width, (pressed ? 22 : 12) * stage.u * (0.5 + v));
                        link.send({ c: "pluck", s: 5 - r, v: v, loud: pressed });
                        if (pressed) strummed = true;
                    }
                }
            }
            lastX = x; lastY = y; lastT = now;
        }
        onPositionChanged: m => {
            stage.idleSince = Date.now();
            px = m.x / width; py = m.y / height;
            onDisc = overDisc(m.x, m.y);
            cross(m.x, m.y);
            if (hold < 0)
                row = rowAt(m.x, m.y);
            else if (rowAt(m.x, m.y) !== hold)
                letGo();
        }
        onExited: { row = -1; lastX = -1; onDisc = false; }
        function letGo() {
            if (hold < 0)
                return;
            harp.pluck(hold, 0.2, 40 * stage.u * (0.4 + charge));
            hold = -1;
            link.sound("release");
        }
        onPressed: m => {
            stage.forceActiveFocus();
            strummed = false;
            from = Qt.point(m.x, m.y);
            row = rowAt(m.x, m.y);
            if (row >= 0 && stage.items[row].hold) {
                hold = row;
                charge = 0;
                charger.restart();
            }
        }
        onReleased: letGo()
        onCanceled: hold = -1
        onClicked: m => {
            if (strummed || Math.hypot(m.x - from.x, m.y - from.y) > 14 * stage.u)
                return;
            const r = rowAt(m.x, m.y);
            if (overDisc(m.x, m.y))
                link.player("toggle");
            else if (r >= 0 && !stage.items[r].hold)
                stage.activate(r);
            else if (r < 0)
                stage.go(stage.mode === "home" ? "menu" : "home");
        }
        Timer {         // hold to confirm: the string winds up, the notes climb
            id: charger
            interval: 85; repeat: true
            running: touch.hold >= 0
            onTriggered: {
                touch.charge += 0.1;
                harp.pluck(touch.hold, 0.25 + 0.05 * Math.round(touch.charge * 10), 9 * stage.u * (1 + touch.charge));
                link.sound("charge", Math.round(touch.charge * 10));
                if (touch.charge >= 1) {
                    const r = touch.hold;
                    touch.hold = -1;
                    stage.activate(r);
                }
            }
        }
    }
    focus: true
    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape && mode !== "home") go(mode === "leave" ? "menu" : mode === "songs" ? songsFrom : "home");
        else if (e.key === Qt.Key_Space) link.player("toggle");
        else if (e.key === Qt.Key_Return && mode === "home") go("menu");
        else if (fanned && e.key >= Qt.Key_1 && e.key <= Qt.Key_6 && !items[e.key - Qt.Key_1].hold) activate(e.key - Qt.Key_1);
        else return;
        e.accepted = true;
    }

    // ------------------------------------------------------------------ clock
    Item {
        id: clock
        property date now: new Date()
        property real shown: stage.mode === "home" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
        Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { const d = new Date(); if (d.getMinutes() !== clock.now.getMinutes() || d.getDate() !== clock.now.getDate()) { clock.now = d; } } }
        x: stage.margin
        y: harp.cy + harp.drop - 3 * harp.pitch - 30 * stage.u - (1 - shown) * 60 * stage.u
        opacity: shown
        visible: opacity > 0
        Text {
            id: digits
            anchors.bottom: parent.bottom
            x: -8 * stage.u
            text: Qt.formatTime(clock.now, stage.hour12 ? "h:mm ap" : "hh:mm").replace(/ ?[ap]m$/i, "")
            font { family: look.neon; pixelSize: 212 * stage.u }
            color: look.cream
            renderType: Text.CurveRendering
        }
        Text {
            anchors { left: digits.left; leftMargin: 12 * stage.u; bottom: digits.top; bottomMargin: -54 * stage.u }
            text: clock.now.toLocaleDateString(Qt.locale(), "dddd d MMMM")
            font { family: look.sign; pixelSize: 36 * stage.u }
            color: look.strings[2]
        }
    }

    // ------------------------------------------------------------------ now playing
    Item {
        id: song
        property real shown: stage.mode === "home" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
        x: stage.margin
        y: harp.cy + harp.drop + 3 * harp.pitch + 34 * stage.u + (1 - shown) * 60 * stage.u
        width: 900 * stage.u
        opacity: shown
        visible: opacity > 0
        Column {
            width: parent.width
            spacing: 6 * stage.u
            Text {
                width: parent.width
                text: stage.np ? stage.np.title : "Nothing on the turntable"
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font { family: look.sign; pixelSize: 50 * stage.u }
                color: look.cream
            }
            Text {
                width: parent.width
                text: stage.np ? (stage.np.artist || stage.np.player) : "Press play for your Music folder, or start any player"
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font { family: "Outfit"; pixelSize: 27 * stage.u }
                color: look.dim
            }
            Item { width: 1; height: 12 * stage.u }
            Row {
                spacing: 14 * stage.u
                Repeater {
                    model: [["prev", 1], ["toggle", 0], ["next", 2], ["songs", 3], ["mute", 4]]
                    Rectangle {
                        id: btn
                        required property var modelData
                        readonly property bool big: modelData[0] === "toggle"
                        width: (big ? 72 : 56) * stage.u; height: width; radius: width / 2
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        color: hov.hovered ? look.strings[modelData[1] + 1] : big ? look.cream : Qt.alpha(look.cream, 0.13)
                        scale: press.pressed ? 0.86 : hov.hovered ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Glyph {
                            anchors.centerIn: parent
                            width: parent.width * 0.44; height: width
                            name: btn.modelData[0] === "toggle" ? (stage.playing ? "pause" : "play") : btn.modelData[0] === "mute" ? (link.muted ? "mute" : "sound") : btn.modelData[0]
                            color: hov.hovered || btn.big ? look.ink : look.cream
                        }
                        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) link.sound("hover", btn.modelData[1]) }
                        TapHandler {
                            id: press
                            onTapped: {
                                const what = btn.modelData[0];
                                link.sound("select", btn.modelData[1]);
                                if (what === "songs") { link.send({ c: "lib", rescan: true }); stage.go("songs"); }
                                else if (what === "mute") link.send({ c: "mute", on: !link.muted });
                                else link.player(what);
                            }
                        }
                    }
                }
                Text {
                    id: tempo
                    property real bpm: 0
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 10 * stage.u
                    visible: !!stage.np
                    text: {
                        const t = s => Math.floor(s / 60) + ":" + String(Math.floor(s % 60)).padStart(2, "0"), bits = [];
                        bead.tick;
                        if (stage.np) bits.push(stage.np.len ? t(bead.dragging ? bead.bx / stage.width * stage.np.len : link.position()) + " / " + t(stage.np.len) : t(link.position()));
                        if (stage.playing && bpm > 0) bits.push(Math.round(bpm) + " BPM");
                        if (stage.np && stage.np.key) bits.push(stage.np.key);
                        return bits.join("   ·   ");
                    }
                    font { family: "Outfit"; pixelSize: 23 * stage.u; features: { "tnum": 1 } }
                    color: look.dim
                }
            }
        }
    }
    Pick {              // the playhead rides the strings; drag it to seek
        id: bead
        property int tick: 0
        property bool dragging: grab.active
        readonly property bool can: !!stage.np && stage.np.len > 0
        property real at: 0
        Timer { interval: 250; repeat: true; triggeredOnStart: true; running: bead.can && !stage.asleep && !bead.dragging; onTriggered: { bead.tick++; bead.at = link.position() / stage.np.len; } }
        readonly property real bx: grab.active ? Math.max(0, Math.min(stage.width, grab.centroid.scenePosition.x - stage.mapToItem(null, 0, 0).x)) : at * stage.width
        Behavior on at { NumberAnimation { duration: 250 } }
        width: 30 * stage.u
        color: look.cream
        outline: look.ink; outlineWidth: 6
        x: bx - width / 2
        y: harp.yAt(2, bx) - height * 0.86
        scale: beadHover.hovered || grab.active ? 1.5 : 1 + 0.15 * stage.pulse
        transformOrigin: Item.Bottom
        opacity: can && stage.mode === "home" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        HoverHandler { id: beadHover; margin: 14; cursorShape: Qt.SizeHorCursor }
        DragHandler {
            id: grab
            target: null
            margin: 14
            enabled: bead.can && stage.np.seek
            onActiveChanged: if (!active) { const f = Math.max(0, Math.min(1, bead.lastX / stage.width)); link.player("seek", f * stage.np.len); bead.at = f; link.sound("slide"); }
            onCentroidChanged: if (active) bead.lastX = bead.bx
        }
        property real lastX: 0
    }

    // ------------------------------------------------------------------ menu labels, one per string
    Item {
        id: labels
        property real shown: stage.fanned ? 1 : 0
        function swap() { shownAnim.restart(); }
        Behavior on shown { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        SequentialAnimation { id: shownAnim; PropertyAction { target: labels; property: "shown"; value: 0 } PropertyAction { target: labels; property: "shown"; value: 1 } }
        anchors.fill: parent
        visible: shown > 0
        Repeater {
            model: 6
            Item {
                id: lab
                required property int index
                readonly property var item: stage.items[index]
                readonly property bool hot: touch.row === index
                readonly property real fill: touch.hold === index ? touch.charge : 0
                readonly property real t: Math.max(0, Math.min(1, labels.shown * 1.9 - index * 0.15))
                x: stage.margin + (hot ? 34 : 0) * stage.u - (1 - t) * 180 * stage.u
                y: harp.yAt(index, stage.margin + 120 * stage.u) - height - 12 * stage.u
                width: name.x + name.width
                height: 74 * stage.u
                opacity: t * (touch.row >= 0 && !hot ? 0.5 : 1)
                scale: hot ? 1.13 : 1
                transformOrigin: Item.BottomLeft
                Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                Pick {
                    id: pick
                    width: 58 * stage.u
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4 * stage.u
                    color: look.strings[5 - lab.index]
                    rotation: lab.hot ? -14 + 7 * stage.pulse : 0
                    transformOrigin: Item.Bottom
                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    Kirigami.Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height * 0.14
                        width: parent.width * 0.56; height: width
                        source: lab.item.icon
                        isMask: true
                        color: look.ink
                    }
                }
                Text {
                    id: name
                    x: pick.width + 24 * stage.u
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -8 * stage.u
                    text: lab.item.text
                    font { family: look.sign; pixelSize: 66 * stage.u }
                    color: lab.hot ? look.strings[5 - lab.index] : look.cream
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                Text {
                    anchors { left: name.right; leftMargin: 26 * stage.u; baseline: name.baseline }
                    text: lab.fill > 0 ? "keep holding" : "hold"
                    visible: !!lab.item.hold && lab.hot
                    font { family: "Outfit"; pixelSize: 24 * stage.u }
                    color: look.dim
                }
                Rectangle {
                    x: name.x; width: name.width * lab.fill; height: 7 * stage.u; radius: height / 2
                    anchors.bottom: parent.bottom; anchors.bottomMargin: -10 * stage.u
                    color: look.cream
                    Behavior on width { NumberAnimation { duration: 85 } }
                }
            }
        }
    }

    Songbook {
        id: songs
        look: look
        link: link
        u: stage.u
        active: stage.mode === "songs"
        x: stage.margin
        width: stage.usable.width - 2 * 112 * stage.u
        y: harp.cy + 3 * harp.pitch + 130 * stage.u
        height: stage.usable.y + stage.usable.height - y - 36 * stage.u
        onTouched: stage.idleSince = Date.now()
        onClosed: stage.go(stage.songsFrom)
    }

    // ------------------------------------------------------------------ strum on the beat and it tells you
    Item {
        id: verdicts
        function show(m) {
            word.text = ["drifting", "close", "in the pocket"][m.g];
            word.color = look.strings[[0, 2, 4][m.g]];
            count.text = m.n > 1 ? "×" + m.n : "";
            x = touch.px * stage.width; y = touch.py * stage.height - 70 * stage.u;
            popAnim.restart();
        }
        opacity: 0
        Text { id: word; anchors.horizontalCenter: parent.horizontalCenter; font { family: look.sign; pixelSize: 40 * stage.u } style: Text.Outline; styleColor: look.ink }
        Text { id: count; anchors { top: word.bottom; horizontalCenter: parent.horizontalCenter } font { family: look.sign; pixelSize: 28 * stage.u } color: look.cream; style: Text.Outline; styleColor: look.ink }
        SequentialAnimation {
            id: popAnim
            ParallelAnimation {
                NumberAnimation { target: verdicts; property: "scale"; from: 0.5; to: 1; duration: 320; easing.type: Easing.OutElastic }
                NumberAnimation { target: verdicts; property: "opacity"; from: 1; to: 1; duration: 320 }
            }
            PauseAnimation { duration: 250 }
            NumberAnimation { target: verdicts; property: "opacity"; to: 0; duration: 350 }
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.usable.y + stage.usable.height - 46 * stage.u
        text: "Click anywhere for the menu. Hold and drag across the strings to play along."
        font { family: "Outfit"; pixelSize: 21 * stage.u }
        color: look.dim
        opacity: touch.containsMouse && stage.mode === "home" && !touch.pressed ? 0.8 : 0
        Behavior on opacity { NumberAnimation { duration: 600 } }
    }
    Rectangle { id: curtain; anchors.fill: parent; color: look.ink; opacity: 0 }
    Component.onCompleted: harp.strum(14 * u)
}
