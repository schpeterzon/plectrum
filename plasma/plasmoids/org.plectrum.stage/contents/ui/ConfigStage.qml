import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    property alias cfg_ownWallpaper: own.checked
    property alias cfg_hour12: hour12.checked
    property alias cfg_trail: trail.checked

    Kirigami.FormLayout {
        QQC2.CheckBox { id: own; Kirigami.FormData.label: "Background:"; text: "Show my own wallpaper" }
        QQC2.CheckBox { id: trail; Kirigami.FormData.label: "Pointer:"; text: "Draw the skin's trail on the desktop" }
        QQC2.CheckBox { id: hour12; Kirigami.FormData.label: "Clock:"; text: "12-hour" }
    }
}
