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
    // where this screen is, when there are more: the other screens show songs, a leaderboard or the visualiser (Side.qml)
    property string screenName: ""
    property int screenIndex: 0
    property point origin: Qt.point(0, 0)   // its top left on the whole desktop
    property size desktop: Qt.size(width, height)
    property point desk: Qt.point(0, 0)     // the virtual desktop you are on: column and row, and how many of them there are
    property size desks: Qt.size(1, 1)
    property bool many: false
    property string dimmedBy: ""            // a menu is up on another screen: this one dims

    property string mode: "home"            // home, menu, leave, songs, settings
    property string from: "home"
    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property real k: height / 768  // one osu! pixel
    readonly property var np: link.np
    readonly property bool playing: !!np && np.playing
    readonly property var mods: link.config.mods || []
    readonly property bool relax: mods.indexOf("RX") >= 0      // the Relax mod: calmer motion
    readonly property var lookNow: look
    readonly property var linkNow: link
    readonly property QtObject ui: QtObject { readonly property var look: stage.lookNow; readonly property var link: stage.linkNow; readonly property real u: stage.u }    // for the shared buttons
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

    // the skin the desktop wears. A new one does not come all at once: Wash.qml spreads it from where you clicked
    property var worn: null
    property Item wash: null
    property point washFrom: middle
    readonly property bool dressing: photo.status === Image.Loading
    HoverHandler { id: hand }
    function wear(l) {
        if (!worn || !l || !wash || asleep || !visible || link.config.wave === false) { worn = l; return; }
        wash.start(() => { stage.worn = l; wash.tint = look.c.accent; }, washFrom, middle, dressed);
        washFrom = Qt.binding(() => middle);
    }
    Look { id: look; skin: stage.worn }
    Link {
        id: link
        onLookChanged: stage.wear(link.look)
        frames: !stage.asleep && stage.visible
        onFrame: f => {
            const b = f.q ? -1 : f.b / 1000;
            if (b >= 0 && stage.beat >= 0 && b < stage.beat - 0.5) stage.onBeat(f);      // the beat came round again
            stage.beat = b;
            stage.kiai = !!f.k;
            if (f.q) return;
            if (f.m) bars.feed(f.m);
            if (f.p / 100 > stage.pulse + 0.35 && !stage.relax) {
                ripple.restart();
                if (stage.mode === "home" || stage.mode === "menu") sparks.burst(3 + Math.round(f.p / 100 * 6), f.p / 100);
            }
            stage.pulse = Math.max(stage.pulse, f.p / 100);
            clock.bpm = f.s;
        }
        onMessage: m => {
            if (m.t === "lib") songs.fill(m);
            else if (m.t === "skinning") {
                if (m.on && hand.hovered) stage.washFrom = hand.point.position;
                toast.say(m.on ? m.text || "Changing skin…" : m.error || "", m.on);
            }
            else if (m.t === "tryon") fitting.take(m);
            else if (m.t === "look") { if (!stage.wash || !stage.wash.busy) stage.dressed(); }
            else if (m.t === "art") songs.got(m);
            else if (m.t === "goto" && (m.screen ? m.screen === stage.screenName : stage.screenIndex <= 0)) { stage.go("settings"); settings.show(m.at); }
            else if (m.t === "dim") {
                if (m.on && m.screen !== stage.screenName) stage.dimmedBy = m.screen || "?";
                else if (!m.on && (m.screen || "?") === stage.dimmedBy) stage.dimmedBy = "";
            }
        }
        onOnlineChanged: if (online) {
            if (stage.screenIndex > 0) send({ c: "panel", screen: stage.screenIndex, name: stage.screenName });
            send({ c: "screen", no: stage.screenIndex, name: stage.screenName, role: "main", conf: {} });     // for the settings' list of screens
            settled.restart();
        }
    }
    // the loading and the lock screen put their circle where this one is at rest
    readonly property var place: ({ name: screenName, at: [middle.x / width, middle.y / height, 500 * u / height], h12: hour12, own: ownWallpaper })
    onPlaceChanged: settled.restart()
    Timer { id: settled; interval: 1500; onTriggered: if (link.online && stage.width > 0) link.send(Object.assign({ c: "place" }, stage.place)) }
    // to another virtual desktop: the triangles move along behind the windows, and the circle takes a knock but stays
    Travel {
        id: travel
        on: link.config.glide !== false
        desk: stage.desk; desks: stage.desks
        onWent: (dx, dy) => { if (stage.relax) return; nudge.toX = -42 * dx * stage.u; nudge.toY = -42 * dy * stage.u; nudge.restart(); }
    }
    // osu!'s main menu on every beat: the circle gives a little, the screen's edges flash once a bar (every beat in kiai,
    // left and right in turn), and in kiai the circle lights up and throws triangles
    function onBeat(f) {
        if (!playing) return;
        const meter = f.a || 4, n = f.n !== undefined ? f.n : (beatNo + 1) % meter;
        const length = f.l || (f.s > 0 ? 60000 / f.s : 500), amp = Math.max(0.7, Math.min(1, f.e / 50));
        beatNo = n;
        logo.thump(amp, length);
        if (mode === "songs" || relax) return;
        if (kiai ? n % 2 === 0 : n === 0) edges.flash(0, amp, length);
        if (kiai ? n % 2 === 1 : n === 0) edges.flash(1, amp, length);
        if (kiai && (mode === "home" || mode === "menu")) { logo.shine(amp, length); sparks.burst(2 + Math.round(amp * 3), 0.35 + amp * 0.3); }
    }
    function dressed() {
        if (toast.waiting) { flash.restart(); ripple.restart(); knock.restart(); link.sound("welcome"); }
        toast.waiting = false;
    }
    Sessions.SessionManagement { id: session }
    // the leave screen dims the other screens; the triangle clock goes to them, so the triangles move as one
    readonly property bool leaving: mode === "leave" || mode === "bye"
    readonly property bool covering: leaving
    onCoveringChanged: if (many) link.send({ c: "dim", on: covering, screen: screenName })
    Timer {
        interval: 1000; repeat: true
        running: stage.many && motor.running && link.online
        onTriggered: link.send({ c: "clock", v: stage.time, screen: stage.screenName })
    }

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
    // a held button on the leave screen: first the results of the day, unless the settings say to go at once
    function part(what) {
        const say = ({ requestLogout: "Log out", requestReboot: "Restart", requestShutdown: "Shut down" })[what];
        if (link.config.results === false || !say) { exit.start(what); return; }
        bye.acts = [{ id: what, text: say }];
        go("bye");
    }
    Timer { id: home; interval: 420; onTriggered: if (stage.mode === "menu") stage.mode = "home" }
    Timer {         // drift back home when nobody is there
        interval: 1000; repeat: true; running: stage.mode !== "home"
        onTriggered: if (Date.now() - stage.idleSince > (stage.mode === "menu" || stage.mode === "leave" ? 20000 : 120000)) stage.go("home")
    }
    focus: true
    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape && mode !== "home") back();
        else if (mode === "bye" && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !e.isAutoRepeat) bye.enter();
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
        Field { anchors.fill: parent; visible: !photo.ready && beatmap.cover < 1; look: look; unit: stage.u; time: stage.time; pulse: stage.pulse; origin: Qt.point(stage.origin.x + travel.x * 134, stage.origin.y + travel.y * 134) }
        Image {
            id: photo
            readonly property bool ready: status === Image.Ready && String(source) !== ""
            readonly property real zoom: travel.many ? 0.05 : 0.02       // room to move with the pointer (0.02), and with the virtual desktops
            x: (parent.width - width) / 2 + stage.lean.x * parent.width * 0.01 - travel.acrossX * parent.width * 0.015
            y: (parent.height - height) / 2 + stage.lean.y * parent.height * 0.01 - travel.acrossY * parent.height * 0.015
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
        opacity: ({ home: beatmap.ready && !stage.ownWallpaper ? 0.3 : photo.ready || stage.ownWallpaper ? 0.12 : 0, menu: 0.3, songs: 0.62, leave: 0.72, bye: 0.3, settings: 0.3 })[stage.mode]
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }
    Edges {
        id: edges
        anchors.fill: parent
        look: look; u: stage.u; kiai: stage.kiai
        loose: stage.playing && stage.beat < 0 && stage.mode !== "songs" ? Math.min(0.5, stage.pulse * stage.pulse * 0.5) : 0
        leftOuter: stage.origin.x < 1
        rightOuter: stage.origin.x + stage.width > stage.desktop.width - 1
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
        readonly property string song: "application/x-plectrum-song"
        onEntered: d => {
            if (d.formats.indexOf(song) >= 0) { d.accept(Qt.CopyAction); return; }      // the song, back from another screen
            const ok = d.hasUrls && d.urls.some(x => /\.(osk)$/i.test(x)); d.accepted = ok; if (ok) toast.say("Drop it to wear this skin", true);
        }
        onExited: toast.say("", false)
        onDropped: d => {
            if (d.formats.indexOf(song) >= 0) { d.accept(Qt.CopyAction); link.send({ c: "song", screen: stage.screenName }); return; }
            const f = d.urls.find(x => /\.osk$/i.test(x)); if (f) { d.accept(Qt.CopyAction); link.send({ c: "skin", id: decodeURIComponent(String(f).replace(/^file:\/\//, "")) }); }
        }
    }

    // triangles off the circle, behind the menu bar
    Sparks {
        id: sparks
        anchors.fill: parent
        centre: Qt.point(logo.x + logo.width / 2, logo.y + logo.height / 2)
        radius: logo.width * logo.beating / 2
        unit: stage.u
        colours: ["#ffffff"].concat(look.c.combo)
        visible: logo.visible
    }

    // ------------------------------------------------------------------ the menu bar, in the proportions of osu!'s: 135 high, 189 a button, a circle of 318
    Rectangle {
        id: strip
        property real open: stage.mode === "menu" ? 1 : 0
        Behavior on open { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }
        y: Math.round(stage.middle.y - height / 2)
        width: parent.width; height: Math.round(135 * stage.u * open)
        visible: open > 0.01
        color: "#323232"
    }
    Item {
        id: buttons
        readonly property var items: [
            { text: "apps", icon: "lineApps", run: () => stage.run("apps") },
            { text: "files", icon: "lineFolder", run: () => stage.run("files") },
            { text: "web", icon: "lineGlobe", run: () => stage.run("web") },
            { text: "music", icon: "lineMusic", stay: true, run: () => stage.go("songs") },
            { text: "leave", icon: "linePower", stay: true, run: () => stage.go("leave") },
            { text: "settings", icon: "lineGear", stay: true, run: () => stage.go("settings") }
        ]
        function press(i) {
            const it = items[i];
            link.sound("menuclick", i);
            if (it.stay) { it.run(); return; }
            burst.fire(i);
            it.run();
            home.restart();
        }
        y: Math.round(stage.middle.y - height / 2)
        width: parent.width; height: Math.round(135 * stage.u)
        visible: strip.open > 0.01
        opacity: strip.open

        readonly property real pitch: 189 * stage.u                    // one button
        readonly property real seam: logo.menuX + 140 * stage.u       // where the buttons slide out from behind the circle
        Row {
            x: buttons.seam
            Repeater { model: 5; MenuButton { required property int index; number: index; tone: look.menu[index] } }
        }
        MenuButton {
            number: 5; tone: "#555555"; first: true
            x: logo.menuX - 145 * stage.u - width
        }
    }
    Slant {         // the pressed button bursts open
        id: burst
        function fire(i) { color = i < 5 ? look.menu[i] : "#555555"; x = buttons.seam + i * buttons.pitch; burstAnim.restart(); }
        width: buttons.pitch; height: buttons.height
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
        width: buttons.pitch * (containsMouse ? 1.43 : 1) * strip.open
        z: -number                      // each one lies on the next and reaches in under the one before, so nothing shows between them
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
        opacity: Math.min(1, arrive * 2)
        transform: Translate { x: (mb.first ? 1 : -1) * (1 - mb.arrive) * 150 * stage.u }
        SequentialAnimation {
            id: arriving
            PauseAnimation { duration: 30 + (mb.first ? 0 : mb.number) * 42 }
            NumberAnimation { target: mb; property: "arrive"; to: 1; duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        }
        onEntered: { link.sound("menuhover", number); bop.from = 0; }
        onPositionChanged: m => { const p = mapToItem(ground, m.x, m.y); ground.moved(p.x, p.y); }
        onClicked: buttons.press(number)
        readonly property real under: 30 * stage.u
        Slant {         // its shadow on the next one
            x: mb.first ? -width : parent.width - 1
            width: 9 * stage.u; height: parent.height
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: mb.first ? 1 : 0; color: "#48000000" }
                GradientStop { position: mb.first ? 0 : 1; color: "transparent" }
            }
        }
        Slant {
            x: mb.first ? 0 : -mb.under
            width: parent.width + mb.under; height: parent.height
            color: mb.tone
            Rectangle { anchors.fill: parent; color: "white"; antialiasing: true; opacity: mb.pressed ? 0.3 : mb.containsMouse ? 0.1 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
        }
        Glyph { x: pic.x; y: pic.y + 2 * stage.u; width: pic.width; name: pic.name; ink: "#000000"; opacity: 0.25; scale: pic.scale; rotation: pic.rotation }
        Glyph {
            id: pic
            // the icon hops in time: up on the beat, leaning left and right in turn
            property real t: 0
            readonly property real hop: mb.containsMouse ? Math.abs(Math.sin(t * Math.PI)) : 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: 42 * stage.u - hop * 13 * stage.u
            width: 47 * stage.u
            name: mb.it.icon
            scale: mb.containsMouse ? 1.14 : 1
            rotation: mb.containsMouse ? 10 * Math.cos(t * Math.PI) : 0
            Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutElastic } }
            NumberAnimation on t { id: bop; running: mb.containsMouse; from: 0; to: 2; loops: Animation.Infinite; duration: 2 * (clock.bpm > 0 && stage.playing ? 60000 / clock.bpm : 500) }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 * stage.u }
            text: mb.it.text
            font { family: look.font; weight: 600; pixelSize: 20 * stage.u }
            color: "white"
            Text { y: 1.5 * stage.u; z: -1; text: parent.text; font: parent.font; color: "black"; opacity: 0.25 }
        }
    }

    // ------------------------------------------------------------------ the circle
    Rectangle {     // some skins' circles are see-through: this keeps the ends of the buttons behind it out of sight
        anchors.centerIn: logo
        width: logo.width * 0.9; height: width; radius: width / 2
        scale: logo.beating * press.grow * logo.kick
        color: strip.color
        opacity: strip.open
        visible: logo.visible && strip.visible
    }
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
        // the settings' Visualiser section: colours, strength, or none at all
        colours: {
            const how = link.config.vis_colours, a = String(look.c.accent);
            if (how === "accent") return [a, Qt.lighter(a, 1.35).toString(), look.deepen(a, 0.62).toString(), "#ffffff"];
            if (how === "picture" && stage.np && stage.np.pal && stage.np.pal.length) return stage.np.pal;
            return look.c.combo;
        }
        strength: (stage.mode === "songs" || stage.leaving ? 0.1 : 0.34) * (stage.relax ? 0.6 : 1)
            * (({ calm: 0.6, normal: 1, wild: 1.6 })[link.config.vis_strength] || 1)
        Behavior on strength { NumberAnimation { duration: 400 } }
        opacity: logo.opacity
        visible: logo.visible && !still && link.config.vis_circle !== false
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
        readonly property real menuX: stage.usable.x + stage.usable.width * 0.5 - 376 * stage.u
        readonly property real beating: (1 - 0.035 * stage.pulse) * give
        readonly property bool aside: stage.mode === "songs" || stage.leaving
        property real cx: aside ? stage.usable.x + stage.usable.width - 130 * stage.u : stage.mode === "home" ? stage.middle.x : stage.mode === "settings" ? stage.middle.x + 300 * stage.u : menuX
        property real cy: aside ? stage.usable.y + stage.usable.height - 130 * stage.u : stage.middle.y
        property real size: (aside ? 190 : stage.mode === "menu" ? 318 : stage.mode === "settings" ? 400 : 500) * stage.u
        Behavior on cx { NumberAnimation { duration: 620; easing.type: Easing.OutExpo } }
        Behavior on cy { NumberAnimation { duration: 620; easing.type: Easing.OutExpo } }
        Behavior on size { NumberAnimation { duration: 700; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        look: look
        time: stage.time
        beat: stage.playing ? stage.beat : -1
        approaching: look.custom && stage.mode === "home"
        label: Qt.formatTime(clock.now, stage.hour12 ? "h:mm ap" : "hh:mm").replace(/ ?[ap]\.?m\.?$/i, "")
        property real nudgeX: 0
        property real nudgeY: 0
        x: cx - width / 2 + drag.dx + nudgeX + stage.lean.x * 5 * stage.u
        y: cy - height / 2 + drag.dy + nudgeY + stage.lean.y * 5 * stage.u
        SequentialAnimation {
            id: nudge
            property real toX
            property real toY
            ParallelAnimation {
                NumberAnimation { target: logo; property: "nudgeX"; to: nudge.toX; duration: 180; easing.type: Easing.OutCubic }
                NumberAnimation { target: logo; property: "nudgeY"; to: nudge.toY; duration: 180; easing.type: Easing.OutCubic }
            }
            ParallelAnimation {
                NumberAnimation { target: logo; property: "nudgeX"; to: 0; duration: 600; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
                NumberAnimation { target: logo; property: "nudgeY"; to: 0; duration: 600; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
            }
        }
        width: size
        visible: !stage.leaving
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
        SequentialAnimation {
            id: knock
            NumberAnimation { target: logo; property: "give"; to: 1.07; duration: 100; easing.type: Easing.OutQuad }
            NumberAnimation { target: logo; property: "give"; to: 1; duration: 500; easing { type: Easing.OutBack; overshoot: 1.3 } }
        }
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
        MouseArea {
            id: tagArea
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            drag.target: stage.many ? carry : null
            onEntered: link.sound("hover", 1)
            onPressed: m => { if (stage.many) { carry.Drag.hotSpot = Qt.point(m.x, m.y); tag.grabToImage(r => carry.Drag.imageSource = r.url); } }
            onClicked: { stage.forceActiveFocus(); link.sound("select"); link.player("toggle"); }
        }
        Item {      // drag the song onto another screen and it shows there, big
            id: carry
            Drag.active: tagArea.drag.active
            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction
            Drag.mimeData: ({ "application/x-plectrum-song": "now playing" })
            Drag.onDragFinished: { x = 0; y = 0; }
        }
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
        text: clock.now.toLocaleDateString(look.words, "dddd d MMMM").toLowerCase()
        font { family: look.font; weight: 700; pixelSize: 25 * stage.u }
        color: "white"
        style: Text.Outline; styleColor: "#28000000"
        opacity: stage.mode === "home" ? 0.85 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // ------------------------------------------------------------------ songs
    Songs {
        id: songs
        x: stage.usable.x; y: stage.usable.y; width: stage.usable.width; height: stage.usable.height
        look: look; link: link
        np: stage.np; playing: stage.playing; bpm: clock.bpm
        shown: stage.mode === "songs"
        onTouched: stage.idleSince = Date.now()
        onBack: stage.back()
    }

    Leave {
        x: stage.usable.x; y: stage.usable.y; width: stage.usable.width; height: stage.usable.height
        look: look; link: link; u: stage.u; k: stage.k
        shown: stage.mode === "leave"
        onStay: stage.back()
        onPlain: what => { session[what](); stage.mode = "home"; }
        onConfirmed: what => stage.part(what)
    }
    Farewell {
        id: bye
        x: stage.usable.x; y: stage.usable.y; width: stage.usable.width; height: stage.usable.height
        look: look; link: link; u: Math.min(stage.usable.width / 1920, stage.usable.height / 1080); calm: stage.relax; hour12: stage.hour12
        shown: stage.mode === "bye"
        onStay: stage.go("home")
        onPicked: what => { if (!exit.running) exit.start(what); }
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
    Trail {             // what follows the pointer over the desktop (the settings' Pointer tab)
        id: tail
        anchors.fill: parent
        look: look; u: stage.u; calm: stage.relax
        style: !stage.trail ? "off" : (link.config.trail || "skin") === "skin" && link.config.skin_cursor === false ? "off" : link.config.trail || "skin"
        length: link.config.trail_length || 5
    }
    Clicks {            // where somebody clicks the desktop
        id: rings
        anchors.fill: parent
        look: look; u: stage.u; calm: stage.relax
        style: link.config.clicks || "ring"
    }
    Row {               // the mods you wear, top middle, as osu! shows them
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.usable.y + 38 * stage.u
        spacing: 6 * stage.u
        opacity: stage.mode === "home" || stage.mode === "menu" ? 0.9 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 300 } }
        Repeater {
            model: stage.mods
            ModBadge {
                required property string modelData
                required property int index
                look: look; mod: modelData; size: 44 * stage.u
                rotation: -4 + (index % 2) * 8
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
    Item {          // trying a skin on: it goes back by itself unless you keep it
        id: fitting
        property int secsLeft: 0
        property string name: ""
        function take(m) {
            if (m.on) { name = m.name || ""; secsLeft = m.secs || 30; count.restart(); up = true; }
            else { up = false; count.stop(); if (m.kept) toast.say("Keeping it", false); }
        }
        property bool up: false
        Timer { id: count; interval: 1000; repeat: true; onTriggered: fitting.secsLeft = Math.max(0, fitting.secsLeft - 1) }
        anchors.horizontalCenter: parent.horizontalCenter
        y: up ? stage.usable.y + stage.usable.height - 170 * stage.u : stage.height + 20
        Behavior on y { NumberAnimation { duration: 500; easing.type: Easing.OutExpo } }
        width: fitRow.implicitWidth + 60 * stage.u; height: 92 * stage.u
        Slant { anchors.fill: parent; radius: 14 * stage.u; color: look.c.accent }
        Slant { x: 8 * stage.u; width: parent.width - x; height: parent.height; radius: 14 * stage.u; color: look.c.b5 }
        Row {
            id: fitRow
            anchors.centerIn: parent
            spacing: 16 * stage.u
            Text { anchors.verticalCenter: parent.verticalCenter; text: fitting.secsLeft; font { family: look.round; weight: 700; pixelSize: 40 * stage.u } color: look.c.accent }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Text { text: "Trying on"; font { family: look.font; weight: 600; pixelSize: 18 * stage.u } color: look.c.dim }
                Text { width: Math.min(implicitWidth, 420 * stage.u); elide: Text.ElideRight; textFormat: Text.PlainText; text: fitting.name; font { family: look.font; weight: 700; pixelSize: 24 * stage.u } color: "white" }
            }
            Pill { anchors.verticalCenter: parent.verticalCenter; ui: stage.ui; text: "Keep it"; strong: true; onClicked: link.send({ c: "keep" }) }
            Pill { anchors.verticalCenter: parent.verticalCenter; ui: stage.ui; text: "Take it off"; tone: 1; onClicked: link.send({ c: "untry" }) }
        }
    }
    Rectangle {     // a menu is up on another screen
        anchors.fill: parent
        color: "#0d0a14"
        opacity: stage.dimmedBy ? 0.6 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    Rectangle { id: curtain; anchors.fill: parent; color: "black"; opacity: 0; visible: opacity > 0 }
}
