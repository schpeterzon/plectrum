import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    property string cfg_finish
    property alias cfg_coverColours: cover.checked
    property alias cfg_ownWallpaper: own.checked
    property alias cfg_hoverStrum: strum.checked
    property alias cfg_hour12: hour12.checked
    readonly property var names: ["auto", "sunburst", "surf", "midnight", "bubblegum"]

    Kirigami.FormLayout {
        QQC2.ComboBox {
            Kirigami.FormData.label: "Finish:"
            model: ["Follow the colour scheme", "Sunburst", "Surf green", "Midnight", "Bubblegum"]
            currentIndex: Math.max(0, names.indexOf(cfg_finish))
            onActivated: i => cfg_finish = names[i]
        }
        QQC2.CheckBox { id: cover; Kirigami.FormData.label: "Backdrop:"; text: "Tint it with the album cover" }
        QQC2.CheckBox { id: own; text: "Show my wallpaper instead" }
        QQC2.CheckBox { id: strum; Kirigami.FormData.label: "Strings:"; text: "Play when the pointer crosses them" }
        QQC2.CheckBox { id: hour12; Kirigami.FormData.label: "Clock:"; text: "12-hour" }
    }
}
