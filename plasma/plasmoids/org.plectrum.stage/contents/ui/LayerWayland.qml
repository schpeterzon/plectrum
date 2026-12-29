import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell

// Wayland: the layer that KDE's own popups are on
Window {
    id: win
    property var layer: null
    readonly property bool wanted: !!layer && layer.shown
    readonly property string at: layer ? layer.at : "bottom"
    onWantedChanged: {
        if (wanted && !visible) { const s = layer.screenNow(); screen = s; x = s.virtualX; y = s.virtualY; }     // with a place on the first screen, Qt would put it back there
        visible = wanted;
    }

    transientParent: null
    color: "transparent"
    flags: Qt.FramelessWindowHint | (layer && layer.input ? 0 : Qt.WindowTransparentForInput)
    width: layer ? layer.wide : 1
    height: layer ? layer.high : 1
    LayerShell.Window.scope: layer ? layer.kind : "on-screen-display"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: ({ bottom: LayerShell.Window.AnchorBottom, corner: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft,
        right: LayerShell.Window.AnchorRight | LayerShell.Window.AnchorTop, "right low": LayerShell.Window.AnchorRight | LayerShell.Window.AnchorBottom,
        left: LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorTop, "left low": LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorBottom,
        full: LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight | LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom })[at]
    LayerShell.Window.exclusionZone: at === "full" ? -1 : 0
    LayerShell.Window.keyboardInteractivity: layer && layer.keys ? LayerShell.Window.KeyboardInteractivityExclusive
        : layer && layer.asks ? LayerShell.Window.KeyboardInteractivityOnDemand : LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.screenConfiguration: LayerShell.Window.ScreenFromQWindow

    property bool fresh: false
    onVisibleChanged: fresh = visible
    onFrameSwapped: if (fresh) { fresh = false; layer.ready(); }
    Loader { anchors.fill: parent; focus: true; sourceComponent: win.layer ? win.layer.body : null }
}
