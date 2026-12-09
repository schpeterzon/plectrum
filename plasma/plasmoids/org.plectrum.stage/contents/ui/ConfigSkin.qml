import QtQuick
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import "shared"

// Clicking a skin changes the desktop at once; there is nothing to apply.
KCM.AbstractKCM {
    id: page
    property bool cfg_ownWallpaper
    property bool cfg_hour12
    property bool cfg_trail

    Look { id: look; skin: link.look }
    Link { id: link }
    Rectangle {
        anchors { fill: parent; margins: Kirigami.Units.largeSpacing }
        radius: 12
        color: look.c.b5
        SkinList {
            anchors { fill: parent; margins: 18 }
            look: look; link: link; u: Kirigami.Units.gridUnit / 24
            visible: link.online
            Component.onCompleted: if (link.online) load()
        }
        Text {
            anchors.centerIn: parent
            visible: !link.online
            text: "Plectrum is not running. Try: systemctl --user start plectrum-band"
            color: "white"
        }
    }
}
