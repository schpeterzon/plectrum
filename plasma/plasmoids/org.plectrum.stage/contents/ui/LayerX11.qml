import QtQuick
import QtQuick.Window

// X11: a window the window manager leaves alone, on top
Window {
    id: win
    property var layer: null
    readonly property bool wanted: !!layer && layer.shown
    readonly property string at: layer ? layer.at : "bottom"
    onWantedChanged: {
        if (wanted && !visible) screen = layer.screenNow();
        visible = wanted;
        if (wanted) { raise(); if (layer.keys) requestActivate(); }
    }

    transientParent: null
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        | (layer && (layer.keys || layer.asks) ? 0 : Qt.BypassWindowManagerHint | Qt.WindowDoesNotAcceptFocus) | (layer && layer.input ? 0 : Qt.WindowTransparentForInput)
    width: at === "full" ? Screen.width : layer ? layer.wide : 1
    height: at === "full" ? Screen.height : layer ? layer.high : 1
    readonly property real bars: Screen.height - Screen.desktopAvailableHeight       // the panels, whichever side they are on
    x: Screen.virtualX + (at.startsWith("right") ? Screen.width - width : at === "bottom" ? (Screen.width - width) / 2 : 0)
    y: Screen.virtualY + (at === "full" ? 0 : at === "right" || at === "left" ? bars : at.endsWith("low") ? Screen.height - height - bars : Screen.height - height)

    property bool fresh: false
    onVisibleChanged: fresh = visible
    onFrameSwapped: if (fresh) { fresh = false; layer.ready(); }
    Loader { anchors.fill: parent; focus: true; sourceComponent: win.layer ? win.layer.body : null }
}
