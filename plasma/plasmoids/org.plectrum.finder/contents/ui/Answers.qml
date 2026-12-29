import QtQml
import QtQml.Models

// What KRunner found, made calm. Its plugins answer one after another and the list is sorted anew each time, so while
// you type the rows would come, go and jump. This waits for a short silence (never long), and then changes only the
// rows that are really different. Until then the last answer stays up.
QtObject {
    id: box
    property var live: null                 // KRunner's own model
    property bool busy: false               // some plugins have not answered yet
    property string query: ""
    property bool fresh: false              // the rows answer what was typed last
    property var icons: ({})                // a list model cannot hold them
    readonly property ListModel rows: ListModel {}
    signal settled

    property double since: 0
    property double typed: 0
    property bool moved: false              // the list changed after the last letter, so it is no longer the old answer
    function stir() { if (Date.now() - typed > 15) moved = true; poke(60); }
    onQueryChanged: {
        fresh = moved = false;
        since = typed = Date.now();
        if (query.trim() === "") { settle.stop(); late.stop(); rows.clear(); return; }
        late.restart();
        poke(90);
    }
    onBusyChanged: if (!busy) poke(20)
    function poke(ms) {
        if (query.trim() === "") return;
        if (!since) since = Date.now();
        settle.interval = Math.max(1, Math.min(ms, 260 - (Date.now() - since)));
        settle.restart();
    }
    property Timer settle: Timer { onTriggered: if (box.busy ? box.moved && box.found.count > 0 : Date.now() - box.typed > 40) box.take(); else if (!box.busy) box.poke(40) }
    property Timer late: Timer { interval: 700; onTriggered: if (!box.fresh) box.take() }
    property Instantiator found: Instantiator {
        model: box.query.trim() !== "" ? box.live : null
        delegate: QtObject {
            required property int index
            required property var model
            readonly property string title: model.display || ""
            readonly property string sub: model.description || ""
            readonly property string kind: model.group || ""
            readonly property string key: title + "\n" + sub
            // a sum, a conversion: there is nothing to open, the answer is something to copy
            readonly property var copy: String(model.url || "") !== "" || model.favoriteId ? null : Array.from(model.actionList || []).find(a => a.actionId === "runnerAction" && String(a.icon) === "edit-copy") || null
            onKeyChanged: box.stir()
            onIndexChanged: box.stir()
        }
        onObjectAdded: box.stir()
        onObjectRemoved: box.stir()
    }
    function take() {
        settle.stop();
        late.stop();
        since = 0;
        const want = [], seen = {}, pics = {};
        for (let i = 0; i < found.count && want.length < 40; ++i) {
            const o = found.objectAt(i);
            if (!o || !o.title) continue;
            let key = o.key;
            while (seen[key]) key += "\u0001";
            seen[key] = true;
            pics[key] = o.model.decoration;
            want.push({ key: key, title: o.title, sub: o.sub, kind: o.kind, copies: !!o.copy });
        }
        icons = pics;
        for (let i = 0; i < want.length; ++i) {
            let j = i;
            while (j < rows.count && rows.get(j).key !== want[i].key) ++j;
            if (j === rows.count) rows.insert(i, want[i]);
            else if (j !== i) rows.move(j, i, 1);
        }
        if (rows.count > want.length) rows.remove(want.length, rows.count - want.length);
        fresh = true;
        settled();
    }
    // where a row is in KRunner's list right now
    function place(i) {
        const key = i >= 0 && i < rows.count ? rows.get(i).key.replace(/\u0001+$/, "") : "";
        for (let n = 0, at = i; n <= found.count; ++n, at = n - 1) {
            const o = found.objectAt(at);
            if (o && o.key === key) return at;
        }
        return -1;
    }
}
