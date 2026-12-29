import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.workspace.dbus as DBus
import org.kde.taskmanager as TaskManager
import "shared"

// The taskbar. The windows and the pins come from Plasma's own task model; how they look is Plectrum's: hit circles,
// a slider with a ball that rolls to the window you use, plates like the song list's, or just the icons.
// Every setting (task_... in band.conf) reaches it at once, from the main menu's settings under Taskbar.
PlasmoidItem {
    id: root

    readonly property var cfg: link.config
    readonly property string style: cfg.task_style || "circles"
    readonly property string titles: upright ? "off" : (cfg.task_titles || "auto") !== "auto" ? cfg.task_titles : style === "plates" ? "all" : "off"
    readonly property string colours: cfg.task_colours || "combo"
    readonly property bool centred: cfg.task_align === "centre"
    readonly property bool bouncy: cfg.task_beat !== false
    readonly property bool numbers: cfg.task_numbers === true
    readonly property bool flies: cfg.fly !== false         // KWin's effect plectrum_fly brings minimised windows here
    readonly property string preview: cfg.task_preview || "pictures"
    readonly property bool upright: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property real thick: upright ? width : height
    readonly property real picWanted: thick * (({ small: 0.46, large: 0.66 })[cfg.task_size] || 0.56)
    readonly property real dotWanted: Math.min(thick * (style === "slider" ? 0.86 : 0.94), picWanted * (style === "circles" ? 1.5 : 1.45))
    readonly property real cellWanted: Math.round(style === "circles" ? dotWanted + thick * 0.14 : style === "slider" ? dotWanted + thick * 0.12 : style === "plates" ? Math.max(thick * 1.1, picWanted * 1.8) : Math.max(thick * 0.94, picWanted * 1.6))
    // more apps than fit: first they move closer together, then they get smaller, and only then the row scrolls
    readonly property real squeeze: Math.max(0.62, Math.min(1, (full.long - 2) / Math.max(1, windows.count * cellWanted)))
    property real cell: Math.floor(cellWanted * squeeze)
    Behavior on cell { enabled: !list.fresh; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    readonly property real pic: picWanted * Math.min(1, cell / cellWanted * 1.12)                   // an icon
    readonly property real dot: Math.min(cell * 1.02, dotWanted)                                    // the circle or the ball round it
    readonly property real lean: upright ? 0 : 0.2
    readonly property real gap: thick * 0.045
    // the side the windows are on: that is where the small lights sit
    readonly property int side: Plasmoid.location === PlasmaCore.Types.BottomEdge ? Qt.TopEdge : Plasmoid.location === PlasmaCore.Types.LeftEdge ? Qt.RightEdge : Plasmoid.location === PlasmaCore.Types.RightEdge ? Qt.LeftEdge : Qt.BottomEdge

    readonly property alias theme: look
    readonly property alias wire: link
    readonly property alias tasks: windows
    readonly property alias titled: full.titled
    property Item now: null                 // the tile of the window in front
    property Item held: null                // the tile being dragged
    property bool menuOpen: false
    property bool gaming: false             // the window in front is fullscreen: hold still
    property real pulse: 0                  // 1 on the beat, then falling
    property var started: ({})              // app -> when it was started, until its window is there
    property var badges: ({})               // app -> { n, p, u }: from the apps themselves, through the daemon
    property var recent: ({})               // app -> the files it had open last
    property var offers: ({})               // app -> what its .desktop file offers for the right-click menu
    readonly property var jobs: work.item ? work.item.busy : ({})

    preferredRepresentation: fullRepresentation
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    Plasmoid.status: windows.anyTaskDemandsAttention ? PlasmaCore.Types.RequiresAttentionStatus : PlasmaCore.Types.ActiveStatus
    Plasmoid.contextualActions: [
        PlasmaCore.Action { text: "Taskbar settings"; icon.name: "configure"; onTriggered: root.settings() }
    ]

    Look { id: look; skin: link.look }
    Link {
        id: link
        frames: root.bouncy && !!np && np.playing && !root.gaming && root.visible
        property real last: -1
        onFrame: f => {
            const b = f.q ? -1 : f.b / 1000;
            if (b >= 0 && last >= 0 && b < last - 0.5) { fall.duration = Math.max(200, Math.min(900, f.l || (f.s > 0 ? 60000 / f.s : 500))); fall.restart(); }
            last = b;
        }
        onMessage: m => {
            if (m.t === "badges") root.badges = m.list;
            else if (m.t === "hello") send({ c: "bar", "do": "here" });
            else if (m.t === "offers") { const all = Object.assign({}, root.offers), files = Object.assign({}, root.recent); all[m.app] = m.list; files[m.app] = m.files || []; root.offers = all; root.recent = files; }
            else if (m.t === "tasknumber" && !Plasmoid.configuration.onlyScreen) root.activateTaskAtIndex(m.at);
            else if (m.t === "pin" && !Plasmoid.configuration.onlyScreen) m.on ? windows.requestAddLauncher(m.url) : windows.requestRemoveLauncher(m.url);
        }
        onOnlineChanged: if (online) root.tellPins()
    }
    NumberAnimation { id: fall; target: root; property: "pulse"; from: 1; to: 0; easing.type: Easing.OutQuad }

    TaskManager.VirtualDesktopInfo { id: desktops }
    TaskManager.ActivityInfo { id: activities }
    TaskManager.TasksModel {
        id: windows
        virtualDesktop: desktops.currentDesktop
        activity: activities.currentActivity
        screenGeometry: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        filterByVirtualDesktop: root.cfg.task_desktop !== false
        filterByScreen: Plasmoid.configuration.onlyScreen
        filterByActivity: true
        groupMode: root.cfg.task_group === false ? TaskManager.TasksModel.GroupDisabled : TaskManager.TasksModel.GroupApplications
        groupInline: false
        separateLaunchers: true         // the pins stay in their order, and a pin's window opens in its place
        launchInPlace: true
        hideActivatedLaunchers: true
        sortMode: TaskManager.TasksModel.SortManual
        Component.onCompleted: { launcherList = Plasmoid.configuration.launchers; begin.start(); }
        onActiveTaskChanged: front.restart()
        onDataChanged: front.restart()
        onLauncherListChanged: {
            Plasmoid.configuration.launchers = launcherList;
            Plasmoid.configuration.writeConfig();
            root.tellPins();
        }
    }
    Timer {         // the windows that are already open come a moment after the pins, at the end of the row; sorting anew puts them on their pins
        id: begin; interval: 160
        onTriggered: { windows.sortMode = TaskManager.TasksModel.SortDisabled; windows.sortMode = TaskManager.TasksModel.SortManual; list.model = windows; }
    }
    Timer {
        id: front; interval: 250
        onTriggered: { const at = windows.activeTask; root.gaming = at.valid && root.role(at, "IsFullScreen") === true; }
    }
    Connections {
        target: Plasmoid.configuration
        function onLaunchersChanged() { if (String(windows.launcherList) !== String(Plasmoid.configuration.launchers)) windows.launcherList = Plasmoid.configuration.launchers; }
    }
    // file copies and other jobs, for the progress round an app (Dolphin's, for one)
    Loader { id: work; source: "Jobs.qml" }

    // ------------------------------------------------------------ what a click does
    function idx(i, child) { return child === undefined || child < 0 ? windows.makeModelIndex(i) : windows.makeModelIndex(i, child); }
    function role(at, name) { return windows.data(at, TaskManager.AbstractTasksModel[name]); }
    function tellPins() { if (!Plasmoid.configuration.onlyScreen) link.send({ c: "pins", list: windows.launcherList }); }
    function settings() { link.send({ c: "goto", at: "taskbar" }); }
    property var asked: ({})                // app -> when: once every few seconds is enough, the files change
    function want(app) { const now = Date.now(); if (app && !(now - asked[app] < 4000)) { asked[app] = now; link.send({ c: "offers", app: app }); } }
    // running: it has a window already and may well open the file in that one, so do not wait long for another
    function mark(app, running) { const all = Object.assign({}, started); all[app] = Date.now() + (running ? 2600 : 15000); started = all; tidy.next(); }
    function unmark(app) { if (!(app in started)) return false; const all = Object.assign({}, started); delete all[app]; started = all; return true; }
    Timer {         // an app that never shows a window: stop waiting for it
        id: tidy
        function next() { const ends = Object.values(root.started); if (ends.length) { interval = Math.max(50, Math.min(...ends) - Date.now()); restart(); } }
        onTriggered: { const all = {}; for (const a in root.started) if (root.started[a] - Date.now() > 20) all[a] = root.started[a]; root.started = all; next(); }
    }
    // the windows of a group, most recently used first
    function members(i) {
        const at = idx(i), out = [];
        for (let c = 0; c < windows.rowCount(at); ++c) out.push({ child: c, used: role(idx(i, c), "LastActivated"), active: role(idx(i, c), "IsActive") === true });
        return out;
    }
    function press(tile, i, group, active, launcher) {
        const at = idx(i);
        if (launcher) { mark(tile.app); link.sound("launch"); windows.requestActivate(at); return; }
        if (group) {        // in turn, starting with the one you used last
            const all = members(i), on = all.findIndex(w => w.active);
            const next = on >= 0 ? all[(on + 1) % all.length] : all.slice().sort((a, b) => b.used - a.used)[0];
            if (next) windows.requestActivate(idx(i, next.child));
        } else if (active) windows.requestToggleMinimized(at);
        else windows.requestActivate(at);
        link.sound("select", i % 4);
    }
    function second(tile, i, launcher) {        // the middle button
        const what = cfg.task_middle || "new";
        if (what === "off") return;
        if (what === "close" && !launcher) { windows.requestClose(idx(i)); return; }
        mark(tile.app, tile.window);
        link.sound("launch");
        windows.requestNewInstance(idx(i));
    }
    property real turned: 0
    function turn(d) {                          // the wheel: the next window along, groups opened up
        if (cfg.task_wheel === false) return;
        turned += d;
        if (Math.abs(turned) < 120) return;
        const by = turned > 0 ? -1 : 1, all = [];
        turned = 0;
        let on = -1;
        for (let i = 0; i < windows.count; ++i) {
            const at = idx(i);
            if (role(at, "IsLauncher") || role(at, "IsStartup")) continue;
            const inside = role(at, "IsGroupParent") ? windows.rowCount(at) : 0;
            for (let c = inside ? 0 : -1; c < inside || c === -1; ++c) {
                const w = idx(i, c);
                if (role(w, "IsActive")) on = all.length;
                all.push(w);
                if (c === -1) break;
            }
        }
        if (all.length) windows.requestActivate(all[on < 0 ? 0 : (on + by + all.length) % all.length]);
    }
    property var numbered: ({ at: -1, when: 0 })
    function activateTaskAtIndex(i) {           // Meta+1 to Meta+9. Before 6.8 Plasma looks for this very name; the daemon hears the key too
        const tile = list.itemAtIndex(Number(i)), again = numbered.at === Number(i) && Date.now() - numbered.when < 120;
        numbered = { at: Number(i), when: Date.now() };
        if (tile && !again) { tile.hit(); press(tile, tile.index, tile.group, tile.focused, tile.launcher); }
    }
    function highlight(ids) {                   // everything but these windows turns to glass, as with KDE's own taskbar
        DBus.SessionBus.asyncCall({ service: "org.kde.KWin.HighlightWindow", path: "/org/kde/KWin/HighlightWindow", iface: "org.kde.KWin.HighlightWindow", member: "highlightWindows", signature: "(as)", arguments: [ids] });
    }
    function openMenu(tile) {
        tip.hide();
        const menu = right.createObject(root, { bar: root, tile: tile, row: tile.index, visualParent: tile });
        menu.up();
    }
    Component { id: right; TaskMenu {} }

    // where the tiles are, for the minimise animation. Once things have stopped moving.
    function moved() { where.restart(); }
    Timer {
        id: where; interval: 420
        onTriggered: {
            full.settle();
            for (let i = 0; i < list.count; ++i) {
                const t = list.itemAtIndex(i);
                if (!t || t.launcher) continue;
                const p = t.mapToGlobal(0, 0);
                windows.requestPublishDelegateGeometry(root.idx(i), Qt.rect(p.x, p.y, t.width, t.height), t);
            }
        }
    }

    // ------------------------------------------------------------ the row of tiles
    Item {
        id: full
        anchors.fill: parent
        readonly property real long: root.upright ? height : width
        // titles share what the icons leave; when that is too little for a word, there are none
        readonly property int titled: root.titles === "all" ? list.windowsShown : root.titles === "active" ? 1 : 0
        readonly property real titleWanted: root.thick * (root.style === "plates" ? 3.4 : 3.1)
        readonly property real needed: Math.max(windows.count * root.cellWanted + titled * titleWanted, list.contentLong) + 2     // an app that leaves keeps its room until it is gone
        readonly property real titleSize: {
            if (!titled) return 0;
            const w = Math.min(titleWanted, Math.floor((long - 2 - windows.count * root.cell) / titled));
            return w < root.thick * 0.9 ? 0 : w;
        }
        property real shift: 0
        // centred on the panel, not in what the other widgets leave
        function settle() {
            const w = Window.window;
            if (!root.centred || !w) { shift = 0; return; }
            const whole = root.upright ? w.height : w.width, at = mapToItem(null, 0, 0), from = root.upright ? at.y : at.x;
            const inside = Math.min(list.contentLong, long);
            shift = Math.max(0, Math.min(long - inside, whole / 2 - from - inside / 2));
        }
        onLongChanged: settle()
        Component.onCompleted: settle()
    }
    Layout.fillWidth: !upright
    Layout.fillHeight: upright
    Layout.minimumWidth: upright ? 0 : cellWanted * Math.min(3, windows.count)
    Layout.minimumHeight: upright ? cellWanted * Math.min(3, windows.count) : 0
    Layout.preferredWidth: upright ? -1 : centred ? 100000 : full.needed
    Layout.preferredHeight: !upright ? -1 : centred ? 100000 : full.needed
    Layout.maximumWidth: upright || centred ? Infinity : full.needed
    Layout.maximumHeight: !upright || centred ? Infinity : full.needed
    onCentredChanged: { full.settle(); moved(); }

    Bar {
        id: list
        bar: root
        parent: full
        titleSize: full.titleSize
        x: root.upright ? 0 : full.shift
        y: root.upright ? full.shift : 0
        width: root.upright ? full.width : full.width - x
        height: root.upright ? full.height - y : full.height
        onContentLongChanged: full.settle()
        Behavior on x { NumberAnimation { duration: 380; easing.type: Easing.OutExpo } }
        Behavior on y { NumberAnimation { duration: 380; easing.type: Easing.OutExpo } }
    }
    readonly property Tip tip: Tip { bar: root }
}
