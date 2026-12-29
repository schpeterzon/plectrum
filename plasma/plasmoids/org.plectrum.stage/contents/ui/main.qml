import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

ContainmentItem {
    id: root

    readonly property rect usable: {
        const r = Plasmoid.availableScreenRect;
        return r && r.width > 0 ? r : Qt.rect(0, 0, width, height);
    }

    // Where this screen sits among the others. The main screen (the first) has the main menu; each other screen shows one
    // thing, picked by right-clicking it. Left to itself, the second screen gets the song select, the third the
    // visualiser, the rest the triangles.
    readonly property int screenNo: Plasmoid.screen >= 0 && Plasmoid.screen < 64 ? Plasmoid.screen : 0
    readonly property var spread: {
        const all = Qt.application.screens;
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (let i = 0; i < all.length; ++i) {
            const s = all[i];
            x0 = Math.min(x0, s.virtualX); y0 = Math.min(y0, s.virtualY);
            x1 = Math.max(x1, s.virtualX + s.width); y1 = Math.max(y1, s.virtualY + s.height);
        }
        if (all.length < 2)
            return { many: false, origin: Qt.point(0, 0), size: Qt.size(width, height) };
        return { many: true, origin: Qt.point(root.Screen.virtualX - x0, root.Screen.virtualY - y0), size: Qt.size(x1 - x0, y1 - y0) };
    }
    readonly property var roles: [["main", "Main menu"], ["songs", "Song select"], ["board", "Leaderboard"], ["visualiser", "Visualiser"], ["results", "Results"],
        ["clock", "Big clock"], ["playing", "Now playing"], ["calm", "Calm"]]
    readonly property string role: {
        if (!spread.many) return "main";
        const r = Plasmoid.configuration.role;
        if (roles.some(x => x[0] === r)) return r;
        return screenNo === 0 ? "main" : screenNo === 1 ? "songs" : screenNo === 2 ? "visualiser" : "calm";
    }

    // right-click the desktop: what this screen shows
    PlasmaCore.ActionGroup { id: choice }
    component RoleAction: PlasmaCore.Action {
        property int which
        text: "This screen: " + root.roles[which][1]
        checkable: true
        checked: root.role === root.roles[which][0]
        visible: root.spread.many
        actionGroup: choice
        onTriggered: Plasmoid.configuration.role = root.roles[which][0]
    }
    Plasmoid.contextualActions: [
        RoleAction { which: 0 }, RoleAction { which: 1 }, RoleAction { which: 2 }, RoleAction { which: 3 }, RoleAction { which: 4 },
        RoleAction { which: 5 }, RoleAction { which: 6 }, RoleAction { which: 7 },
        PlasmaCore.Action { isSeparator: true; visible: root.spread.many },
        PlasmaCore.Action {
            text: "Customise this screen…"
            icon.name: "configure"
            visible: root.spread.many && root.role !== "main"
            onTriggered: if (screen.item && screen.item.customise) screen.item.customise()
        },
        PlasmaCore.Action {
            text: "Move things on this screen"
            icon.name: "transform-move"
            visible: root.spread.many && ["visualiser", "results", "clock", "playing", "board"].indexOf(root.role) >= 0
            onTriggered: if (screen.item && screen.item.arrange) screen.item.arrange()
        },
        PlasmaCore.Action { isSeparator: true; visible: root.spread.many && root.role !== "main" }
    ]

    Loader {
        id: screen
        anchors.fill: parent
        sourceComponent: root.role === "main" ? stage : side
    }
    readonly property Item washer: wash
    Wash { id: wash; anchors.fill: parent; of: screen.item }        // a new skin, on its way over the desktop
    Component {
        id: stage
        Stage {
            wash: root.washer
            usable: root.usable
            asleep: root.hidden
            ownWallpaper: Plasmoid.configuration.ownWallpaper
            hour12: Plasmoid.configuration.hour12
            trail: Plasmoid.configuration.trail
            onConfigure: (key, value) => Plasmoid.configuration[key] = value
            screenName: root.Screen.name
            screenIndex: root.screenNo
            origin: root.spread.origin
            desktop: root.spread.size
            desk: root.desk; desks: root.desks
            many: root.spread.many
        }
    }
    Component {
        id: side
        Side {
            wash: root.washer
            usable: root.usable
            asleep: root.hidden
            ownWallpaper: Plasmoid.configuration.ownWallpaper
            role: root.role
            roles: root.roles
            conf: Plasmoid.configuration
            hour12: Plasmoid.configuration.hour12
            screenName: root.Screen.name
            screenIndex: root.screenNo
            origin: root.spread.origin
            desktop: root.spread.size
            desk: root.desk; desks: root.desks
        }
    }

    // Stop drawing while a maximised or fullscreen window hides the desktop. "Show desktop" pushes such a window aside
    // without minimising it, so ask for that too; and where the pointer is on the page, the page is on show.
    readonly property bool hidden: windows.covered && !(shown.item && shown.item.on) && !over.hovered
    HoverHandler { id: over }
    Loader { id: shown; source: "Shown.qml" }
    // above the windows: volume and brightness, the virtual desktop you came to
    Loader { active: root.screenNo === 0; source: "Over.qml"; onLoaded: { item.home = Qt.binding(() => root.Screen.name); item.hour12 = Qt.binding(() => Plasmoid.configuration.hour12); } }
    // where you are among the virtual desktops, for the picture behind them
    readonly property point desk: {
        const i = desktops.desktopIds.indexOf(desktops.currentDesktop), across = Math.max(1, Math.ceil(desktops.numberOfDesktops / Math.max(1, desktops.desktopLayoutRows)));
        return i < 0 ? Qt.point(0, 0) : Qt.point(i % across, Math.floor(i / across));
    }
    readonly property size desks: { const down = Math.max(1, desktops.desktopLayoutRows); return Qt.size(Math.max(1, Math.ceil(desktops.numberOfDesktops / down)), down); }
    TaskManager.VirtualDesktopInfo { id: desktops }
    TaskManager.ActivityInfo { id: activities }
    TaskManager.TasksModel {
        id: windows
        property bool covered: false
        function look() {
            let hidden = false;
            for (let i = 0; i < count && !hidden; ++i) {
                const t = index(i, 0);
                hidden = !data(t, TaskManager.AbstractTasksModel.IsMinimized)
                    && (data(t, TaskManager.AbstractTasksModel.IsMaximized) || data(t, TaskManager.AbstractTasksModel.IsFullScreen)) === true;
            }
            covered = hidden;
        }
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: true
        virtualDesktop: desktops.currentDesktop
        filterByActivity: true
        activity: activities.currentActivity
        filterByScreen: true
        screenGeometry: Plasmoid.screenGeometry
        onCountChanged: later.restart()
        onDataChanged: later.restart()
        onVirtualDesktopChanged: later.restart()
    }
    Timer { id: later; interval: 120; onTriggered: windows.look() }
}
