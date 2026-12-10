import QtQuick
import "shared"

// The application launcher: song select with apps in it. An app's actions and recent files are its difficulties.
Item {
    id: page

    property var look
    property var link
    property var apps
    property var finder
    property bool shown: false
    property int category: 0
    property bool leaving: false
    property bool ready: false
    readonly property alias input: select.input
    property bool searching: false
    property bool pending: false        // no answer to the search yet: the old list stays up
    property bool eager: false          // and Enter was already pressed
    signal closed
    onShownChanged: reset()

    function reset() {
        leaving = false;
        ready = false;
        select.text = "";
        category = 0;
        select.reset();
        if (shown) {
            input.forceActiveFocus();
            link.sound("open");
            Qt.callLater(() => page.ready = true);
        }
    }
    function back() {
        link.sound("back");
        if (searching) select.text = ""; else closed();
    }
    function launch(i, sub) {
        if (leaving || i < 0 || i >= select.list.count)
            return;
        leaving = true;
        const act = sub >= 0 ? select.list.itemAtIndex(i)?.subs[sub] : null;
        go.from = select.list.model;
        go.row = i;
        go.act = act;
        link.sound("launch");
        go.restart();
    }
    function answered() {
        patience.stop();
        if (!pending)
            return;
        pending = false;
        select.list.currentIndex = 0;
        if (eager) {
            eager = false;
            launch(0, -1);
        }
    }
    Timer {
        id: patience; interval: 1200
        onTriggered: { if (page.eager) page.link.sound("error"); page.eager = page.pending = false; }
    }
    readonly property int hits: searching && finder.count > 0 ? finder.modelForRow(0).count : 0
    onHitsChanged: if (hits > 0) answered()

    SequentialAnimation {
        id: go
        property var from
        property int row
        property var act
        ParallelAnimation {
            NumberAnimation { target: white; property: "opacity"; from: 0.35; to: 0; duration: 260 }
            NumberAnimation { target: page; property: "opacity"; to: 0; duration: 260; easing.type: Easing.InQuad }
        }
        ScriptAction { script: { go.from.trigger(go.row, go.act ? go.act.id : "", go.act ? go.act.arg : null); page.closed(); page.opacity = 1; } }
    }
    FrameAnimation { running: page.shown; onTriggered: field.time += Math.min(frameTime, 0.05) }

    MouseArea { anchors.fill: parent; onClicked: page.back() }
    Field { id: field; anchors.fill: parent; visible: photo.status !== Image.Ready; look: page.look; unit: select.u }
    Image { id: photo; anchors.fill: parent; source: page.look.pic("background") ? page.look.pic("background").src : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
    Rectangle { anchors.fill: parent; color: "#0d0a14"; opacity: 0.6 }

    SongSelect {
        id: select
        anchors.fill: parent
        look: page.look; link: page.link
        shown: page.shown && page.ready
        model: page.searching && !page.pending ? (page.finder.count > 0 ? page.finder.modelForRow(0) : null) : page.apps.modelForRow(page.category)
        hint: "Enter to open   ·   right-click for more   ·   Tab for categories"
        empty: page.searching && !page.finder.querying && !page.pending ? "Nothing called “" + text + "”." : ""
        describe: (m, i) => ({ title: m.display || "", sub: m.description || "", icon: m.decoration, tag: m.group && page.searching ? m.group : "" })
        subsOf: m => {
            // the app's own actions and recent files first (five at most), then what Plasma offers for every app:
            // pin to task manager, edit application…; separators and headings left out, and "Add to Desktop",
            // which does nothing on Plectrum's desktop (it holds no icons)
            if (!m.hasActionList) return [];
            const own = [], more = [];
            for (const a of m.actionList || []) {
                if (!a.actionId || !a.text || a.type === "separator" || a.type === "title" || a.actionId === "addToDesktop") continue;
                (/^_kicker_(jumpListAction|recentDocument)/.test(a.actionId) ? own : more).push({ text: a.text, id: a.actionId, arg: a.actionArgument });
            }
            return own.slice(0, 5).concat(more.slice(0, 4));
        }
        onTyped: {
            const on = text.trim() !== "";
            page.eager = false;
            if (on !== page.searching) {
                page.pending = on;
                on ? patience.restart() : patience.stop();
                page.searching = on;
            }
            page.finder.query = text;
            sub = -1;
            if (!page.pending)
                list.currentIndex = 0;
        }
        onLaunched: (row, sub) => page.launch(row, sub)
        onClosed: page.closed()
        onKeyed: e => {
            if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) chips.move(e.key === Qt.Key_Tab ? 1 : -1);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) page.pending ? page.eager = true : page.launch(list.currentIndex, sub);
            else if (e.key === Qt.Key_Escape) page.back();
            else return;
            e.accepted = true;
        }
        extras: ListView {
            id: chips
            function move(d) {
                let n = page.category;
                do { n = (n + d + count) % count; } while (n !== 0 && itemAtIndex(n) && !itemAtIndex(n).usable);
                pick(n);
                positionViewAtIndex(n, ListView.Contain);
            }
            function pick(n) { select.text = ""; page.category = n; select.reset(); page.link.sound("select", n); }
            width: 770 * select.u; height: 44 * select.u
            orientation: ListView.Horizontal
            clip: true
            cacheBuffer: 4000
            opacity: page.searching ? 0.3 : 1
            model: page.apps
            delegate: Item {
                id: chip
                required property int index
                required property var model
                readonly property bool usable: !!model.hasChildren
                readonly property bool on: page.category === index && !page.searching
                visible: usable
                width: usable ? tag.width + 30 * select.u : 0
                height: chips.height
                Text { id: tag; anchors.centerIn: parent; text: (chip.index === 0 ? "all" : chip.model.display || "").toLowerCase(); font { family: page.look.font; weight: chip.on ? 700 : 600; pixelSize: 21 * select.u } color: chip.on || area.containsMouse ? "white" : page.look.c.dim }
                Rectangle { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: chip.on ? tag.width : 0; height: 5 * select.u; radius: height / 2; color: page.look.c.accent; Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutExpo } } }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: page.link.sound("hover", chip.index % 8); onClicked: chips.pick(chip.index) }
                scale: area.pressed ? 0.92 : area.containsMouse ? 1.08 : 1
                Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutBack } }
            }
            // more categories than fit: they fade out at the edge instead of being cut off
            Repeater {
                model: 2
                Rectangle {
                    required property int index
                    readonly property bool shown: index ? !chips.atXEnd : !chips.atXBeginning
                    readonly property color base: page.look.c.b5
                    parent: chips
                    x: index ? chips.width - width : 0
                    width: 70 * select.u; height: chips.height
                    opacity: shown ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(base.r, base.g, base.b, index ? 0 : 1) }
                        GradientStop { position: 1; color: Qt.rgba(base.r, base.g, base.b, index ? 1 : 0) }
                    }
                }
            }
        }
    }
    Rectangle { id: white; anchors.fill: parent; color: "white"; opacity: 0; visible: opacity > 0 }
}
