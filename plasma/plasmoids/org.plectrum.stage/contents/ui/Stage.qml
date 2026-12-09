import QtQuick
import org.kde.plasma.private.sessions as Sessions
import "shared"

Item {
    id: stage

    property rect usable: Qt.rect(0, 0, width, height)
    property bool asleep: false
    property bool ownWallpaper: false
    property bool hour12: false
    property bool trail: true
    signal configure(string key, bool value)

    property string mode: "home"            // home, menu, leave, songs, settings
    property string from: "home"
    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property real k: height / 768  // one osu! pixel
    readonly property var np: link.np
    readonly property bool playing: !!np && np.playing
    readonly property point middle: Qt.point(usable.x + usable.width / 2, usable.y + usable.height / 2)
    property real pulse: 0
    property real beat: -1
    property int beatNo: 0                  // which beat of the bar: from an osu! song's timing, else counted
    property bool kiai: false               // an osu! song's kiai time: everything shines on every beat
    property real kiaiAmount: kiai && playing ? 1 : 0
    Behavior on kiaiAmount { NumberAnimation { duration: 600 } }
    property real time: 0
    property double idleSince: Date.now()
    property double movedAt: Date.now()
    property point lean: Qt.point(0, 0)     // parallax, following leanTo (the pointer) smoothly
    property point leanTo: Qt.point(0, 0)

    Look { id: look; skin: link.look }
    Link {
        id: link
        frames: !stage.asleep && stage.visible
        onFrame: f => {
            const b = f.q ? -1 : f.b / 1000;
            if (b >= 0 && stage.beat >= 0 && b < stage.beat - 0.5) stage.onBeat(f);      // the beat came round again
            stage.beat = b;
            stage.kiai = !!f.k;
            if (f.q) return;
            if (f.m) bars.feed(f.m);
            if (f.p / 100 > stage.pulse + 0.35) {
                ripple.restart();
                if (stage.mode === "home" || stage.mode === "menu") sparks.burst(3 + Math.round(f.p / 100 * 6), f.p / 100);
            }
            stage.pulse = Math.max(stage.pulse, f.p / 100);
            clock.bpm = f.s;
        }
        onMessage: m => {
            if (m.t === "lib") songs.fill(m);
            else if (m.t === "skinning") { toast.say(m.on ? "Changing skin…" : m.error || "", m.on); }
            else if (m.t === "look") stage.dressed();
            else if (m.t === "art") songs.got(m);
        }
    }
    // osu!'s main menu on every beat: the circle gives a little, the screen's edges flash once a bar (every beat in kiai,
    // left and right in turn), and in kiai the circle lights up and throws triangles
    function onBeat(f) {
        if (!playing) return;
        const meter = f.a || 4, n = f.n !== undefined ? f.n : (beatNo + 1) % meter;
        const length = f.l || (f.s > 0 ? 60000 / f.s : 500), amp = Math.max(0.7, Math.min(1, f.e / 50));
        beatNo = n;
        logo.thump(amp, length);
        if (mode === "songs") return;
        if (kiai ? n % 2 === 0 : n === 0) edges.flash(0, amp, length);
        if (kiai ? n % 2 === 1 : n === 0) edges.flash(1, amp, length);
        if (kiai && (mode === "home" || mode === "menu")) { logo.shine(amp, length); sparks.burst(2 + Math.round(amp * 3), 0.35 + amp * 0.3); }
    }
    function dressed() {
        if (toast.waiting) { flash.restart(); ripple.restart(); link.sound("welcome"); }
        toast.waiting = false;
    }
    Sessions.SessionManagement { id: session }

    // ------------------------------------------------------------------ getting around
    function run(what) { link.send({ c: "run", what: what }); }
    function go(to) {
        if (to === mode)
            return;
        if (to === "songs" || to === "settings") {
            from = mode === "menu" ? "menu" : "home";
            if (to === "songs") link.send({ c: "lib", rescan: true });
            else picker.load();
        }
        link.sound(to === "home" || (to === "menu" && mode !== "home") ? "back" : "open");
        mode = to;
        idleSince = Date.now();
        if (to !== "songs")
            forceActiveFocus();
    }
    function back() { go(mode === "songs" || mode === "settings" ? from : mode === "leave" ? "menu" : "home"); }
    Timer { id: home; interval: 420; onTriggered: if (stage.mode === "menu") stage.mode = "home" }
    Timer {         // drift back home when nobody is there
        interval: 1000; repeat: true; running: stage.mode !== "home"
        onTriggered: if (Date.now() - stage.idleSince > (stage.mode === "menu" || stage.mode === "leave" ? 20000 : 120000)) stage.go("home")
    }
    focus: true
    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape && mode !== "home") back();
        else if (e.key === Qt.Key_Space) link.player("toggle");
        else if (e.key === Qt.Key_Return && mode === "home") go("menu");
        else if (mode === "menu" && e.key >= Qt.Key_1 && e.key <= Qt.Key_6) buttons.press(e.key === Qt.Key_6 ? 5 : e.key - Qt.Key_1);
        else if ((mode === "home" || mode === "menu") && e.modifiers === Qt.NoModifier && deck.keys.indexOf(e.key) >= 0) deck.key(e.key);
        else return;
        e.accepted = true;
    }
    SequentialAnimation {
        id: exit
        property string call
        function start(what) { call = what; link.send({ c: "winddown" }); restart(); }
        ParallelAnimation {
            NumberAnimation { target: curtain; property: "opacity"; to: 1; duration: 1500; easing.type: Easing.InQuad }
            NumberAnimation { target: logo; property: "scale"; to: 0.6; duration: 1500; easing.type: Easing.InBack }
        }
        ScriptAction { script: session[exit.call](Sessions.SessionManagement.ConfirmationMode.Skip) }
        PauseAnimation { duration: 6000 }       // still here? then the session said no
        ScriptAction { script: { curtain.opacity = 0; logo.scale = 1; stage.mode = "home"; } }
    }

    FrameAnimation {
        // the triangles keep drifting while there is music or somebody at the mouse, then come to rest
        property real speed: 1
        running: stage.visible && !stage.asleep && (stage.playing || speed > 0.01 || !bars.still || stage.pulse > 0.01)
        onTriggered: {
            const dt = Math.min(frameTime, 0.05), awake = stage.playing || Date.now() - stage.movedAt < 12000;
            speed += ((awake ? 1 : 0) - speed) * Math.min(1, dt * 1.5);
            stage.time += dt * speed * (1 + stage.pulse * 1.6) * (1 + stage.kiaiAmount * 0.8);
            stage.pulse *= Math.exp(-dt * 6);
            const f = 1 - Math.exp(-dt * 7);
            if (Math.abs(stage.lean.x - stage.leanTo.x) + Math.abs(stage.lean.y - stage.leanTo.y) > 0.0005)
                stage.lean = Qt.point(stage.lean.x + (stage.leanTo.x - stage.lean.x) * f, stage.lean.y + (stage.leanTo.y - stage.lean.y) * f);
            if (!bars.still) bars.step(dt);
        }
        function wake() { if (speed < 0.02) speed = 0.02; }
        id: motor
    }

    // ------------------------------------------------------------------ backdrop
    Item {
        anchors.fill: parent
        visible: !stage.ownWallpaper
        Field { anchors.fill: parent; visible: !photo.ready && beatmap.cover < 1; look: look; unit: stage.u; time: stage.time; pulse: stage.pulse }
        Image {
            id: photo
            readonly property bool ready: status === Image.Ready && String(source) !== ""
            readonly property real zoom: 0.02
            x: -width * zoom / 2 + stage.lean.x * width * zoom / 2; y: -height * zoom / 2 + stage.lean.y * height * zoom / 2
            width: parent.width * (1 + zoom); height: parent.height * (1 + zoom)
            source: look.pic("background") ? look.pic("background").src : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            visible: beatmap.cover < 1
        }
        Backdrop {      // an osu! song's background: the one picked in the music list, else the one playing, as in osu!
            id: beatmap
            readonly property var picked: stage.mode === "songs" ? songs.info : null
            x: photo.x; y: photo.y; width: photo.width; height: photo.height
            source: picked ? (picked.wide ? picked.art : "") : stage.np && stage.np.wide ? stage.np.art : ""
            duration: 1200
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "#0d0a14"
        opacity: ({ home: beatmap.ready && !stage.ownWallpaper ? 0.3 : photo.ready || stage.ownWallpaper ? 0.12 : 0, menu: 0.3, songs: 0.62, leave: 0.72, settings: 0.3 })[stage.mode]
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }
    Item {      // the edges light up with the music: on the beat when we know it, else with every punch
        id: edges
        anchors.fill: parent
        function flash(side, amp, length) { const e = side ? right : left; e.peak = (stage.kiai ? 0.75 : 0.45) * amp; e.fade = length; e.go.restart(); }
        readonly property real loose: stage.playing && stage.beat < 0 && stage.mode !== "songs" ? Math.min(0.5, stage.pulse * stage.pulse * 0.5) : 0
        Edge { id: left; index: 0 }
        Edge { id: right; index: 1 }
    }
    component Edge: Rectangle {
            id: edge
            required property int index
            property real glow: 0
            property real peak: 0
            property real fade: 500
            readonly property alias go: going
            SequentialAnimation {
                id: going
                NumberAnimation { target: edge; property: "glow"; to: edge.peak; duration: 65; easing.type: Easing.OutQuad }
                NumberAnimation { target: edge; property: "glow"; to: 0; duration: edge.fade; easing.type: Easing.InQuad }
            }
            x: index ? parent.width - width : 0
            width: 320 * stage.u; height: parent.height
            opacity: Math.max(glow, edges.loose)
            visible: opacity > 0.003
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: index ? 1 : 0; color: look.combo(index) }
                GradientStop { position: index ? 0 : 1; color: "transparent" }
            }
        }

    // ------------------------------------------------------------------ empty space
    MouseArea {
        id: ground
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: m => moved(m.x, m.y)
        onClicked: { stage.forceActiveFocus(); if (stage.mode !== "home") stage.back(); }
        onPressed: m => rings.at(m.x, m.y)
        onWheel: w => { if (stage.mode === "home" || stage.mode === "menu") meters.scroll(w.angleDelta.y * (w.inverted ? -1 : 1)); else w.accepted = false; }
        function moved(x, y) {
            stage.idleSince = stage.movedAt = Date.now();
            stage.leanTo = Qt.point(1 - 2 * x / width, 1 - 2 * y / height);
            motor.wake();
            tail.add(x, y);
        }
    }
    DropArea {
        anchors.fill: parent
        onEntered: d => { const ok = d.hasUrls && d.urls.some(x => /\.(osk)$/i.test(x)); d.accepted = ok; if (ok) toast.say("Drop it to wear this skin", true); }
        onExited: toast.say("", false)
        onDropped: d => { const f = d.urls.find(x => /\.osk$/i.test(x)); if (f) { d.accept(Qt.CopyAction); link.send({ c: "skin", id: decodeURIComponent(String(f).replace(/^file:\/\//, "")) }); } }
    }

    // ------------------------------------------------------------------ the menu bar
    Rectangle {
        id: strip
        property real open: stage.mode === "menu" ? 1 : 0
        Behavior on open { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }
        y: stage.middle.y - height / 2
        width: parent.width; height: 172 * stage.u * open
        visible: open > 0.01
        color: look.c.b6
        opacity: 0.94
    }
    Item {
        id: buttons
        readonly property var items: [
            { text: "apps", icon: "apps", run: () => stage.run("apps") },
            { text: "files", icon: "folder", run: () => stage.run("files") },
            { text: "web", icon: "globe", run: () => stage.run("web") },
            { text: "music", icon: "music", stay: true, run: () => stage.go("songs") },
            { text: "leave", icon: "power", stay: true, run: () => stage.go("leave") },
            { text: "settings", icon: "gear", stay: true, run: () => stage.go("settings") }
        ]
        function press(i) {
            const it = items[i];
            link.sound("menuclick", i);
            if (it.stay) { it.run(); return; }
            burst.fire(i);
            it.run();
            home.restart();
        }
        y: stage.middle.y - height / 2
        width: parent.width; height: 172 * stage.u
        visible: strip.open > 0.01
        opacity: strip.open

        readonly property real seam: logo.menuX + 118 * stage.u       // where the buttons slide out from behind the circle
        Row {
            x: buttons.seam
            Repeater { model: 5; MenuButton { required property int index; number: index; tone: look.menu[index] } }
        }
        MenuButton {
            number: 5; tone: "#555555"; first: true
            x: logo.menuX - 160 * stage.u - width
        }
    }
    Slant {         // the pressed button bursts open
        id: burst
        function fire(i) { color = i < 5 ? look.menu[i] : "#555555"; x = buttons.seam + i * 204 * stage.u; burstAnim.restart(); }
        width: 204 * stage.u; height: 172 * stage.u
        y: buttons.y
        opacity: 0
        ParallelAnimation {
            id: burstAnim
            NumberAnimation { target: burst; property: "scale"; from: 1; to: 2.4; duration: 420; easing.type: Easing.OutExpo }
            NumberAnimation { target: burst; property: "opacity"; from: 0.8; to: 0; duration: 420; easing.type: Easing.OutQuad }
        }
    }
    component MenuButton: MouseArea {
        id: mb
        property int number
        property string tone
        property bool first: false
        readonly property var it: buttons.items[number]
        width: (containsMouse ? 292 : 204) * stage.u * strip.open
        height: buttons.height
        hoverEnabled: stage.mode === "menu"
        enabled: stage.mode === "menu"
        cursorShape: Qt.PointingHandCursor
        Accessible.name: it.text
        Accessible.role: Accessible.Button
        Behavior on width { enabled: strip.open === 1; NumberAnimation { duration: 600; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.42 } }
        // one after another out from behind the circle
        property real arrive: 0
        readonly property bool out: stage.mode === "menu"
        onOutChanged: if (out) { arrive = 0; leaving.stop(); arriving.restart(); } else { arriving.stop(); leaving.restart(); }
        NumberAnimation { id: leaving; target: mb; property: "arrive"; to: 0; duration: 140; easing.type: Easing.OutQuad }
        opacity: arrive
        transform: Translate { x: (mb.first ? 1 : -1) * (1 - mb.arrive) * 150 * stage.u }
        SequentialAnimation {
            id: arriving
            PauseAnimation { duration: 30 + (mb.first ? 0 : mb.number) * 42 }
            NumberAnimation { target: mb; property: "arrive"; to: 1; duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        }
        onEntered: { link.sound("menuhover", number); bop.from = 0; }
        onPositionChanged: m => { const p = mapToItem(ground, m.x, m.y); ground.moved(p.x, p.y); }
        onClicked: buttons.press(number)
        Slant {
            x: mb.first ? -1400 * stage.u : 0
            width: parent.width + (mb.first ? 1400 * stage.u : 1); height: parent.height
            color: mb.tone
            Rectangle { anchors.fill: parent; color: "white"; antialiasing: true; opacity: mb.pressed ? 0.3 : mb.containsMouse ? 0.1 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
        }
        Glyph {
            id: pic
            // the icon hops in time: up on the beat, leaning left and right in turn
            property real t: 0
            readonly property real hop: mb.containsMouse ? Math.abs(Math.sin(t * Math.PI)) : 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40 * stage.u - hop * 17 * stage.u
            width: 62 * stage.u
            name: mb.it.icon
            scale: mb.containsMouse ? 1.14 : 1
            rotation: mb.containsMouse ? 10 * Math.cos(t * Math.PI) : 0
            Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutElastic } }
            NumberAnimation on t { id: bop; running: mb.containsMouse; from: 0; to: 2; loops: Animation.Infinite; duration: 2 * (clock.bpm > 0 && stage.playing ? 60000 / clock.bpm : 500) }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 * stage.u }
            text: mb.it.text
            font { family: look.font; weight: 700; pixelSize: 29 * stage.u }
            color: "white"
        }
    }

    // ------------------------------------------------------------------ the circle
    Glow {
        anchors.centerIn: logo
        width: logo.width * 2.1; height: width
        edge: 1 / 2.1 * logo.beating
        tint: look.c.accent
        power: !logo.visible ? 0 : (stage.playing ? 0.22 + 0.8 * stage.pulse : 0) + (drag.containsMouse ? 0.12 : 0) + logo.flash * 0.6
        Behavior on power { enabled: !stage.playing; NumberAnimation { duration: 300 } }
    }
    Bars {
        id: bars
        anchors.fill: parent
        centre: Qt.point(logo.x + logo.width / 2, logo.y + logo.height / 2)
        radius: logo.width * logo.beating / 2 * 0.96
        reach: logo.width * 0.62
        cap: Math.max(2, 4 * stage.u)
        colours: look.c.combo
        strength: stage.mode === "songs" || stage.mode === "leave" ? 0.1 : 0.34
        Behavior on strength { NumberAnimation { duration: 400 } }
        opacity: logo.opacity
        visible: logo.visible && !still
    }
    Sparks {
        id: sparks
        anchors.fill: parent
        centre: Qt.point(logo.x + logo.width / 2, logo.y + logo.height / 2)
        radius: logo.width * logo.beating / 2
        unit: stage.u
        colours: ["#ffffff"].concat(look.c.combo)
        visible: logo.visible
    }
    Rectangle {
        id: wave
        anchors.centerIn: logo
        width: logo.width; height: width; radius: width / 2
        color: "transparent"
        border { width: 7 * stage.u; color: "white" }
        opacity: 0
        visible: logo.visible && opacity > 0
        ParallelAnimation {
            id: ripple
            NumberAnimation { target: wave; property: "scale"; from: 0.98; to: 1.4; duration: 900; easing.type: Easing.OutCubic }
            NumberAnimation { target: wave; property: "opacity"; from: 0.3 * logo.opacity; to: 0; duration: 900; easing.type: Easing.OutQuad }
        }
    }
    Circle {
        id: logo
        property real give: 1               // the beat, as osu!'s logo takes it: in quickly, back out over two beats
        function thump(amp, length) { giveIn.to = 1 - 0.022 * amp; giveOut.duration = length * 2; giving.restart(); }
        function shine(amp, length) { if (flash < 0.3) { shining.from = 0.3 * amp; shining.duration = length; shining.restart(); } }
        SequentialAnimation {
            id: giving
            NumberAnimation { id: giveIn; target: logo; property: "give"; duration: 60; easing.type: Easing.OutQuad }
            NumberAnimation { id: giveOut; target: logo; property: "give"; to: 1; easing.type: Easing.OutQuint }
        }
        NumberAnimation { id: shining; target: logo; property: "flash"; to: 0; easing.type: Easing.OutQuad }
        readonly property real menuX: stage.usable.x + stage.usable.width * 0.5 - 400 * stage.u
        readonly property real beating: (1 - 0.035 * stage.pulse) * give
        readonly property bool aside: stage.mode === "songs" || stage.mode === "leave"
        property real cx: aside ? stage.usable.x + stage.usable.width - 130 * stage.u : stage.mode === "home" ? stage.middle.x : stage.mode === "settings" ? stage.middle.x + 250 * stage.u : menuX
        property real cy: aside ? stage.usable.y + stage.usable.height - 130 * stage.u : stage.middle.y
        property real size: (aside ? 190 : stage.mode === "menu" ? 306 : stage.mode === "settings" ? 400 : 500) * stage.u
        Behavior on cx { NumberAnimation { duration: 620; easing.type: Easing.OutExpo } }
        Behavior on cy { NumberAnimation { duration: 620; easing.type: Easing.OutExpo } }
        Behavior on size { NumberAnimation { duration: 700; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        look: look
        time: stage.time
        beat: stage.playing ? stage.beat : -1
        approaching: look.custom && stage.mode === "home"
        label: Qt.formatTime(clock.now, stage.hour12 ? "h:mm ap" : "hh:mm").replace(/ ?[ap]\.?m\.?$/i, "")
        x: cx - width / 2 + drag.dx + stage.lean.x * 5 * stage.u
        y: cy - height / 2 + drag.dy + stage.lean.y * 5 * stage.u
        width: size
        visible: stage.mode !== "leave"
        Item { id: clock; property date now: new Date(); property real bpm: 0; Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { const d = new Date(); if (d.getMinutes() !== clock.now.getMinutes() || d.getHours() !== clock.now.getHours()) clock.now = d; } } }
        transform: Scale {
            origin { x: logo.width / 2; y: logo.height / 2 }
            xScale: logo.beating * press.grow * logo.kick; yScale: xScale
        }
        property real kick: 1
        SequentialAnimation {       // a click knocks it outwards, then it settles
            id: kicker
            NumberAnimation { target: logo; property: "kick"; to: 1.08; duration: 70; easing.type: Easing.OutQuad }
            NumberAnimation { target: logo; property: "kick"; to: 1; duration: 800; easing.type: Easing.OutElastic; easing.amplitude: 1.1; easing.period: 0.35 }
        }
        NumberAnimation { id: flash; target: logo; property: "flash"; from: 0.8; to: 0; duration: 600; easing.type: Easing.OutQuad }
        MouseArea {         // drag it and it springs back
            id: drag
            property real dx: 0
            property real dy: 0
            property point grab
            property bool far: false
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: containsMouse ? Qt.PointingHandCursor : Qt.ArrowCursor
            containmentMask: QtObject { function contains(point: point): bool { const p = point; return Math.hypot(p.x - logo.width / 2, p.y - logo.height / 2) < logo.width / 2; } }
            onPressed: m => { grab = mapToItem(stage, m.x, m.y); far = false; spring.stop(); stage.forceActiveFocus(); }
            onPositionChanged: m => {
                const p = mapToItem(stage, m.x, m.y);
                ground.moved(p.x, p.y);
                if (!pressed) return;
                const x = p.x - grab.x, y = p.y - grab.y, l = Math.hypot(x, y);
                if (l > 14 * stage.u) far = true;
                if (far) { const s = Math.pow(l / stage.u, 0.72) * stage.u / l; dx = x * s; dy = y * s; }
            }
            onReleased: spring.restart()
            onEntered: if (stage.mode === "home") link.sound("hover", 0)
            onClicked: m => {
                if (far) return;
                ripple.restart(); flash.restart(); kicker.restart(); sparks.burst(14, 0.7);
                if (stage.mode === "home") { link.sound("hit", 2); stage.mode = "menu"; stage.idleSince = Date.now(); }
                else if (stage.mode === "menu") buttons.press(0);
                else stage.back();
            }
            Item {
                id: press
                property real grow: drag.pressed ? 0.94 : drag.containsMouse ? 1.06 : 1
                Behavior on grow { NumberAnimation { duration: drag.pressed ? 120 : 520; easing.type: drag.pressed ? Easing.OutQuad : Easing.OutElastic } }
            }
        }
        ParallelAnimation {
            id: spring
            NumberAnimation { target: drag; property: "dx"; to: 0; duration: 900; easing.type: Easing.OutElastic }
            NumberAnimation { target: drag; property: "dy"; to: 0; duration: 900; easing.type: Easing.OutElastic }
        }
    }

    // ------------------------------------------------------------------ the player card, top left
    Card {
        x: stage.usable.x + 34 * stage.u; y: stage.usable.y + 34 * stage.u
        look: look; link: link; u: stage.u
        shown: stage.mode === "home" || stage.mode === "menu"
        onOpen: { stage.forceActiveFocus(); stage.run("users"); }
    }

    // ------------------------------------------------------------------ now playing, top right
    Item {
        id: tag
        width: Math.min(760 * stage.u, Math.max(title.implicitWidth, artist.implicitWidth) + 190 * stage.u); height: 104 * stage.u
        x: stage.usable.x + stage.usable.width - (stage.np && stage.mode === "home" ? width - 30 * stage.u : -40 * stage.u)
        y: stage.usable.y + 34 * stage.u
        Behavior on x { NumberAnimation { duration: 600; easing.type: Easing.OutExpo } }
        readonly property string song: stage.np ? stage.np.title + "\n" + stage.np.artist : ""
        property real away: 0
        onSongChanged: if (song !== "") { away = 1; arriving.restart(); }
        NumberAnimation { id: arriving; target: tag; property: "away"; to: 0; duration: 750; easing.type: Easing.OutExpo }
        transform: Translate { x: tag.away * (tag.width + 60 * stage.u) }
        Slant { anchors.fill: parent; radius: 12 * stage.u; color: look.c.accent }
        Slant { x: 9 * stage.u; width: parent.width; height: parent.height; radius: 12 * stage.u; color: look.c.b6 }
        HoverHandler { id: tagHover }
        Rectangle {         // the whole song, while the pointer is on the bar
            id: groove
            x: 40 * stage.u; width: parent.width - 110 * stage.u
            height: (seek.containsMouse ? 8 : 4) * stage.u; radius: height / 2
            y: parent.height - 12 * stage.u - height / 2
            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            color: "white"
            opacity: seek.containsMouse ? 0.16 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            visible: progress.visible
        }
        Rectangle {         // how far into the song
            id: progress
            property real at: 0
            property bool quick: false          // a jump glides there, time passing is linear
            x: groove.x; y: groove.y
            width: groove.width * at; height: groove.height; radius: height / 2
            color: look.c.accent
            opacity: 0.85
            visible: !!stage.np && stage.np.len > 0
            Behavior on width { NumberAnimation { duration: progress.quick ? 320 : 1000; easing.type: progress.quick ? Easing.OutCubic : Easing.Linear } }
            Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: stage.mode === "home" && stage.playing && !stage.asleep; onTriggered: { progress.quick = false; progress.at = stage.np && stage.np.len ? Math.min(1, link.position() / stage.np.len) : 0; } }
        }
        Glyph { x: 44 * stage.u; anchors.verticalCenter: parent.verticalCenter; width: 34 * stage.u; name: tagArea.containsMouse ? (stage.playing ? "pause" : "play") : "music"; ink: String(look.c.accent) }
        Column {
            x: 100 * stage.u; width: parent.width - 160 * stage.u
            anchors.verticalCenter: parent.verticalCenter
            Text { id: title; width: parent.width; text: stage.np ? stage.np.title : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 700; pixelSize: 28 * stage.u } color: "white" }
            Text { id: artist; width: parent.width; text: stage.np ? stage.np.artist || stage.np.player : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: look.font; weight: 600; pixelSize: 21 * stage.u } color: look.c.dim }
        }
        MouseArea { id: tagArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: link.sound("hover", 1); onClicked: { stage.forceActiveFocus(); link.sound("select"); link.player("toggle"); } }
        MouseArea {         // click the bar to jump there
            id: seek
            x: groove.x - 10 * stage.u; width: groove.width + 20 * stage.u
            y: parent.height - 30 * stage.u; height: 30 * stage.u
            hoverEnabled: true
            enabled: progress.visible && !!stage.np && stage.np.seek
            cursorShape: Qt.PointingHandCursor
            onClicked: m => {
                stage.forceActiveFocus();
                const at = Math.max(0, Math.min(1, (m.x - 10 * stage.u) / groove.width));
                progress.quick = true; progress.at = at;
                link.player("seek", at * stage.np.len);
                link.sound("select", 2);
            }
        }
    }
    Item {          // osu!'s music controls under the song: they come down while the pointer is on it, or when a key is used
        id: deck
        readonly property var keys: [Qt.Key_Z, Qt.Key_X, Qt.Key_C, Qt.Key_V, Qt.Key_B]
        readonly property var buttons: [
            { icon: "prev", tip: "previous", run: () => link.player("prev") },
            { icon: stage.playing ? "pause" : "play", tip: stage.playing ? "pause" : "play", run: () => link.player("toggle") },
            { icon: "next", tip: "next", run: () => link.player("next") },
            { icon: "songs", tip: "all songs", run: () => stage.go("songs") }
        ]
        // Z previous, X play (from the start if it is playing), C pause, V stop, B next: the keys of osu!'s menu
        function key(k) {
            const i = keys.indexOf(k);
            if (i === 0) link.player("prev");
            else if (i === 1) { if (stage.playing && stage.np && stage.np.seek) link.player("seek", 0); else link.player("play"); }
            else if (i === 2) link.player("toggle");
            else if (i === 3) link.player("stop");
            else link.player("next");
            link.sound("hover", i);
            lit = [0, 1, 1, 1, 2][i];
            linger.restart();
            const b = row.itemAt(lit);
            if (b) b.pop();
        }
        property int lit: -1
        readonly property bool hovered: tagHover.hovered || deckHover.hovered
        readonly property bool out: stage.mode === "home" && !!stage.np && (hovered || linger.running)
        onOutChanged: if (!out) lit = -1
        onHoveredChanged: linger.restart()          // a moment to get from the song down to the buttons
        Timer { id: linger; interval: 900 }
        x: stage.usable.x + stage.usable.width - width - 38 * stage.u
        y: tag.y + tag.height + 12 * stage.u
        width: 4 * 76 * stage.u; height: 56 * stage.u
        HoverHandler { id: deckHover; enabled: deck.out }
        Repeater {
            id: row
            model: 4            // not the list itself: it changes with play and pause, and a new list would rebuild the buttons
            MouseArea {
                id: knob
                required property int index
                readonly property var modelData: deck.buttons[index]
                property real open: 0
                readonly property bool out: deck.out
                onOutChanged: { coming.stop(); going.stop(); (out ? coming : going).restart(); }
                SequentialAnimation {
                    id: coming
                    PauseAnimation { duration: knob.index * 45 }
                    NumberAnimation { target: knob; property: "open"; to: 1; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
                }
                NumberAnimation { id: going; target: knob; property: "open"; to: 0; duration: 200; easing.type: Easing.InCubic }
                function pop() { popping.restart(); }
                x: index * 76 * stage.u
                width: 68 * stage.u; height: deck.height
                visible: open > 0.01
                enabled: deck.out
                opacity: Math.min(1, open)
                transform: Translate { y: -(1 - knob.open) * 40 * stage.u }
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.name: modelData.tip
                Accessible.role: Accessible.Button
                property real kick: 0
                scale: (pressed ? 0.9 : containsMouse ? 1.1 : 1) + kick * 0.18
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                SequentialAnimation {
                    id: popping
                    NumberAnimation { target: knob; property: "kick"; to: 1; duration: 70; easing.type: Easing.OutQuad }
                    NumberAnimation { target: knob; property: "kick"; to: 0; duration: 420; easing.type: Easing.OutElastic }
                }
                onEntered: link.sound("hover", index + 3)
                onClicked: { stage.forceActiveFocus(); modelData.run(); link.sound("select", index); pop(); }
                Slant {
                    anchors.fill: parent
                    radius: 10 * stage.u
                    color: knob.containsMouse || deck.lit === knob.index ? look.c.accent : look.c.b6
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
                Glyph {
                    anchors.centerIn: parent
                    width: 26 * stage.u
                    name: knob.modelData.icon
                    ink: knob.containsMouse || deck.lit === knob.index ? "#1a1420" : "#ffffff"
                }
            }
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.usable.y + stage.usable.height - 60 * stage.u
        text: clock.now.toLocaleDateString(Qt.locale(), "dddd d MMMM").toLowerCase()
        font { family: look.font; weight: 700; pixelSize: 25 * stage.u }
        color: "white"
        style: Text.Outline; styleColor: "#28000000"
        opacity: stage.mode === "home" ? 0.85 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // ------------------------------------------------------------------ songs
    SongSelect {
        id: songs
        property var rows: []               // {t, a, len, src} from the music folders, {t, a, src, art, icon, when, j} from other apps
        property bool mpv: true
        property var arts: ({})             // pictures of our own songs, as the daemon finds them: i -> {art, wide}
        property var asked: ({})
        function got(m) { const a = Object.assign({}, arts); a[m.i] = m; arts = a; }
        property string group: ""           // "" for everything, else a source
        readonly property var groups: {
            const n = {}, order = [];
            for (const r of rows) { if (!(r.src in n)) { n[r.src] = 0; order.push(r.src); } n[r.src]++; }
            return order.length > 1 ? [{ name: "", count: rows.length }].concat(order.map(k => ({ name: k, count: n[k] }))) : [];
        }
        function fill(m) {
            const out = m.tracks.map((t, i) => ({ t: t[0], a: t[1], len: t[2], src: t[3] || "Music", i: i }));
            (m.away || []).forEach((x, j) => out.push({ t: x[0], a: x[1], src: x[2] || "elsewhere", art: x[3], icon: x[4], when: x[5], j: j }));
            rows = out; mpv = m.mpv; arts = {}; asked = {};
            if (group && !out.some(r => r.src === group)) group = "";
            filter();
        }
        function filter() {
            const q = text.toLowerCase().split(/\s+/).filter(Boolean), out = [];
            for (let i = 0; i < rows.length; ++i) {
                const r = rows[i], hay = (r.t + " " + r.a + " " + r.src).toLowerCase();
                if ((!group || r.src === group) && q.every(w => hay.includes(w))) out.push(i);
            }
            model = out;
        }
        function pick(g) { if (g === group) return; group = g; link.sound("select", groups.findIndex(x => x.name === g)); filter(); reset(); }
        function play(row) {
            const r = rows[model[row]];
            if (!r) return;
            link.send(r.j !== undefined ? { c: "away", j: r.j } : { c: "track", i: r.i });
            link.sound("launch"); stage.idleSince = Date.now();
        }
        function ago(t) {
            const s = Date.now() / 1000 - t;
            return !t ? "" : s < 3600 ? Math.max(1, Math.round(s / 60)) + " min ago" : s < 86400 ? Math.round(s / 3600) + " h ago" : Math.round(s / 86400) + " days ago";
        }
        x: stage.usable.x; y: stage.usable.y; width: stage.usable.width; height: stage.usable.height
        look: look; link: link
        shown: stage.mode === "songs"
        enabled: shown
        visible: shown || fading.running
        onShownChanged: if (shown) { text = ""; input.forceActiveFocus(); } else fading.restart()
        Timer { id: fading; interval: 700 }
        hint: groups.length ? "Tab: next source · F2: random song" : "F2 for a random song"
        note: rows.length + (rows.length === 1 ? " song" : " songs")
        empty: !mpv ? "Install mpv to play songs from your Music folder." : text ? "No song matches “" + text + "”." : "Your Music folder is empty. Put some songs in it, or add other folders in ~/.config/plectrum/band.conf."
        describe: (m, i) => {
            const r = rows[m.modelData] || { t: "", a: "", src: "" }, away = r.j !== undefined, np = stage.np, facts = [];
            const on = !!np && (away ? !np.ours : np.ours) && np.title === r.t;
            if (r.len) facts.push(["length", Math.floor(r.len / 60) + ":" + String(r.len % 60).padStart(2, "0")]);
            if (r.src !== "Music") facts.push([away ? "plays in" : "from", r.src]);
            if (away && r.when) facts.push(["played", ago(r.when)]);
            const pic = away ? null : arts[r.i], map = pic && pic.map;
            if (map && map.by) facts.push(["mapped by", map.by]);
            if (map && map.bpm.length) facts.push(["tempo", (map.bpm[0] === map.bpm[1] ? map.bpm[0] : map.bpm[0] + "–" + map.bpm[1]) + " BPM"]);
            else if (on && clock.bpm > 0) facts.push(["tempo", Math.round(clock.bpm) + " BPM"]);
            if (on && np.key) facts.push(["key", np.key]);
            if (map && map.maps.length) {           // the hardest difficulty's numbers, as bars like osu!'s
                const top = map.maps[map.maps.length - 1], mode = top[1], stat = (name, v) => [name, String(Math.round(v * 10) / 10), v / 10];
                facts.push(["difficulty", top[0] + (map.maps.length > 1 ? ", hardest of " + map.maps.length : "")]);
                if (mode) facts.push(["mode", ["osu!", "osu!taiko", "osu!catch", "osu!mania"][mode] || "osu!"]);
                if (mode === 3) facts.push(["keys", String(top[2]), top[2] / 10]);
                else if (mode !== 1) facts.push(stat("circle size", top[2]));
                facts.push(stat("HP drain", top[3]), stat("accuracy", top[4]));
                if (mode === 0 || mode === 2) facts.push(stat("approach rate", top[5]));
            }
            if (!away && r.i !== undefined && !asked[r.i]) { asked[r.i] = true; link.send({ c: "art", i: r.i }); }    // the rows on screen ask for theirs
            return { title: r.t, sub: r.a, on: on, icon: away ? r.icon : "", thumb: away ? r.art || "" : pic ? pic.art : "", tag: on ? (stage.playing ? "now playing" : "paused") : "",
                     art: on && np.art ? np.art : away ? r.art || "" : pic ? pic.art : "", wide: on && np.art ? !!np.wide : !!pic && pic.wide, facts: facts };
        }
        extras: Repeater {
            model: songs.groups
            MouseArea {
                id: pill
                required property var modelData
                required property int index
                readonly property bool on: songs.group === modelData.name
                width: label.implicitWidth + 34 * stage.u; height: 46 * stage.u
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                scale: pressed ? 0.94 : containsMouse ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                onEntered: link.sound("hover", index + 2)
                onClicked: songs.pick(modelData.name)
                Rectangle {
                    anchors.fill: parent; radius: height / 2
                    color: pill.on ? look.c.accent : pill.containsMouse ? look.c.b3 : look.c.b4
                    Behavior on color { ColorAnimation { duration: 160 } }
                }
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: (pill.modelData.name || "all") + "  " + pill.modelData.count
                    textFormat: Text.PlainText
                    font { family: look.font; weight: 700; pixelSize: 21 * stage.u }
                    color: pill.on ? "#1a1420" : "white"
                }
            }
        }
        onTyped: { filter(); stage.idleSince = Date.now(); }
        onLaunched: row => play(row)
        onRandomised: play(list.currentIndex)
        onClosed: stage.back()
        onKeyed: e => {
            if (e.key === Qt.Key_Escape) stage.back();
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && list.count) play(Math.max(0, list.currentIndex));
            else if ((e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) && groups.length) {
                const at = groups.findIndex(x => x.name === group), n = groups.length;
                pick(groups[(at + (e.key === Qt.Key_Tab ? 1 : n - 1)) % n].name);
            }
            else return;
            e.accepted = true;
        }
    }

    Leave {
        x: stage.usable.x; y: stage.usable.y; width: stage.usable.width; height: stage.usable.height
        look: look; link: link; u: stage.u; k: stage.k
        shown: stage.mode === "leave"
        onStay: stage.back()
        onPlain: what => { session[what](); stage.mode = "home"; }
        onConfirmed: what => exit.start(what)
    }
    Settings {
        id: settings
        x: shown ? stage.usable.x : stage.usable.x - width - 20
        y: stage.usable.y; height: stage.usable.height
        look: look; link: link; u: stage.u
        shown: stage.mode === "settings"
        ownWallpaper: stage.ownWallpaper; hour12: stage.hour12; trail: stage.trail
        onTouched: stage.idleSince = Date.now()
        onConfigure: (key, value) => stage.configure(key, value)
        onSystem: { stage.run("settings"); stage.mode = "home"; }
    }
    readonly property alias picker: settings.picker

    // ------------------------------------------------------------------ small things on top
    Repeater {          // the skin's cursor trail, while the pointer is over the desktop
        id: tail
        readonly property var art: stage.trail && link.config.skin_cursor !== false ? look.pic("trail") : null
        property int next: 0
        property point last: Qt.point(-1, -1)
        function add(x, y) {
            if (!art) return;
            const d = Math.hypot(x - last.x, y - last.y), gap = 7 * stage.u;
            if (last.x >= 0 && d < 400)
                for (let s = gap; s <= d; s += gap * Math.max(1, d / gap / 14)) itemAt(next = (next + 1) % count)?.show(last.x + (x - last.x) * s / d, last.y + (y - last.y) * s / d);
            if (d >= gap || last.x < 0) last = Qt.point(x, y);
        }
        model: art ? 90 : 0
        Image {
            id: puff
            function show(px, py) { x = px - width / 2; y = py - height / 2; fade.restart(); }
            width: Math.min(90, tail.art ? tail.art.w * 0.62 : 0) * stage.u; height: tail.art ? width * tail.art.h / tail.art.w : 0
            source: tail.art ? tail.art.src : ""
            opacity: 0; visible: opacity > 0
            mipmap: true
            NumberAnimation { id: fade; target: puff; property: "opacity"; from: 0.75; to: 0; duration: 220 }
        }
    }
    Repeater {          // rings where somebody clicked the desktop
        id: rings
        property int next: 0
        function at(x, y) { const r = itemAt(next); next = (next + 1) % count; if (r) r.show(x, y); }
        model: 6
        Rectangle {
            id: ring
            function show(px, py) { x = px - width / 2; y = py - height / 2; go.restart(); }
            width: 64 * stage.u; height: width; radius: width / 2
            color: "transparent"
            border { width: 3 * stage.u; color: look.c.accent }
            opacity: 0; visible: opacity > 0
            ParallelAnimation {
                id: go
                NumberAnimation { target: ring; property: "scale"; from: 0.3; to: 1.3; duration: 450; easing.type: Easing.OutCubic }
                NumberAnimation { target: ring; property: "opacity"; from: 0.9; to: 0; duration: 450; easing.type: Easing.OutQuad }
            }
        }
    }
    Volume {
        id: meters
        anchors.fill: parent
        look: look; link: link; u: stage.u
        allowed: stage.mode === "home" || stage.mode === "menu"
    }
    Item {
        id: toast
        property bool waiting: false
        function say(text, wait) { if (text) words.text = text; waiting = wait; up = text !== ""; if (text && !wait) hide.restart(); else hide.stop(); }
        property bool up: false
        Timer { id: hide; interval: 6000; onTriggered: toast.up = false }
        anchors.horizontalCenter: parent.horizontalCenter
        y: up ? stage.usable.y + stage.usable.height - 150 * stage.u : stage.height + 20
        width: words.implicitWidth + 110 * stage.u; height: 70 * stage.u
        Behavior on y { NumberAnimation { duration: 500; easing.type: Easing.OutExpo } }
        Slant { anchors.fill: parent; radius: 12 * stage.u; color: look.c.accent }
        Slant { x: 8 * stage.u; width: parent.width - x; height: parent.height; radius: 12 * stage.u; color: look.c.b5 }
        Text { id: words; anchors.centerIn: parent; textFormat: Text.PlainText; font { family: look.font; weight: 700; pixelSize: 26 * stage.u } color: "white" }
    }
    Rectangle { id: curtain; anchors.fill: parent; color: "black"; opacity: 0; visible: opacity > 0 }
}
