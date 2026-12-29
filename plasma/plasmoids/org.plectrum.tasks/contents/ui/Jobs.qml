import QtQuick
import org.kde.notificationmanager as NotificationManager

// How far along each app's jobs are: { app: 0..1 }. Plasma's own list of file copies, downloads and the like.
Item {
    id: jobs
    property var busy: ({})
    function look() {
        const all = {}, n = NotificationManager.Notifications;
        for (let i = 0; i < list.count; ++i) {
            const at = list.index(i, 0), app = String(list.data(at, n.DesktopEntryRole) || "");
            if (!app || list.data(at, n.JobStateRole) !== n.JobStateRunning) continue;
            all[app] = Math.min(all[app] === undefined ? 1 : all[app], (list.data(at, n.PercentageRole) || 0) / 100);
        }
        if (JSON.stringify(all) !== JSON.stringify(busy)) busy = all;
    }
    NotificationManager.Notifications {
        id: list
        showNotifications: false
        showJobs: true
        onDataChanged: later.start()
        onCountChanged: later.start()
    }
    Timer { id: later; interval: 120; onTriggered: jobs.look() }
}
