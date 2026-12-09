import QtQuick
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

ContainmentItem {
    id: root

    readonly property rect usable: {
        const r = Plasmoid.availableScreenRect;
        return r && r.width > 0 ? r : Qt.rect(0, 0, width, height);
    }

    Stage {
        anchors.fill: parent
        usable: root.usable
        asleep: windows.covered
        ownWallpaper: Plasmoid.configuration.ownWallpaper
        hour12: Plasmoid.configuration.hour12
        trail: Plasmoid.configuration.trail
        onConfigure: (key, value) => Plasmoid.configuration[key] = value
    }

    // stop drawing while a maximised or fullscreen window hides the desktop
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
