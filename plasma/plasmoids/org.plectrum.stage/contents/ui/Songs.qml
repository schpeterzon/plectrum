import QtQuick
import "shared"

// The music list: our own songs and the ones other apps played lately. On the main screen it comes and goes with the
// menu; on a second screen it stays (closable: false).
SongSelect {
    id: songs
    property var np: null
    property bool playing: false
    property real bpm: 0
    signal touched
    signal back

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
        link.sound("launch"); touched();
    }
    function ago(t) {
        const s = Date.now() / 1000 - t;
        return !t ? "" : s < 3600 ? Math.max(1, Math.round(s / 60)) + " min ago" : s < 86400 ? Math.round(s / 3600) + " h ago" : Math.round(s / 86400) + " days ago";
    }
    enabled: shown
    visible: shown || fading.running
    onShownChanged: if (shown) { text = ""; if (closable) input.forceActiveFocus(); } else fading.restart()
    Timer { id: fading; interval: 700 }
    hint: groups.length ? "Tab: next source · F2: random song" : "F2 for a random song"
    note: rows.length + (rows.length === 1 ? " song" : " songs")
    empty: !mpv ? "Install mpv to play songs from your Music folder." : text ? "No song matches “" + text + "”." : "Your Music folder is empty. Put some songs in it, or add other folders in ~/.config/plectrum/band.conf."
    describe: (m, i) => {
        const r = rows[m.modelData] || { t: "", a: "", src: "" }, away = r.j !== undefined, facts = [];
        const on = !!np && (away ? !np.ours : np.ours) && np.title === r.t;
        if (r.len) facts.push(["length", Math.floor(r.len / 60) + ":" + String(r.len % 60).padStart(2, "0")]);
        if (r.src !== "Music") facts.push([away ? "plays in" : "from", r.src]);
        if (away && r.when) facts.push(["played", ago(r.when)]);
        const pic = away ? null : arts[r.i], map = pic && pic.map;
        if (map && map.by) facts.push(["mapped by", map.by]);
        if (map && map.bpm.length) facts.push(["tempo", (map.bpm[0] === map.bpm[1] ? map.bpm[0] : map.bpm[0] + "–" + map.bpm[1]) + " BPM"]);
        else if (on && bpm > 0) facts.push(["tempo", Math.round(bpm) + " BPM"]);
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
        return { title: r.t, sub: r.a, on: on, icon: away ? r.icon : "", thumb: away ? r.art || "" : pic ? pic.art : "", tag: on ? (playing ? "now playing" : "paused") : "",
                 art: on && np.art ? np.art : away ? r.art || "" : pic ? pic.art : "", wide: on && np.art ? !!np.wide : !!pic && pic.wide, facts: facts };
    }
    extras: Repeater {
        model: songs.groups
        MouseArea {
            id: pill
            required property var modelData
            required property int index
            readonly property bool on: songs.group === modelData.name
            width: label.implicitWidth + 34 * songs.u; height: 46 * songs.u
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            scale: pressed ? 0.94 : containsMouse ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
            onEntered: songs.link.sound("hover", index + 2)
            onClicked: songs.pick(modelData.name)
            Rectangle {
                anchors.fill: parent; radius: height / 2
                color: pill.on ? songs.look.c.accent : pill.containsMouse ? songs.look.c.b3 : songs.look.c.b4
                Behavior on color { ColorAnimation { duration: 160 } }
            }
            Text {
                id: label
                anchors.centerIn: parent
                text: (pill.modelData.name || "all") + "  " + pill.modelData.count
                textFormat: Text.PlainText
                font { family: songs.look.font; weight: 700; pixelSize: 21 * songs.u }
                color: pill.on ? "#1a1420" : "white"
            }
        }
    }
    onTyped: { filter(); touched(); }
    onLaunched: row => play(row)
    onRandomised: play(list.currentIndex)
    onClosed: back()
    onKeyed: e => {
        if (e.key === Qt.Key_Escape) { if (closable) back(); else if (text) text = ""; else return; }
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && list.count) play(Math.max(0, list.currentIndex));
        else if ((e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) && groups.length) {
            const at = groups.findIndex(x => x.name === group), n = groups.length;
            pick(groups[(at + (e.key === Qt.Key_Tab ? 1 : n - 1)) % n].name);
        }
        else return;
        e.accepted = true;
    }
}
