import QtQuick
import org.kde.plasma.core as PlasmaCore

// A live picture of a window, on X11.
Item {
    id: thumb
    property var win                        // the window's number
    readonly property bool ready: view.paintedWidth > 0
    readonly property size full: Qt.size(view.paintedWidth, view.paintedHeight)
    PlasmaCore.WindowThumbnail { id: view; anchors.fill: parent; winId: thumb.win || 0 }
}
