import QtQuick
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami
import "shared"

// The overview on one screen. KWin makes these when it opens and throws them away when it closes.
FocusScope {
    id: page
    focus: true
    readonly property var fx: KWin.SceneView.effect
    readonly property var screen: KWin.SceneView.screen
    readonly property rect geo: screen ? Qt.rect(screen.geometry.x, screen.geometry.y, screen.geometry.width, screen.geometry.height) : Qt.rect(0, 0, width, height)
    readonly property real dpr: screen ? screen.devicePixelRatio : 1
    readonly property var look: fx.look
    readonly property var link: fx.link
    readonly property real u: Math.max(0.45, Math.min(width / 1920, height / 1080))
    readonly property int calm: Kirigami.Units.longDuration > 1 ? 1 : 0     // animations are switched off in KDE's settings
    readonly property var desktops: KWin.Workspace.desktops

    property bool settled: false        // the first cards have their places
    property real inn: 0                // the desktop darkens, the bars come in and the panels leave
    property var lineup: []             // the ids of the cards that show, in order
    property var counts: ({})           // how many windows each desktop has
    property int total: 0
    property bool mixed: false          // the cards are from more than one desktop, so each says which
    readonly property bool bare: settled && !fx.pages.some(p => p.lineup.length)     // no card on any screen
    property real dim: bare ? 0.96 : 0.9
    Behavior on dim { NumberAnimation { duration: 200 * page.calm } }
    property real foot: 62 * u
    readonly property real widest: 600 * u
    readonly property real shape: Math.max(0.46, Math.min(0.72, height / Math.max(1, width)))
    property point mouse: Qt.point(-1, -1)
    property int over: -1               // the desktop under a dragged card. desktops.length: the plus

    // ------------------------------------------------------------ opening and closing
    Component.onCompleted: { fx.pages = [...fx.pages, page]; Qt.callLater(begin); }
    Component.onDestruction: fx.pages = fx.pages.filter(p => p !== page)
    function begin() {
        arrange();
        settled = true;
        if (fx.pull >= 0) follow(); else go();
    }
    function go() {
        lineup.map(find).forEach((c, i) => { if (c) c.travel(fx.open ? 1 : 0, i); });
        for (let i = 0; i < cards.count; ++i) { const c = cards.itemAt(i); if (c && !lineup.includes(c.wid)) c.travel(fx.open ? 1 : 0, 0); }
        veil.stop();
        veil.to = fx.open ? 1 : 0; veil.duration = (fx.open ? 300 : 260) * calm;
        veil.start();
    }
    function follow() {
        veil.stop();
        inn = fx.pull;
        for (let i = 0; i < cards.count; ++i) { const c = cards.itemAt(i); if (c) c.lead(fx.pull); }
    }
    NumberAnimation { id: veil; target: page; property: "inn"; easing.type: Easing.OutCubic }
    Connections {
        target: page.fx
        function onOpenChanged() { if (page.settled && page.fx.pull < 0) Qt.callLater(page.go); }     // after KWin has raised the window
        function onPullChanged() { if (!page.settled) return; if (page.fx.pull >= 0) page.follow(); else Qt.callLater(page.go); }
    }

    // ------------------------------------------------------------ where the cards go
    function find(id) { for (let i = 0; i < cards.count; ++i) { const c = cards.itemAt(i); if (c && c.wid === id) return c; } return null; }
    function later() { if (settled) Qt.callLater(arrange); }
    function arrange() {
        const all = [], n = {};
        for (let i = 0; i < cards.count; ++i) { const c = cards.itemAt(i); if (c && c.fine) all.push(c); }
        all.sort((a, b) => a.desk - b.desk || a.age - b.age);
        for (const c of all) { c.tone = fx.toneOf(c.wid); for (const d of desktops) if (c.on(d)) n[d.id] = (n[d.id] || 0) + 1; }
        const some = all.filter(c => c.hit);
        counts = n; total = all.length;
        const places = grid(some.length), old = lineup, at = old.indexOf(fx.chosen);
        lineup = some.map(c => c.wid);
        if (at >= 0 && !lineup.includes(fx.chosen)) {       // it went, so the ring moves on to the one after it
            const near = old.slice(at + 1).concat(old.slice(0, at).reverse()).find(id => lineup.includes(id));
            if (near) fx.chosen = near;
        }
        mixed = some.some(c => c.desk !== some[0].desk);
        some.forEach((c, i) => c.put(places[i]));
        for (const c of all) if (!c.hit) c.reveal(0);
        fx.settle();
    }
    // as many columns as give the largest cards, all of them on the screen at once
    function grid(n) {
        const side = 64 * u, top = bar.y + bar.height + 34 * u, w = width - 2 * side, h = height - top - (76 + 34) * u;
        let best = { w: 0, s: 0 };
        for (const f of [62, 50, 40]) {
            for (let c = 1; c <= n; ++c) {
                const r = Math.ceil(n / c), gap = (n > 12 ? 24 : 32) * u;
                const cw = Math.min((w - (c - 1) * gap) / c, ((h - (r - 1) * gap) / r - f * u) / shape, widest);
                const s = cw * (1.06 - 0.06 * r);           // one row rather than two that are hardly larger
                if (s > best.s) best = { w: cw, s: s, c: c, r: r, gap: gap, f: f * u };
            }
            if (best.w > f * 4 * u) break;
        }
        if (n) foot = best.f;
        const out = [], cw = Math.max(60 * u, best.w), ch = cw * shape + foot, y0 = top + (h - best.r * ch - (best.r - 1) * best.gap) / 2;
        for (let i = 0; i < n; ++i) {
            const r = Math.floor(i / best.c), k = r === best.r - 1 ? n - r * best.c : best.c;     // the last row sits in the middle
            out.push(Qt.rect(Math.round((width - k * cw - (k - 1) * best.gap) / 2 + (i % best.c) * (cw + best.gap)), Math.round(y0 + r * (ch + best.gap)), Math.round(cw), Math.round(ch)));
        }
        return out;
    }
    onWidthChanged: later()
    onHeightChanged: later()
    onDesktopsChanged: { if (fx.only && !desktops.includes(fx.only)) fx.only = null; later(); }

    // ------------------------------------------------------------ choosing
    function moved(p) {                 // only a real mouse move counts, not a card passing under a resting pointer
        const far = mouse.x >= 0 && Math.abs(p.x - mouse.x) + Math.abs(p.y - mouse.y) > 2, first = mouse.x < 0;
        if (far || first) mouse = p;
        if (far && fx.activeView && fx.activeView.rootItem !== page) wake();
        return far;
    }
    function wake() { const v = fx.viewForScreen(screen); if (v) fx.activateView(v); field.forceActiveFocus(); }
    function choose(c) {
        if (!c || fx.chosen === c.wid) return;
        fx.chosen = c.wid;
        link.sound("rowhover", c.tone % 12);
    }
    function pick(c, p) {
        if (!c || !fx.open) return;
        const at = p || Qt.point(c.x + c.width / 2, c.y + c.height / 2);
        rings.at(at.x, at.y);
        fx.hide(c.client);
    }
    function shut(c) { if (c && c.client && c.client.closeable) { link.sound("back"); c.client.closeWindow(); } }
    function step(dx, dy) {
        const now = find(fx.chosen);
        if (!now) { choose(find(lineup[0])); return; }
        const a = now.slot, ax = a.x + a.width / 2, ay = a.y + a.height / 2;
        let best = null, far = 1e9;
        for (const id of lineup) {
            const c = find(id), b = c && c.slot;
            if (!b || c === now) continue;
            const x = b.x + b.width / 2 - ax, y = b.y + b.height / 2 - ay, along = x * dx + y * dy, off = Math.abs(x * dy) + Math.abs(y * dx);
            if (along < 4 || (dx && off > a.height * 0.6)) continue;
            const d = along + off * 2.2;
            if (d < far) { far = d; best = c; }
        }
        if (best) { choose(best); return; }
        // past the edge: the next screen, or the next row
        const v = fx.getView(dx > 0 ? Qt.RightEdge : dx < 0 ? Qt.LeftEdge : dy > 0 ? Qt.BottomEdge : Qt.TopEdge);
        if (v && v.rootItem && v.rootItem.lineup.length) { v.rootItem.wake(); v.rootItem.choose(v.rootItem.find(v.rootItem.lineup[dx < 0 || dy < 0 ? v.rootItem.lineup.length - 1 : 0])); return; }
        if (dx && lineup.length > 1) choose(find(lineup[(lineup.indexOf(now.wid) + dx + lineup.length) % lineup.length]));
    }
    function random() {
        if (lineup.length < 2) return;
        let id;
        do id = lineup[Math.floor(Math.random() * lineup.length)]; while (id === fx.chosen);
        fx.chosen = id;
        link.sound("select", 3);
    }
    function filter(dir) {
        const all = [null, ...desktops];
        if (all.length < 3) { step(dir, 0); return; }
        fx.only = all[(all.indexOf(fx.only) + dir + all.length) % all.length];
        link.sound("hover", all.indexOf(fx.only));
    }
    function press(e) {
        const back = e.modifiers & Qt.ShiftModifier;
        if (e.key === Qt.Key_Escape) { if (fx.query) fx.query = ""; else fx.hide(null); }
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { const p = fx.pages.find(p => p.find(fx.chosen)); if (p) p.pick(p.find(fx.chosen)); }
        else if (e.key === Qt.Key_Left) step(-1, 0);
        else if (e.key === Qt.Key_Right) step(1, 0);
        else if (e.key === Qt.Key_Up) step(0, -1);
        else if (e.key === Qt.Key_Down) step(0, 1);
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) filter(e.key === Qt.Key_Backtab || back ? -1 : 1);
        else if (e.key === Qt.Key_F2) random();
        else if (e.key === Qt.Key_Delete) shut(fx.find(fx.chosen));
        else if (e.modifiers & Qt.MetaModifier) fx.key(e.key | e.modifiers);
        else return;
        e.accepted = true;
    }

    // ------------------------------------------------------------ dragging a card
    function haul(c, p) {
        if (over !== target(p)) { over = target(p); if (over >= 0) link.sound("hover", over); }
        fx.haul = { client: c.client, tone: c.tone, x: geo.x + p.x, y: geo.y + p.y, from: page };
    }
    function target(p) {
        for (let i = 0; i < pills.count; ++i) { const it = pills.itemAt(i), q = it.mapFromItem(page, p.x, p.y); if (it.contains(q)) return i; }
        return plus.contains(plus.mapFromItem(page, p.x, p.y)) ? desktops.length : -1;
    }
    function drop(c, p) {
        const to = over, w = c.client;
        over = -1; fx.haul = null;
        c.release();
        if (!p || !w) return;
        if (to >= 0) {
            if (to === desktops.length) KWin.Workspace.createDesktop(to, "");
            const d = KWin.Workspace.desktops[to];
            if (!d) return;
            w.desktops = [d];
            hits.at(p.x, p.y);
            link.sound("hit", 0);
            later();
            return;
        }
        const s = KWin.Workspace.screenAt(Qt.point(geo.x + p.x, geo.y + p.y));
        if (s && screen && s.name !== screen.name) { KWin.Workspace.sendClientToScreen(w, s); link.sound("hit", 0); }
    }

    // ------------------------------------------------------------ what is behind
    KWin.DesktopBackground { anchors.fill: parent; activity: KWin.Workspace.currentActivity; desktop: KWin.Workspace.currentDesktop; outputName: page.screen ? page.screen.name : "" }
    Rectangle { anchors.fill: parent; color: page.look.c.b6; opacity: page.dim * page.inn }
    Field {
        anchors.fill: parent
        look: page.look; unit: page.u; origin: Qt.point(page.geo.x, page.geo.y)
        opacity: 0.2 * page.inn
        visible: opacity > 0
        NumberAnimation on time { from: 0; to: 3600; duration: 3600000; running: page.calm === 1 }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPositionChanged: m => page.moved(Qt.point(m.x, m.y))
        onClicked: page.fx.hide(null)
    }
    Repeater {                          // the panels
        model: KWin.WindowFilterModel { activity: KWin.Workspace.currentActivity; screenName: page.screen ? page.screen.name : ""; windowModel: KWin.WindowModel {} windowType: KWin.WindowFilterModel.Dock }
        KWin.WindowThumbnail {
            required property var model
            readonly property var dock: model.window
            visible: !!dock && !dock.hidden && opacity > 0
            opacity: 1 - page.inn
            wId: dock ? dock.internalId : ""
            x: dock ? dock.x - page.geo.x : 0; y: dock ? dock.y - page.geo.y : 0
            width: dock ? dock.width : 0; height: dock ? dock.height : 0
            z: 1500
        }
    }

    // ------------------------------------------------------------ the cards
    Repeater {
        id: cards
        model: KWin.WindowFilterModel { activity: KWin.Workspace.currentActivity; screenName: page.screen ? page.screen.name : ""; windowModel: KWin.WindowModel {} windowType: KWin.WindowFilterModel.Normal | KWin.WindowFilterModel.Dialog }
        onItemAdded: (i, it) => { page.later(); if (page.settled) it.travel(page.fx.open ? 1 : 0, 0); }
        onItemRemoved: (i, it) => {
            if (page.settled && page.fx.open && it.show > 0.5) rings.at(it.x + it.width / 2, it.y + it.height / 2);
            page.later();
        }
        Card { required property var model; required property int index; home: page; client: model.window; age: index }
    }
    // a card on its way here from another screen
    Loader {
        id: guest
        readonly property var load: page.fx.haul && page.fx.haul.from !== page ? page.fx.haul : null
        readonly property bool here: !!load && load.x >= page.geo.x && load.x < page.geo.x + page.width && load.y >= page.geo.y && load.y < page.geo.y + page.height
        active: here
        z: 3000
        sourceComponent: Card {
            home: page; ghost: true; client: page.fx.haul ? page.fx.haul.client : null; tone: page.fx.haul ? page.fx.haul.tone : 0
            placed: true; show: 1; t: 1; held: 1
            sw: page.widest * 0.8; sh: sw * page.shape + page.foot; slot: Qt.rect(0, 0, sw, sh)
            px: page.fx.haul ? page.fx.haul.x - page.geo.x : 0; py: page.fx.haul ? page.fx.haul.y - page.geo.y : 0
        }
    }
    Rectangle { z: 2900; visible: guest.active; anchors.fill: parent; color: "transparent"; border { width: 6 * page.u; color: page.look.c.accent } }

    Rectangle {
        anchors.centerIn: parent
        visible: page.bare
        opacity: page.inn
        width: none.width + 90 * page.u; height: none.height + 60 * page.u; radius: 14 * page.u
        color: page.look.c.b5
        Text {
            id: none
            anchors.centerIn: parent
            text: page.fx.query ? "No window called “" + page.fx.query + "”" : page.fx.only ? "Nothing on " + page.fx.only.name : "No open windows"
            textFormat: Text.PlainText
            width: Math.min(implicitWidth, page.width * 0.6); elide: Text.ElideRight
            font { family: page.look.round; weight: 600; pixelSize: 30 * page.u }
            color: "white"
        }
    }

    // ------------------------------------------------------------ the search and the desktops
    Item {
        id: bar
        z: 2000
        x: 64 * page.u; y: 36 * page.u
        width: page.width - 2 * x; height: Math.max(search.height, flow.height)
        opacity: page.inn
        transform: Translate { y: (page.inn - 1) * 70 * page.u }
        Rectangle {
            id: search
            width: 400 * page.u; height: 52 * page.u; radius: 14 * page.u
            color: "#a8000000"
            border { width: 2 * page.u; color: field.text ? page.look.c.accent : "#30ffffff" }
            Glyph { id: lens; x: 18 * page.u; anchors.verticalCenter: parent.verticalCenter; width: 21 * page.u; name: "search"; ink: String(page.look.c.accent) }
            Text { x: field.x; anchors.verticalCenter: parent.verticalCenter; visible: field.text === ""; text: "Type to search"; font: field.font; color: "#8cffffff" }
            TextInput {
                id: field
                anchors { left: lens.right; leftMargin: 14 * page.u; right: wipe.left; rightMargin: 8 * page.u; verticalCenter: parent.verticalCenter }
                focus: true
                clip: true
                font { family: page.look.font; weight: 700; pixelSize: 22 * page.u }
                color: "white"; selectionColor: page.look.c.accent; selectedTextColor: "#1a1420"
                onTextEdited: { page.fx.query = text; page.link.sound("rowhover", text.length % 12); }
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: e => page.press(e)
                Connections { target: page.fx; function onQueryChanged() { if (field.text !== page.fx.query) field.text = page.fx.query; } }
                cursorDelegate: Rectangle { width: 3 * page.u; radius: width / 2; color: page.look.c.accent; visible: field.text !== "" }
            }
            Item {
                id: wipe
                anchors { right: parent.right; rightMargin: 10 * page.u; verticalCenter: parent.verticalCenter }
                width: 32 * page.u; height: width
                visible: field.text !== ""
                Glyph { anchors.centerIn: parent; width: 16 * page.u; name: "close" }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.fx.query = "" }
            }
        }
        Flow {
            id: flow
            anchors { left: search.right; leftMargin: 26 * page.u; right: parent.right }
            spacing: 12 * page.u
            Tag { visible: page.desktops.length > 1; text: "All"; count: page.total; on: !page.fx.only; onClicked: page.fx.only = null }
            Repeater {
                id: pills
                model: page.desktops
                Tag {
                    required property var modelData
                    required property int index
                    text: modelData.name
                    count: page.counts[modelData.id] || 0
                    on: page.fx.only === modelData || page.desktops.length === 1
                    here: page.desktops.length > 1 && modelData === KWin.Workspace.currentDesktop
                    lit: page.over === index
                    spare: page.desktops.length > 1
                    // a second click goes to that desktop
                    onClicked: if (on) { KWin.Workspace.currentDesktop = modelData; page.fx.hide(null); } else page.fx.only = modelData;
                    onRemoved: KWin.Workspace.removeDesktop(modelData)
                }
            }
            Tag { id: plus; icon: "plus"; name: "Add a desktop"; lit: page.over === page.desktops.length; onClicked: KWin.Workspace.createDesktop(page.desktops.length, "") }
        }
    }
    component Tag: Rectangle {
        id: tag
        property string text
        property string icon
        property string name: text
        property int count: -1
        property bool on: false
        property bool here: false           // the desktop you came from
        property bool lit: false            // a card is held over it
        property bool spare: false          // it can be removed
        signal clicked
        signal removed
        width: inside.implicitWidth + 34 * page.u; height: 52 * page.u; radius: 14 * page.u
        color: lit ? page.look.c.accent : on ? page.look.c.accent : way.containsMouse || off.containsMouse ? page.look.c.b2 : "#a8000000"
        Behavior on color { ColorAnimation { duration: 140 } }
        scale: way.pressed ? 0.95 : lit ? 1.14 : 1
        Behavior on scale { NumberAnimation { duration: 240 * page.calm; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
        readonly property color ink: on || lit ? "#1a1420" : "white"
        Accessible.name: name
        Accessible.role: Accessible.Button
        Row {
            id: inside
            anchors.centerIn: parent
            spacing: 10 * page.u
            Glyph { visible: tag.icon !== ""; width: 20 * page.u; anchors.verticalCenter: parent.verticalCenter; name: tag.icon || "plus"; ink: String(tag.ink) }
            Text { visible: tag.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: tag.text; textFormat: Text.PlainText; width: Math.min(implicitWidth, (page.desktops.length > 6 ? 90 : 220) * page.u); elide: Text.ElideRight; font { family: page.look.font; weight: 700; pixelSize: 20 * page.u } color: tag.ink }
            Rectangle {
                visible: tag.count >= 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(height, number.implicitWidth + 14 * page.u); height: 28 * page.u; radius: height / 2
                color: off.containsMouse ? "#e5484d" : tag.on || tag.lit ? "#38000000" : "#2cffffff"
                readonly property bool cross: tag.spare && !page.fx.haul && (way.containsMouse || off.containsMouse)
                Text { id: number; anchors.centerIn: parent; visible: !parent.cross; text: tag.count; font { family: page.look.round; weight: 600; pixelSize: 17 * page.u } color: tag.ink }
                Glyph { anchors.centerIn: parent; visible: parent.cross; width: 13 * page.u; name: "close"; ink: String(off.containsMouse ? "#ffffff" : tag.ink) }
            }
        }
        Rectangle { visible: tag.here; anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 6 * page.u } width: 26 * page.u; height: 4 * page.u; radius: height / 2; color: page.look.c.accent }
        MouseArea {
            id: way
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onEntered: page.link.sound("hover", 0)
            onClicked: { page.link.sound("select", 0); tag.clicked(); }
        }
        MouseArea {
            id: off
            enabled: tag.spare
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: tag.spare ? 46 * page.u : 0; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: { page.link.sound("back"); tag.removed(); }
        }
    }

    // ------------------------------------------------------------ the keys
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        z: 2000
        height: 76 * page.u
        color: page.look.c.b5
        opacity: page.inn
        transform: Translate { y: (1 - page.inn) * 90 * page.u }
        MouseArea { anchors.fill: parent }
        Row {
            anchors { left: parent.left; leftMargin: 64 * page.u; verticalCenter: parent.verticalCenter }
            spacing: 34 * page.u
            Cap { ui: page; key: "Enter"; text: "open it" }
            Cap { ui: page; key: "F2"; text: "random" }
            Cap { ui: page; visible: page.desktops.length > 1; key: "Tab"; text: "next desktop" }
            Cap { ui: page; key: "Del"; text: "close it" }
            Cap { ui: page; key: "Esc"; text: page.fx.query ? "clear the search" : "stay here" }
        }
        Text {
            anchors { right: parent.right; rightMargin: 64 * page.u; verticalCenter: parent.verticalCenter }
            text: (page.lineup.length < page.total ? page.lineup.length + " of " + page.total : page.total) + (page.total === 1 ? " window" : " windows")
            font { family: page.look.font; weight: 600; pixelSize: 21 * page.u }
            color: page.look.c.dim
        }
    }
    Clicks { id: rings; z: 4000; anchors.fill: parent; look: page.look; u: page.u * 1.8; style: "ring"; calm: page.calm === 0 }
    Clicks { id: hits; z: 4000; anchors.fill: parent; look: page.look; u: page.u; style: "hit"; calm: page.calm === 0 }
}
