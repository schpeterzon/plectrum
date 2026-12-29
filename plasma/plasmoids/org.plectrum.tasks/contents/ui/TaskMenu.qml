import QtQuick
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

// The right-click menu: what the app itself offers first (a new private window, for example), then the window, then the pin.
PlasmaExtras.Menu {
    id: menu
    required property var bar
    required property var tile
    required property int row
    readonly property var at: bar.idx(row)
    readonly property bool window: tile.window
    readonly property string url: String(bar.role(at, "LauncherUrlWithoutIcon") || "")
    readonly property bool pinned: url !== "" && bar.tasks.launcherPosition(url) !== -1
    function is(role) { return bar.role(at, role) === true; }

    placement: ({ [Qt.TopEdge]: PlasmaExtras.Menu.TopPosedLeftAlignedPopup, [Qt.LeftEdge]: PlasmaExtras.Menu.LeftPosedTopAlignedPopup, [Qt.RightEdge]: PlasmaExtras.Menu.RightPosedTopAlignedPopup })[bar.side] || PlasmaExtras.Menu.BottomPosedLeftAlignedPopup
    minimumWidth: tile.width
    function up() { offer(); files(); desk(); bar.menuOpen = true; openRelative(); }
    onStatusChanged: if (status === PlasmaExtras.Menu.Closed) { bar.menuOpen = false; Qt.callLater(destroy); }

    // They are not made as children of the menu: it would take them in by itself, at the end
    function add(where, before, text, icon, act) {
        const m = item.createObject(toDesk, { text: text, icon: icon || "" });
        m.clicked.connect(act);
        where.addMenuItem(m, before);
        return m;
    }
    function files() {
        const list = bar.recent[tile.app] || [];
        for (const f of list) add(last, null, f.name.replace(/&/g, "&&"), f.icon, () => { bar.mark(tile.app, window); bar.wire.sound("launch"); bar.tasks.requestOpenUrls(at, [f.url]); });
    }
    // the daemon sends these ahead of time (main.qml, want): the menu cannot change once it is up
    function offer() {
        for (const o of bar.offers[tile.app] || [])
            add(menu, ownEnd, o.name, o.icon, () => { bar.mark(tile.app, window); bar.wire.send({ c: "offer", app: tile.app, id: o.id }); });
    }
    function desk() {
        if (!toDesk.visible) return;
        const names = desks.desktopNames, on = bar.role(at, "VirtualDesktops") || [];
        add(sub, null, "All desktops", "", () => bar.tasks.requestVirtualDesktops(at, []));
        desks.desktopIds.forEach((id, i) => { const m = add(sub, null, names[i], "", () => bar.tasks.requestVirtualDesktops(at, [id])); m.checkable = true; m.checked = on.indexOf(id) >= 0; });
    }
    readonly property Component item: Component { PlasmaExtras.MenuItem {} }
    readonly property TaskManager.VirtualDesktopInfo desks: TaskManager.VirtualDesktopInfo {}

    PlasmaExtras.MenuItem { id: ownEnd; separator: true; visible: (menu.bar.offers[menu.tile.app] || []).length > 0 }
    PlasmaExtras.MenuItem {
        text: menu.window ? "New window" : "Start"
        icon: menu.window ? "window-new" : "media-playback-start"
        visible: menu.window ? menu.is("CanLaunchNewInstance") : true
        onClicked: { menu.bar.mark(menu.tile.app, menu.window); menu.bar.wire.sound("launch"); menu.window ? menu.bar.tasks.requestNewInstance(menu.at) : menu.bar.tasks.requestActivate(menu.at); }
    }
    PlasmaExtras.MenuItem {
        id: toLast
        text: "Recent files"
        icon: "document-open-recent"
        visible: (menu.bar.recent[menu.tile.app] || []).length > 0
        readonly property PlasmaExtras.Menu last: PlasmaExtras.Menu { id: last; visualParent: toLast.action }
    }
    PlasmaExtras.MenuItem {
        text: menu.pinned ? "Unpin from the taskbar" : "Pin to the taskbar"
        icon: menu.pinned ? "window-unpin" : "window-pin"
        visible: menu.url !== ""
        onClicked: menu.pinned ? menu.bar.tasks.requestRemoveLauncher(menu.url) : menu.bar.tasks.requestAddLauncher(menu.url)
    }
    PlasmaExtras.MenuItem { separator: true; visible: menu.window }
    PlasmaExtras.MenuItem {
        id: toDesk
        text: "Move to desktop"
        icon: "virtual-desktops"
        visible: menu.window && menu.desks.numberOfDesktops > 1 && menu.is("IsVirtualDesktopsChangeable")
        readonly property PlasmaExtras.Menu sub: PlasmaExtras.Menu { id: sub; visualParent: toDesk.action }
    }
    PlasmaExtras.MenuItem {
        text: menu.is("IsMinimized") ? "Bring back" : "Minimise"
        icon: "window-minimize"
        visible: menu.window && menu.is("IsMinimizable")
        onClicked: menu.bar.tasks.requestToggleMinimized(menu.at)
    }
    PlasmaExtras.MenuItem {
        text: "Maximise"
        icon: "window-maximize"
        checkable: true; checked: menu.is("IsMaximized")
        visible: menu.window && menu.is("IsMaximizable")
        onClicked: menu.bar.tasks.requestToggleMaximized(menu.at)
    }
    PlasmaExtras.MenuItem {
        text: "Keep above the others"
        icon: "window-keep-above"
        checkable: true; checked: menu.is("IsKeepAbove")
        visible: menu.window
        onClicked: menu.bar.tasks.requestToggleKeepAbove(menu.at)
    }
    PlasmaExtras.MenuItem {
        text: "Fullscreen"
        icon: "view-fullscreen"
        checkable: true; checked: menu.is("IsFullScreen")
        visible: menu.window && menu.is("IsFullScreenable")
        onClicked: menu.bar.tasks.requestToggleFullScreen(menu.at)
    }
    PlasmaExtras.MenuItem { separator: true }
    PlasmaExtras.MenuItem { text: "Taskbar settings…"; icon: "configure"; onClicked: menu.bar.settings() }
    PlasmaExtras.MenuItem {
        text: menu.tile.group ? "Close all " + menu.tile.amount : "Close"
        icon: "window-close"
        visible: menu.window && menu.is("IsClosable")
        onClicked: { menu.bar.wire.sound("back"); menu.bar.tasks.requestClose(menu.at); }
    }
}
