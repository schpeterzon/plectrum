import QtQuick
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami
import "shared"
import "shared/windows.js" as Windows

// One window as a beatmap card. `t` is 0 where the window really is and 1 in the grid.
Item {
    id: card
    property var home
    property var client
    property int age: 0                 // windows are listed in the order they were opened
    property bool ghost: false          // the picture of a card that is dragged here from another screen
    readonly property var fx: home.fx
    readonly property var look: home.look
    readonly property real u: home.u
    readonly property int calm: home.calm
    readonly property string wid: client ? String(client.internalId) : ""

    // ------------------------------------------------------------ the window
    readonly property bool fine: !!client && (client.normalWindow || client.dialog) && !client.skipSwitcher
    readonly property string key: Windows.idOf(client)
    readonly property string app: Windows.appOf(key, fx.told[key])
    readonly property string title: client ? Windows.titleOf(client.caption, app) : ""
    readonly property var desks: client ? Array.from(client.desktops) : []       // none: on every desktop
    readonly property int desk: desks.length ? KWin.Workspace.desktops.indexOf(desks[0]) : -1
    function on(d) { return !desks.length || desks.includes(d); }
    readonly property bool hit: fine && (!fx.only || on(fx.only)) && fx.query.toLowerCase().split(/\s+/).every(w => (title + " " + app + " " + client.caption + " " + key).toLowerCase().includes(w))
    onFineChanged: home.later()
    onDesksChanged: home.later()
    onTitleChanged: if (fx.query) home.later()
    property int tone: 0
    readonly property color own: look.combo(tone)
    readonly property bool chosen: !ghost && fx.chosen === wid && fx.open

    // ------------------------------------------------------------ where it is
    readonly property rect real: {
        const g = client ? client.frameGeometry : null;
        return g && g.width > 0 ? Qt.rect(g.x - home.geo.x, g.y - home.geo.y, g.width, g.height) : Qt.rect(0, 0, 1600, 1000);
    }
    property bool near: false           // it flies from and to its real place. The others appear where their card is
    function locate() { near = fine && !client.minimized && !client.hidden && on(KWin.Workspace.currentDesktop); }
    property rect slot: Qt.rect(0, 0, 100, 100)
    property bool placed: false
    property real sx; property real sy; property real sw: 100; property real sh: 80
    property real t: 0
    property real show: 0               // 0: the search or the desktop leaves it out
    property real held: 0               // 1: it hangs under the pointer
    property real px; property real py
    property real lit: chosen && held === 0 ? 1 : 0
    Behavior on lit { NumberAnimation { duration: 170 * card.calm; easing.type: Easing.OutCubic } }

    function put(r) {
        slot = r;
        slide.stop();
        if (!placed || show < 0.05 || !calm) { sx = r.x; sy = r.y; sw = r.width; sh = r.height; placed = true; }
        else { slideX.to = r.x; slideY.to = r.y; slideW.to = r.width; slideH.to = r.height; slide.start(); }
        reveal(1);
    }
    function reveal(v) { if (fade.to === v && (fade.running || show === v)) return; fade.stop(); fade.to = v; if (home.settled) fade.start(); else show = v; }
    function travel(to, order) {
        fly.stop();
        locate();
        wait.duration = to ? Math.min(order, 9) * 20 * calm : 0;
        go.to = to; go.duration = (to ? 430 : 270) * calm;
        go.easing.type = to ? Easing.OutBack : Easing.OutCubic;
        fly.start();
    }
    function lead(p) { fly.stop(); if (t === 0) locate(); t = p; }          // a swipe holds it
    ParallelAnimation {
        id: slide
        NumberAnimation { id: slideX; target: card; property: "sx"; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation { id: slideY; target: card; property: "sy"; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation { id: slideW; target: card; property: "sw"; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation { id: slideH; target: card; property: "sh"; duration: 320; easing.type: Easing.OutCubic }
    }
    NumberAnimation { id: fade; target: card; property: "show"; duration: 200 * card.calm; easing.type: Easing.OutCubic }
    SequentialAnimation { id: fly; PauseAnimation { id: wait } NumberAnimation { id: go; target: card; property: "t"; easing.overshoot: 0.9 } }
    NumberAnimation { id: drop; target: card; property: "held"; duration: 260 * card.calm; easing.type: Easing.OutCubic }
    function grab(p) { drop.stop(); px = p.x; py = p.y; drop.to = 1; drop.duration = 160 * calm; drop.start(); }
    function release() { drop.stop(); drop.to = 0; drop.duration = 320 * calm; drop.start(); }

    readonly property real hw: near ? real.width : sw * 0.82
    readonly property real hh: near ? real.height : sh * 0.82
    readonly property real hx: near ? real.x : sx + sw * 0.09
    readonly property real hy: near ? real.y : sy + sh * 0.09
    readonly property real gx: hx + (sx - hx) * t
    readonly property real gy: hy + (sy - hy) * t
    width: Math.max(20, hw + (sw - hw) * t); height: Math.max(20, hh + (sh - hh) * t)
    x: gx + (px - width / 2 - gx) * held
    y: gy + (py + 14 * u - gy) * held
    z: held > 0 ? 3000 : (client ? client.stackingOrder : 0) + (chosen ? 1000 : 0)
    visible: show > 0.002 && (near || (placed && t > 0.002))
    // in the very first picture every window is where it was, before the cards even have places
    Component.onCompleted: if (!home.settled) { locate(); show = 1; }
    opacity: show * (near ? 1 : Math.max(0, Math.min(1, t * 1.25))) * (1 - 0.12 * held)
    transformOrigin: Item.Top
    rotation: -3 * held
    transform: Scale {
        origin.x: card.width / 2; origin.y: card.height * (0.5 - 0.5 * card.held)
        readonly property real k: (0.7 + 0.3 * card.show) * (1 + 0.04 * card.lit) * (1 - 0.5 * card.held)
        xScale: k; yScale: k
    }

    // ------------------------------------------------------------ the picture
    readonly property real k: Math.max(0, Math.min(1, t))
    readonly property real foot: home.foot * k
    readonly property real cover: height - foot
    readonly property real ww: Math.max(1, real.width)
    readonly property real wh: Math.max(1, real.height)
    // as large as the cover, but never enlarged, and never cut to less than some two thirds of the window
    readonly property real zoom: Math.min(1 + (1 - k), Math.max(width / ww, cover / wh), 1.6 * Math.min(width / ww, cover / wh))
    readonly property real cropW: width / zoom
    readonly property real cropH: cover / zoom
    readonly property real cropX: (ww - cropW) / 2
    readonly property real cropY: cropH < wh ? 0 : (wh - cropH) / 2

    ShaderEffect {
        readonly property real sharp: card.near ? Math.max(0, Math.min(1, (card.t - 0.02) / 0.2)) : 1
        anchors { fill: parent; margins: -pad }
        visible: card.t > 0.02
        opacity: sharp
        property var source: small
        property vector4d crop: Qt.vector4d(card.cropX / card.ww, card.cropY / card.wh, card.cropW / card.ww, card.cropH / card.wh)
        property color tint: card.own
        property color base: card.look.c.b5
        property color ground: card.look.deepen(card.own, 0.12)
        property size size: Qt.size(width, height)
        property real pad: 34 * card.u
        property real radius: Math.max(0.01, 14 * card.u * card.k)
        property real foot: card.foot
        property real line: 5 * card.u * card.k
        property real t: card.k
        property real lit: card.lit * card.k
        fragmentShader: Qt.resolvedUrl("shaders/cover.frag.qsb")
    }
    // what the window really looks like, with its shadow: on top while it is still a window
    KWin.WindowThumbnail {
        id: thumb
        readonly property real part: Math.max(0, Math.min(1, (card.t - 0.06) / 0.4))
        width: card.ww; height: card.wh
        x: -card.cropX * card.zoom; y: -card.cropY * card.zoom
        transformOrigin: Item.TopLeft
        scale: card.zoom
        opacity: card.near ? 1 - part * part * (3 - 2 * part) : 0
        wId: card.wid
    }
    // a copy just large enough for the card. Its smaller versions keep the text in it from flickering while it moves
    ShaderEffectSource {
        id: small
        readonly property real part: Math.min(1, 1.2 * Math.max(card.home.widest / card.ww, card.home.widest * card.home.shape / card.wh)) * card.home.dpr
        sourceItem: thumb
        width: card.ww; height: card.wh
        textureSize: Qt.size(Math.max(16, Math.ceil(card.ww * part)), Math.max(16, Math.ceil(card.wh * part)))
        mipmap: true; smooth: true; visible: false
    }

    // ------------------------------------------------------------ the footer
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: card.home.foot
        opacity: Math.max(0, Math.min(1, card.t * 1.8 - 0.8))
        visible: opacity > 0
        readonly property real em: height / 3.3
        id: footer
        Disc {
            id: disc
            look: card.look; tone: card.own
            x: footer.em * 0.8; y: 5 * card.u + (parent.height - 5 * card.u - height) / 2
            width: footer.em * 2.1; height: width
            Kirigami.Icon { anchors.centerIn: parent; width: footer.em * 1.25; height: width; source: card.client ? card.client.icon : ""; animated: false }
        }
        Column {
            x: disc.x + disc.width + footer.em * 0.7
            anchors.verticalCenter: disc.verticalCenter
            width: card.slot.width - x - footer.em * 0.8         // of the card at rest, so the words are not set again on the way
            Text { width: parent.width; text: card.title; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: card.look.round; weight: 600; pixelSize: footer.em * 1.12 } color: "white" }
            Text { width: parent.width; visible: text !== "" && text !== card.title; text: card.app; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: card.look.font; weight: 600; pixelSize: footer.em * 0.88 } color: "#b8ffffff" }
        }
    }
    Rectangle {
        x: 11 * card.u; y: 11 * card.u
        visible: opacity > 0
        opacity: card.home.mixed ? footer.opacity * (1 - card.held) : 0
        width: Math.min(where.implicitWidth, card.width * 0.6) + 24 * card.u; height: 28 * card.u; radius: height / 2
        color: "#b8000000"
        Text {
            id: where
            anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 24 * card.u)
            text: card.desk < 0 ? "Every desktop" : KWin.Workspace.desktops[card.desk].name
            elide: Text.ElideRight; textFormat: Text.PlainText
            font { family: card.look.font; weight: 700; pixelSize: 16 * card.u }
            color: "white"
        }
    }
    MouseArea {
        id: area
        property point from
        property bool dragging: false
        enabled: !card.ghost && card.fx.open && card.hit
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: m => { from = mapToItem(card.home, m.x, m.y); dragging = false; }
        onPositionChanged: m => {
            const p = mapToItem(card.home, m.x, m.y);
            if (!pressed) { if (card.home.moved(p)) card.home.choose(card); return; }
            if (!dragging && (m.buttons & Qt.LeftButton) && Math.hypot(p.x - from.x, p.y - from.y) > 12 * card.u) { dragging = true; card.grab(p); card.home.haul(card, p); }
            if (dragging) { card.px = p.x; card.py = p.y; card.home.haul(card, p); }
        }
        onReleased: m => { if (dragging) card.home.drop(card, mapToItem(card.home, m.x, m.y)); }
        onCanceled: if (dragging) { dragging = false; card.home.drop(card, null); }
        onClicked: m => {
            if (dragging) return;
            if (m.button === Qt.MiddleButton) card.home.shut(card); else card.home.pick(card, mapToItem(card.home, m.x, m.y));
        }
    }
    Rectangle {
        anchors { right: parent.right; top: parent.top; margins: 9 * card.u }
        width: 34 * card.u; height: width; radius: width / 2
        opacity: card.lit * footer.opacity * (1 - card.held)
        visible: opacity > 0.01 && card.client && card.client.closeable
        color: cross.containsMouse ? "#e5484d" : "#b8000000"
        Behavior on color { ColorAnimation { duration: 120 } }
        scale: cross.pressed ? 0.88 : cross.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160 * card.calm; easing.type: Easing.OutBack } }
        Accessible.name: "Close"
        Accessible.role: Accessible.Button
        Glyph { anchors.centerIn: parent; width: 14 * card.u; name: "close" }
        MouseArea { id: cross; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: card.fx.link.sound("rowhover", 0); onClicked: card.home.shut(card) }
    }
}
