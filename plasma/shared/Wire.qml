import QtQuick
import org.kde.plasma.workspace.dbus as DBus

// Live connection to the daemon over the session bus. Load it through Link.qml.
// The daemon holds back its answer to Next() until it has something to say (see band/wire.py).
Item {
    id: wire
    property bool frames: false
    property bool online: false
    signal received(var m)

    readonly property string me: Math.random().toString(36).slice(2)
    property var waiting: null          // also keeps the reply from being garbage collected

    function call(member, signature, args) {
        return DBus.SessionBus.asyncCall({
            service: "org.plectrum.Band", path: "/org/plectrum/Band", iface: "org.plectrum.Band",
            member: member, signature: signature, arguments: args
        });
    }
    function send(o) {
        if (online)
            call("Send", "(ss)", [me, JSON.stringify(o)]);
    }
    function next() {
        waiting = call("Next", "(sb)", [me, frames]);
        waiting.finished.connect(answered);
    }
    function answered() {
        if (!waiting)                   // Plasma is closing
            return;
        const failed = waiting.isError, text = failed ? "[]" : waiting.value;
        online = !failed;
        if (failed) {
            retry.start();
            return;
        }
        next();                         // first, so that a fault further on cannot break the chain
        for (const m of JSON.parse(text))
            received(m);
    }
    onFramesChanged: send({ c: "hello", frames: frames })
    Component.onCompleted: next()
    Component.onDestruction: waiting = null         // an answer still under way finds nobody

    Timer {
        id: retry
        interval: 2500
        onTriggered: wire.next()
    }
}
