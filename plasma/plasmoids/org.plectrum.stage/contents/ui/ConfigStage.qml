import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    property alias cfg_ownWallpaper: own.checked
    property alias cfg_hour12: hour12.checked
    property alias cfg_trail: trail.checked
    property string cfg_role: "auto"

    Kirigami.FormLayout {
        QQC2.CheckBox { id: own; Kirigami.FormData.label: "Background:"; text: "Show my own wallpaper" }
        QQC2.CheckBox { id: trail; Kirigami.FormData.label: "Pointer:"; text: "A trail on the desktop (its style is in the desktop's settings)" }
        QQC2.CheckBox { id: hour12; Kirigami.FormData.label: "Clock:"; text: "12-hour" }
        QQC2.ComboBox {
            Kirigami.FormData.label: "With more screens, this one shows:"
            textRole: "text"; valueRole: "value"
            model: [{ value: "auto", text: "Pick for me" }, { value: "main", text: "Main menu" }, { value: "songs", text: "Song select" },
                    { value: "board", text: "Leaderboard" }, { value: "visualiser", text: "Visualiser" }, { value: "results", text: "Results" },
                    { value: "clock", text: "Big clock" }, { value: "playing", text: "Now playing" }, { value: "calm", text: "Calm" }]
            currentIndex: Math.max(0, indexOfValue(cfg_role))
            onActivated: cfg_role = currentValue
        }
    }
}
