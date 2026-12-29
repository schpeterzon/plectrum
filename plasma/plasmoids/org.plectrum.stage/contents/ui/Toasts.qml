import QtQuick
import org.kde.notificationmanager as Notes
import org.kde.taskmanager as TaskManager

// Notifications, flying in the way osu!'s do. KDE still runs them: what may pop up, for how long, and what stays in the history
// follow its settings. This only puts KDE's own popup away the moment it is made, and shows the same thing its own way.
Item {
    id: toasts
    property var skin
    property var link
    property string where: ""           // the screen to come up on
    property var scaleOf                // how big things are there
    property string home: ""
    property real u: 1
    property bool moving: false         // the window is on the screen
    readonly property bool leftward: prefs.popupPosition === Notes.Settings.TopLeft || prefs.popupPosition === Notes.Settings.BottomLeft
    readonly property bool low: prefs.popupPosition === Notes.Settings.BottomLeft || prefs.popupPosition === Notes.Settings.BottomCenter || prefs.popupPosition === Notes.Settings.BottomRight
    readonly property int patience: prefs.popupTimeout
    readonly property bool keepJobs: prefs.permanentJobPopups
    property bool over: false           // the pointer is on one of them: they all wait
    property bool typing: false         // an answer is being written in one of them
    property int count: 0
    property int combo: 0

    Notes.Settings { id: prefs }
    readonly property bool quiet: Notes.Server.inhibited

    // what KDE would pop up now: the same rules as in its own notifications widget
    Notes.Notifications {
        id: news
        showExpired: false
        showDismissed: false
        showAddedDuringInhibition: false
        blacklistedDesktopEntries: prefs.popupBlacklistedApplications
        blacklistedNotifyRcNames: prefs.popupBlacklistedServices
        whitelistedDesktopEntries: toasts.quiet ? prefs.doNotDisturbPopupWhitelistedApplications : []
        whitelistedNotifyRcNames: toasts.quiet ? prefs.doNotDisturbPopupWhitelistedServices : []
        showJobs: prefs.jobsInNotifications
        groupMode: Notes.Notifications.GroupDisabled
        urgencies: (!toasts.quiet || prefs.criticalPopupsInDoNotDisturbMode ? Notes.Notifications.CriticalUrgency : 0)
            | (!toasts.quiet ? Notes.Notifications.NormalUrgency : 0) | (!toasts.quiet && prefs.lowPriorityPopups ? Notes.Notifications.LowUrgency : 0)
        onRowsInserted: (parent, first, last) => {
            if (!toasts.awake) return;
            // Out of KDE's sight at once, before its popup is on the screen (its sound has played by then, as its own list was
            // here first). Not "expired" as far as the app is told: its buttons still have to work.
            // What came during Do Not Disturb turns up here when that is over. Not one by one then: KDE says how many there were.
            const held = idx => !Notes.Server.inhibited && news.data(idx, Notes.Notifications.WasAddedDuringInhibitionRole);
            const mine = [];
            for (let i = first; i <= last; ++i) if (!held(news.index(i, 0))) mine.push(news.index(i, 0));
            if (!mine.length) return;
            const keys = mine.map(idx => toasts.keyOf(news, idx));
            for (const idx of mine.reverse()) { if (toasts.keyOf(news, idx).startsWith("job ")) news.expire(idx); else news.setData(idx, true, Notes.Notifications.ExpiredRole); }
            toasts.fresh.push(...keys);
            Qt.callLater(toasts.take);
        }
    }
    // everything there is, to read from and to act on
    Notes.Notifications {
        id: all
        showExpired: true
        showDismissed: true
        showAddedDuringInhibition: true
        showJobs: true
        groupMode: Notes.Notifications.GroupDisabled
        urgencies: Notes.Notifications.CriticalUrgency | Notes.Notifications.NormalUrgency | Notes.Notifications.LowUrgency
        onDataChanged: (from, to) => {
            if (!toasts.count) return;
            for (let i = from.row; i <= to.row; ++i) toasts.touched(toasts.keyOf(all, all.index(i, 0)));
        }
        onRowsAboutToBeRemoved: (parent, first, last) => {
            if (!toasts.count) return;
            for (let i = first; i <= last; ++i) toasts.withdrawn(toasts.keyOf(all, all.index(i, 0)));
        }
    }
    // Where a job puts its files. Through a delegate, never with data(JobDetailsRole): QML would own the job it gets that way,
    // delete it at the next garbage collection, and Plasma would crash.
    Instantiator {
        id: jobs
        model: Notes.Notifications { showNotifications: false; showExpired: true; showDismissed: true; showJobs: prefs.jobsInNotifications; groupMode: Notes.Notifications.GroupDisabled }
        delegate: QtObject { required property string notificationId; required property var jobDetails }
    }
    function whereTo(key) {
        for (let i = 0; i < jobs.count; ++i) { const j = jobs.objectAt(i); if (j && "job " + j.notificationId === key) return j.jobDetails ? String(j.jobDetails.effectiveDestUrl || "") : ""; }
        return "";
    }
    property bool awake: false
    Component.onCompleted: Qt.callLater(() => { awake = true; })        // the ones that are up already stay KDE's
    property var fresh: []
    signal touched(string key)
    signal withdrawn(string key)

    function keyOf(model, idx) { return (model.data(idx, Notes.Notifications.TypeRole) === Notes.Notifications.JobType ? "job " : "note ") + model.data(idx, Notes.Notifications.IdRole); }
    function find(key) {
        for (let i = all.rowCount() - 1; i >= 0; --i) { const idx = all.index(i, 0); if (keyOf(all, idx) === key) return idx; }
        return null;
    }
    function read(key, role) { const idx = find(key); return idx ? all.data(idx, role) : undefined; }

    ListModel { id: list }
    function take() {
        const keys = fresh;
        fresh = [];
        for (const key of keys) {
            const idx = find(key);
            if (!idx) continue;
            if (!key.startsWith("job ")) all.stopTimeout(idx);      // how long it stays is for this one to say now
            let known = false;
            for (let i = 0; i < list.count; ++i) if (list.get(i).key === key) known = true;
            if (known) continue;
            if (!count) { home = where; u = scaleOf(where); }
            list.insert(0, { key: key, nth: combo++ });
            count = list.count;
        }
        crowded();
    }
    signal crowded()                    // more than there is room for: the oldest that can go, goes

    // how one of them ends: "time" ran out, the user put it away ("close"), or it is done with ("used")
    function end(key, how) {
        const idx = find(key);
        if (!idx) return;
        const job = key.startsWith("job "), N = Notes.Notifications;
        if (job && all.data(idx, N.JobStateRole) !== N.JobStateStopped) { all.setData(idx, true, N.DismissedRole); return; }      // goes on in the tray
        if (how === "close") { all.close(idx); return; }
        if (how === "used" || job) return;
        const usable = all.data(idx, N.HasDefaultActionRole) || (all.data(idx, N.ActionLabelsRole) || []).length > 0 || all.data(idx, N.HasReplyActionRole);
        if (!all.data(idx, N.ResidentRole) && !(usable && !all.data(idx, N.TransientRole))) all.expire(idx);        // else it stays usable in the history
    }
    function drop(key) {
        for (let i = 0; i < list.count; ++i) if (list.get(i).key === key) { list.remove(i); break; }
        count = list.count;
        if (!count) { over = typing = false; }
    }
    function manner(idx) { return all.data(idx, Notes.Notifications.ResidentRole) ? Notes.Notifications.None : Notes.Notifications.Close; }
    // a click on it. False when there was nothing to do
    function open(key) {
        const idx = find(key), N = Notes.Notifications;
        if (!idx) return false;
        if (all.data(idx, N.HasDefaultActionRole)) { all.invokeDefaultAction(idx, manner(idx)); return true; }
        if (key.startsWith("job ")) {
            const url = whereTo(key);
            if (all.data(idx, N.JobStateRole) !== N.JobStateStopped || !url) return false;
            Qt.openUrlExternally(url); all.close(idx);
            return true;
        }
        const urls = all.data(idx, N.UrlsRole) || [];
        if (urls.length) { openUrl(key, urls[0]); return true; }
        const app = all.data(idx, N.DesktopEntryRole);
        if (app) { windows.app = app; windows.active = true; all.close(idx); return true; }
        return false;
    }
    function openUrl(key, url) { Qt.openUrlExternally(url); const idx = find(key); if (idx && manner(idx) === Notes.Notifications.Close) all.close(idx); }
    function act(key, name) { const idx = find(key); if (idx) all.invokeAction(idx, name, manner(idx)); }
    function answer(key, text) { const idx = find(key); if (idx) all.reply(idx, text, manner(idx)); }
    function configure(key) { const idx = find(key); if (idx) all.configure(idx); }
    function seen(key) { const idx = find(key); if (idx) all.setData(idx, true, Notes.Notifications.ReadRole); }
    function job(key, what) { const idx = find(key); if (!idx) return; if (what === "pause") all.suspendJob(idx); else if (what === "go") all.resumeJob(idx); else all.killJob(idx); }

    // no action of its own: the app's window comes to the front, as with KDE's popup
    Loader {
        id: windows
        property string app: ""
        active: false
        onLoaded: Qt.callLater(() => { item.raise(app); active = false; })
        sourceComponent: TaskManager.TasksModel {
            sortMode: TaskManager.TasksModel.SortLastActivated
            function raise(app) {
                for (let i = 0; i < rowCount(); ++i) {
                    const idx = index(i, 0);
                    if (data(idx, TaskManager.AbstractTasksModel.IsWindow) && data(idx, TaskManager.AbstractTasksModel.AppId) === app + ".desktop") { requestActivate(idx); return; }
                }
            }
        }
    }

    property real tall: 0               // of all of them together
    onTallChanged: if (tall > layer.room) layer.room = tall; else fit.restart()
    Timer { id: fit; interval: 700; onTriggered: layer.room = toasts.tall }
    Layer {
        id: layer
        property real room: 0
        on: toasts.home
        at: (toasts.leftward ? "left" : "right") + (toasts.low ? " low" : "")
        kind: "notification"
        input: true
        asks: toasts.typing
        shown: toasts.count > 0
        wide: 560 * toasts.u
        high: Math.max(120 * toasts.u, room)
        onReady: toasts.moving = true
        onShownChanged: if (!shown) toasts.moving = false
        body: Component {
            Item {
                id: stack
                readonly property var owner: toasts
                Binding { target: all; property: "window"; value: stack.Window.window }      // lets the app you go to come to the front
                HoverHandler { onHoveredChanged: toasts.over = hovered }
                function lay() {
                    const cards = [];
                    for (let i = 0; i < cardsOf.count; ++i) { const c = cardsOf.itemAt(i); if (c && !c.leaving) cards.push(c); }
                    let y = 18 * toasts.u;
                    for (const c of cards) { c.slot = y; y += c.height + 14 * toasts.u; }
                    toasts.tall = y + 26 * toasts.u;
                }
                Connections {
                    target: toasts
                    function onCrowded() {
                        const cards = [];
                        for (let i = 0; i < cardsOf.count; ++i) { const c = cardsOf.itemAt(i); if (c && !c.leaving) cards.push(c); }
                        for (let i = cards.length - 1, over = cards.length - 4; i > 0 && over > 0; --i) if (cards[i].patience > 0) { cards[i].leave("time"); --over; }
                    }
                }
                Repeater {
                    id: cardsOf
                    model: list
                    Toast {
                        required property int nth
                        toasts: stack.owner
                        tone: toasts.skin.combo(nth)
                        width: 470 * toasts.u
                        x: toasts.leftward ? 26 * toasts.u : stack.width - width - 26 * toasts.u
                        low: toasts.low
                        onPlaced: Qt.callLater(stack.lay)
                    }
                }
            }
        }
    }
}
