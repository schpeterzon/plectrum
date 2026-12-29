import QtQuick
import org.kde.plasma.private.sessions as Sessions
import "shared"

// The results of the day over your windows, where KDE's "log out?" would come (band/leave.py): the numbers on the screen you
// are on, the others dark. As KDE's, it does what you asked for by itself after a while.
Item {
    id: byes
    property var link
    property var skin
    property string where: ""
    property bool hour12: false
    property string main: ""
    property bool up: false
    property bool going: false          // on the way out, everything fades to black
    property var acts: []
    property int others: 0
    property int secs: 0                // seconds, -1 without a countdown
    readonly property string note: !up ? "" : (others > 0 ? (others === 1 ? "Somebody else is" : others + " others are") + " still logged in here and may lose their work. " : "")
        + (secs >= 0 && !going ? ({ requestLogout: "Logging out", requestReboot: "Restarting", requestShutdown: "Shutting down" })[acts.length ? acts[0].id : ""] + " in " + secs + " s" : "")

    Sessions.SessionManagement { id: session }
    Connections {
        target: byes.link
        function onMessage(m) {
            if (m.t !== "bye") return;
            if (!m.what) { byes.close(); return; }
            if (byes.up) { byes.link.send({ c: "bye" }); return; }
            const all = [{ id: "requestLogout", text: "Log out", can: session.canLogout }, { id: "requestReboot", text: "Restart", can: session.canReboot },
                         { id: "requestShutdown", text: "Shut down", can: session.canShutdown }].filter(a => a.can);
            const one = ({ logout: "requestLogout", reboot: "requestReboot", shutdown: "requestShutdown" })[m.what];
            const acts = one ? all.filter(a => a.id === one) : all;
            if (!acts.length) return;           // KDE's screen knows what to say
            byes.acts = acts;
            byes.others = one === "requestLogout" ? 0 : m.others || 0;
            byes.secs = one ? 30 : -1;
            byes.main = byes.where;
            byes.up = true;
            byes.link.send({ c: "bye" });
            byes.link.sound("open");
        }
    }
    function close() { if (!up || going) return; up = false; leaving.restart(); }
    function stay() { if (!up || going) return; link.sound("back"); close(); }
    function pick(id) { if (!up || going) return; call = id; going = true; link.send({ c: "winddown" }); }
    property string call
    Timer { interval: 1000; repeat: true; running: byes.up && !byes.going && byes.secs >= 0; onTriggered: if (--byes.secs < 0) { byes.secs = 0; byes.pick(byes.acts[0].id); } }
    Timer { id: leaving; interval: 420 }
    SequentialAnimation {
        running: byes.going
        PauseAnimation { duration: 1500 }
        ScriptAction { script: session[byes.call](Sessions.SessionManagement.ConfirmationMode.Skip) }
        PauseAnimation { duration: 6000 }       // still here? then a program said no
        ScriptAction { script: { byes.going = false; byes.close(); } }
    }

    Instantiator {
        model: byes.up || leaving.running ? Qt.application.screens : []
        delegate: Layer {
            id: sheet
            required property var modelData
            property bool moving: false
            readonly property bool mine: on === byes.main
            readonly property real u: Math.min(modelData.width / 1920, modelData.height / 1080)
            on: modelData.name
            at: "full"
            wide: modelData.width; high: modelData.height
            input: byes.up; keys: byes.up && mine
            onReady: moving = true
            Component.onCompleted: shown = true
            body: Component {
                Item {
                    focus: true
                    Keys.onPressed: e => {
                        e.accepted = true;
                        if (e.isAutoRepeat || !byes.up) return;
                        if (e.key === Qt.Key_Escape) byes.stay();
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (page.item) page.item.enter(); }
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: "#08060d"
                        opacity: byes.up && sheet.moving ? (sheet.mine ? 0.7 : 0.8) : 0
                        Behavior on opacity { NumberAnimation { duration: 350 } }
                        MouseArea { anchors.fill: parent; onClicked: byes.stay() }
                    }
                    Loader {
                        id: page
                        anchors.fill: parent
                        active: sheet.mine
                        sourceComponent: Farewell {
                            look: byes.skin; link: byes.link; u: sheet.u; hour12: byes.hour12; calm: (byes.link.config.mods || []).indexOf("RX") >= 0
                            acts: byes.acts; note: byes.note
                            shown: byes.up && sheet.moving
                            onStay: byes.stay()
                            onPicked: id => byes.pick(id)
                        }
                    }
                    Rectangle { anchors.fill: parent; color: "black"; opacity: byes.going ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: 1500; easing.type: Easing.InQuad } } }
                }
            }
        }
    }
}
