// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kwin as KWin
import "shared"
import "shared/windows.js" as Windows

/*
 * The overview: every window shrinks into a beatmap card. This part lives as long as KWin does. It holds the keys, the
 * corners and the choice; every screen gets a Page.qml when the overview opens.
 */
KWin.SceneEffect {
    id: fx
    delegate: Page {}

    property bool open: false           // cards, or on the way back to windows
    property real pull: -1              // 0 to 1 while fingers on the touchpad decide, otherwise -1
    property string query: ""
    property var only: null             // the one desktop to show
    property string chosen: ""          // the window with the ring around it
    property var haul: null             // the card being dragged: { client, tone, x, y }, for the other screens
    property var pages: []
    property var tones: ({})            // which combo colour a window has
    property var told: ({})             // what the band knows about the apps
    property string answer: ""
    property var newer: null            // the skin, if it changed since KWin first read the file

    // KWin reads Worn.qml once and then keeps it, so the band is asked as well
    readonly property Worn worn: Worn { source: "../../../../../plectrum/Worn.qml" }
    readonly property Look look: Look { skin: fx.newer ? fx.newer.look : fx.worn.look }
    readonly property QtObject link: QtObject {
        function sound(name, i) {
            noise.arguments = [name, i || 0];
            noise.call();
        }
    }
    readonly property KWin.DBusCall noise: KWin.DBusCall { service: "org.plectrum.Band"; path: "/org/plectrum/Band"; dbusInterface: "org.plectrum.Band"; method: "Sound" }
    readonly property KWin.DBusCall ask: KWin.DBusCall {
        service: "org.plectrum.Band"; path: "/org/plectrum/Band"; dbusInterface: "org.plectrum.Band"; method: "Windows"
        onFinished: reply => {
            try {
                const m = JSON.parse(reply[0]), skin = JSON.stringify(m.look);
                fx.told = m.apps;
                if (skin !== fx.answer) { fx.answer = skin; fx.newer = { look: m.look }; }
            } catch (e) {}      // an older band
        }
    }

    // On X11 the shortcuts are quiet while the overview has the keyboard: ask whose key this is
    readonly property KWin.DBusCall whose: KWin.DBusCall {
        service: "org.kde.kglobalaccel"; path: "/kglobalaccel"; dbusInterface: "org.kde.KGlobalAccel"; method: "action"
        onFinished: reply => { if (["Overview", "Grid View"].includes(reply[0][1])) fx.hide(null); }
    }
    function key(k) { whose.arguments = [k]; whose.call(); }

    function show() {
        if (visible) { end.stop(); open = true; return; }
        const w = KWin.Workspace.activeWindow;
        query = ""; only = null; haul = null; pages = []; tones = ({});
        chosen = w ? String(w.internalId) : "";
        ask.arguments = [JSON.stringify([...new Set(KWin.Workspace.stackingOrder.filter(w => w.normalWindow || w.dialog).map(Windows.idOf))])];
        ask.call();
        end.stop();
        visible = true;
        open = true;
        alive.restart();
    }
    function hide(w) {
        if (!visible || !open) return;
        if (w) KWin.Workspace.activeWindow = w;
        link.sound(w ? "select" : "back", 0);
        open = false;
        end.restart();
    }
    function toggle() { if (visible && open) hide(null); else { show(); link.sound("open"); } }
    // a swipe: the cards follow the fingers, and the swipe is either finished or taken back
    function follow(p, up) {
        if (p <= 0 || (pull < 0 && open === up)) return;
        if (!visible) show();
        end.stop();
        pull = up ? Math.min(1, p) : Math.max(0, 1 - p);
        open = false;
    }
    function letGo(done, up) {
        if (pull < 0) { if (done && open !== up) toggle(); return; }
        open = done === up;
        pull = -1;
        if (done) link.sound(up ? "open" : "back", 0);
        if (!open) end.restart();
    }
    function toneOf(id) {
        if (tones[id] === undefined) tones[id] = Object.keys(tones).length;
        return tones[id];
    }
    // the choice, across all screens
    function find(id) { for (const p of pages) { const c = p.find(id); if (c) return c; } return null; }
    function first() { for (const p of [front(), ...pages]) if (p && p.lineup.length) return p.lineup[0]; return ""; }
    function front() { return activeView && activeView.rootItem || pages[0] || null; }
    function settle() { if (!chosen || !pages.some(p => p.lineup.includes(chosen))) chosen = first(); }
    onQueryChanged: Qt.callLater(() => { for (const p of fx.pages) p.arrange(); fx.chosen = fx.first(); })
    onOnlyChanged: Qt.callLater(() => { const was = fx.chosen; for (const p of fx.pages) p.arrange(); if (fx.chosen !== was) fx.chosen = fx.first(); })

    readonly property Timer end: Timer { interval: 300; onTriggered: { fx.visible = false; fx.pages = []; } }
    // KWin shows one such effect at a time: when another one is up, this never got a screen
    readonly property Timer alive: Timer { interval: 1500; onTriggered: if (!fx.pages.length) { fx.open = false; fx.visible = false; } }

    // KDE's overview goes by these names, so its keys, also changed ones, work for this one
    KWin.ShortcutHandler { name: "Overview"; text: "Toggle Overview"; sequence: "Meta+W"; onActivated: fx.toggle() }
    KWin.ShortcutHandler { name: "Grid View"; text: "Toggle Grid View"; sequence: "Meta+G"; onActivated: fx.toggle() }
    Instantiator {
        model: fx.edges("BorderActivate")
        delegate: KWin.ScreenEdgeHandler { required property int modelData; edge: modelData; mode: KWin.ScreenEdgeHandler.Pointer; onActivated: fx.toggle() }
    }
    Instantiator {
        model: fx.edges("TouchBorderActivate")
        delegate: KWin.ScreenEdgeHandler { required property int modelData; edge: modelData; mode: KWin.ScreenEdgeHandler.Touch; onActivated: fx.toggle() }
    }
    function edges(key) { return Array.from(configuration[key] || []).map(Number).filter(n => n >= 0 && n < 8); }
    // the same fingers as KDE's: four on a touchpad, three on a screen, up to open and down to close
    component Swipe: KWin.SwipeGestureHandler {
        readonly property bool up: direction === KWin.SwipeGestureHandler.Direction.Up
        direction: KWin.SwipeGestureHandler.Direction.Up
        onProgressChanged: fx.follow(progress, up)
        onActivated: fx.letGo(true, up)
        onCancelled: fx.letGo(false, up)
    }
    Swipe { fingerCount: 4; deviceType: KWin.SwipeGestureHandler.Device.Touchpad }
    Swipe { fingerCount: 4; deviceType: KWin.SwipeGestureHandler.Device.Touchpad; direction: KWin.SwipeGestureHandler.Direction.Down }
    Swipe { fingerCount: 3; deviceType: KWin.SwipeGestureHandler.Device.Touchscreen }
    Swipe { fingerCount: 3; deviceType: KWin.SwipeGestureHandler.Device.Touchscreen; direction: KWin.SwipeGestureHandler.Direction.Down }
}
