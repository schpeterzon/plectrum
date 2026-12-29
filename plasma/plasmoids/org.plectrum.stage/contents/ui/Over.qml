import QtQuick
import QtQuick.Window
import org.kde.taskmanager as TaskManager
import "shared"

// What Plectrum shows above your windows: which virtual desktop you came to, and the volume, brightness and other keys.
// Only the first screen has one of these, and each thing comes up on the screen you are on.
Item {
    id: over
    property string home: ""            // the first screen's name
    property bool hour12: false
    readonly property string wanted: link.pointer || home
    readonly property bool busy: pager.shown || ring.shown || card.shown
    property string where: ""           // the screen they come up on: not another one halfway
    onWantedChanged: if (!busy) where = wanted
    onBusyChanged: if (!busy) where = wanted
    Component.onCompleted: where = wanted
    readonly property real u: scaleOf(where)
    function scaleOf(name) {
        const all = Qt.application.screens;
        for (let i = 0; i < all.length; ++i) if (all[i].name === name) return Math.max(0.5, Math.min(all[i].width / 1920, all[i].height / 1080));
        return Math.max(0.5, Math.min(Screen.width / 1920, Screen.height / 1080));
    }

    readonly property var skin: look
    Look { id: look; skin: link.look }
    Link {
        id: link
        onOnlineChanged: if (online) send({ c: "over" })
        onMessage: m => { if (m.t === "osd") keys.take(m); }
    }

    // ------------------------------------------------------------------ virtual desktops
    TaskManager.VirtualDesktopInfo {
        id: desktops
        readonly property int now: desktopIds.indexOf(currentDesktop)
        property int last: -1
        onNowChanged: {
            if (last >= 0 && now >= 0 && now !== last && link.config.glide !== false) pager.come(last, now);
            last = now;
        }
        Component.onCompleted: last = now
    }
    Layer {
        id: pager
        property int from: 0
        property int to: 0
        property bool up: false
        property bool rolling: false
        readonly property int rows: Math.max(1, desktops.desktopLayoutRows)
        readonly property int columns: Math.max(1, Math.ceil(desktops.numberOfDesktops / rows))
        function come(a, b) {
            if (!up) { from = a; rolling = false; }
            to = b; up = true; away.restart();
            if (there) roll();
        }
        function roll() { rolled(); rolling = true; }
        signal rolled()
        on: over.where
        shown: up || leaving.running
        wide: Math.min(2400, columns * 104 + 120) * over.u; high: (rows * 90 + 150) * over.u
        onReady: roll()
        onUpChanged: if (!up) leaving.restart()
        Timer { id: away; interval: 1150; onTriggered: pager.up = false }
        Timer { id: leaving; interval: 300 }
        body: Component {
            Pager {
                id: ball
                look: over.skin
                u: over.u
                columns: pager.columns; rows: pager.rows; count: desktops.numberOfDesktops
                up: pager.up && pager.rolling
                Connections {
                    target: pager
                    function onRolled() {
                        const fresh = !ball.up;
                        if (fresh) ball.start(pager.from, pager.to);
                        else if (ball.now === pager.to) return;
                        ball.now = pager.to;
                        ball.go(fresh);
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ notifications
    Loader {
        id: notes
        property bool settled: false        // KDE's own list has to be there first, see Toasts.qml
        Timer { interval: 4000; running: true; onTriggered: notes.settled = true }
        active: settled && link.online && link.config.toasts !== false
        Component.onCompleted: setSource("Toasts.qml", { skin: look, link: link, scaleOf: over.scaleOf, where: Qt.binding(() => over.wanted) })
    }

    // ------------------------------------------------------------------ break time
    Loader { Component.onCompleted: setSource("Breaks.qml", { skin: look, link: link, scaleOf: over.scaleOf, where: Qt.binding(() => over.wanted) }) }

    // ------------------------------------------------------------------ "log out?"
    Loader { Component.onCompleted: setSource("Byes.qml", { skin: look, link: link, hour12: Qt.binding(() => over.hour12), where: Qt.binding(() => over.wanted) }) }

    // ------------------------------------------------------------------ the volume, brightness and other keys
    QtObject {
        id: keys
        function take(m) {
            if (m.k === "hide") { ring.up = card.up = false; return; }
            if (m.k === "switch" || m.k === "text") { card.show(m.name || "", m.text || "", m.k === "switch", !!m.on, m.icon || ""); return; }
            ring.show(m);
        }
    }
    Loader {
        id: caps
        active: link.config.osd !== false
        source: "shared/CapsLock.qml"
        property bool known: false
        readonly property bool on: !!item && item.on
        onOnChanged: if (known) card.show("Caps Lock", on ? "on" : "off", true, on, "")
        Timer { interval: 3000; running: caps.active; onTriggered: caps.known = true }      // where it stood when you logged in is no news
    }
    Layer {
        id: ring
        property bool up: false
        property bool moving: false
        property var now: ({ k: "volume", name: "volume", v: 0, max: 100 })
        signal changed(bool other)
        function show(m) {
            const other = m.k !== now.k;
            now = m; up = true; stay.restart();
            if (there) { moving = true; changed(other); }
        }
        on: over.where
        at: "corner"
        shown: up || gone.running
        wide: 330 * over.u; high: 330 * over.u
        onReady: moving = true
        onUpChanged: if (!up) gone.restart()
        Timer { id: stay; interval: 1600; onTriggered: ring.up = false }
        Timer { id: gone; interval: 380; onTriggered: if (!ring.up) ring.moving = false }
        body: Component {
            KeyRing {
                id: meter
                look: over.skin
                u: over.u
                up: ring.up && ring.moving
                kind: ring.now.k; label: ring.now.name; value: ring.now.v
                Connections { target: ring; function onChanged(other) { if (other) meter.swap(); meter.hit(); } }
            }
        }
    }
    Layer {
        id: card
        property bool up: false
        property bool moving: false
        property string title: ""
        property string text: ""
        property string icon: ""
        property bool dots: false
        property bool lit: false
        function show(title, text, dots, state, icon) {
            if (dots) { lit = !state; }
            this.title = title; this.text = text; this.dots = dots; this.icon = icon; lit = state;
            up = true; hold.interval = text.length > 24 ? 2600 : 1500; hold.restart();
            if (there) moving = true;
        }
        on: over.where
        shown: up || fading.running
        wide: 900 * over.u; high: 330 * over.u
        onReady: moving = true
        onUpChanged: if (!up) fading.restart()
        Timer { id: hold; onTriggered: card.up = false }
        Timer { id: fading; interval: 280; onTriggered: if (!card.up) card.moving = false }
        body: Component {
            KeyCard { look: over.skin; u: over.u; up: card.up && card.moving; title: card.title; text: card.text; icon: card.icon; dots: card.dots; on: card.lit }
        }
    }
}
