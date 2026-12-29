import QtQuick
import org.kde.notificationmanager as Notes
import org.kde.taskmanager as TaskManager
import "shared"

// Break time, on every screen at once. Plectrum's daemon says when (band/rest.py); a full-screen window or Do Not Disturb puts it off.
Item {
    id: breaks
    property var link
    property var skin
    property var scaleOf
    property string where: ""           // the screen with the countdown on it
    property string main: ""

    property bool up: false
    property var now: ({})
    property real ends: 0
    property real remains: 0               // seconds
    Connections {
        target: breaks.link
        function onMessage(m) {
            if (m.t !== "break" || breaks.up) return;
            if (!m.trying) {
                full.active = true;
                const busy = full.item.isFull() || Notes.Server.inhibited;
                full.active = false;
                if (busy) { breaks.link.send({ c: "break", do: "later" }); return; }
            }
            breaks.now = m; breaks.main = breaks.where;
            breaks.ends = Date.now() + 700 + m.secs * 1000; breaks.remains = m.secs;
            breaks.up = true;
            breaks.link.sound("open");
        }
    }
    function over() {
        if (!up) return;
        up = false; leaving.restart();
        link.sound("back");
        if (!now.trying) link.send({ c: "break", do: "over" });
    }
    Timer {
        interval: 100; repeat: true; running: breaks.up
        onTriggered: {
            breaks.remains = Math.min(breaks.now.secs, (breaks.ends - Date.now()) / 1000);     // by the clock, so a nap of the computer counts too
            if (breaks.remains <= 0) breaks.over();
        }
    }
    Timer { id: leaving; interval: 850 }
    Loader {
        id: full
        active: false
        sourceComponent: TaskManager.TasksModel {
            function isFull() {
                for (let i = 0; i < rowCount(); ++i) {
                    const idx = index(i, 0);
                    if (data(idx, TaskManager.AbstractTasksModel.IsFullScreen) && !data(idx, TaskManager.AbstractTasksModel.IsMinimized)) return true;
                }
                return false;
            }
        }
    }
    Instantiator {
        model: breaks.up || leaving.running ? Qt.application.screens : []
        delegate: Layer {
            id: sheet
            required property var modelData
            property bool moving: false
            on: modelData.name
            at: "full"
            wide: modelData.width; high: modelData.height
            input: breaks.up; keys: breaks.up && on === breaks.main
            onReady: moving = true
            Component.onCompleted: shown = true
            body: Component {
                Break {
                    owner: breaks
                    main: sheet.on === breaks.main
                    on: breaks.up && sheet.moving
                    u: breaks.scaleOf(sheet.on)
                }
            }
        }
    }
}
