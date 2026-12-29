import QtQuick
import org.kde.pipewire as PipeWire
import org.kde.taskmanager as TaskManager

// A live picture of a window, on Wayland.
Item {
    id: thumb
    property var win                        // the window's uuid
    readonly property bool ready: view.ready
    readonly property size full: view.streamSize
    // brought down to size in two steps, because in one the text in it turns to dots
    Item {
        readonly property int by: Math.max(1, Math.min(4, Math.ceil(thumb.full.width / Math.max(1, thumb.width))))
        width: parent.width * by; height: parent.height * by
        scale: 1 / by; transformOrigin: Item.TopLeft
        layer { enabled: by > 1; smooth: true; mipmap: true }
        PipeWire.PipeWireSourceItem { id: view; anchors.fill: parent; nodeId: cast.nodeId }
    }
    TaskManager.ScreencastingRequest { id: cast; uuid: thumb.win || "" }
}
