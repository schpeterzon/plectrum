import QtQuick

// Everything keeps working (just silently) without the daemon.
Item {
    id: link
    property bool frames: false
    readonly property bool online: loader.item ? loader.item.online : false
    property var np: null               // now playing
    property double npStamp: 0
    property var look: null             // the current skin, see band/skin.py
    property var config: ({})
    property var vol: null              // the speakers: { master: 0-150, off: muted }
    property var stats: null            // for the player card: { minutes, plays, songs, since }
    property string pointer: ""         // the screen the pointer is on, by name, as KWin tells the daemon
    readonly property bool muted: !!config.mute
    signal frame(var f)
    signal message(var m)

    function send(o) { if (loader.item) loader.item.send(o); }
    function sound(name, i) { send({ c: "snd", n: name, i: i || 0 }); }
    function player(what, pos) { send({ c: "player", "do": what, pos: pos || 0 }); }
    function position() {
        if (!np)
            return 0;
        const p = np.pos + (np.playing ? (Date.now() - npStamp) / 1000 : 0);
        return np.len ? Math.min(p, np.len) : p;
    }

    Loader {
        id: loader
        source: "Wire.qml"
        onLoaded: item.frames = Qt.binding(() => link.frames)
    }
    Connections {
        target: loader.item
        function onReceived(m) {
            if (m.t === "f") {
                link.frame(m);
            } else {
                if (m.t === "np") {
                    link.npStamp = Date.now();
                    link.np = m.np;
                } else if (m.t === "cfg") {
                    link.config = m;
                } else if (m.t === "look") {
                    link.look = m.look;
                } else if (m.t === "vol") {
                    link.vol = m;
                } else if (m.t === "stats") {
                    link.stats = m;
                } else if (m.t === "pointer") {
                    link.pointer = m.screen;
                }
                link.message(m);
            }
        }
        function onOnlineChanged() { if (!loader.item.online) link.np = null; }
    }
}
