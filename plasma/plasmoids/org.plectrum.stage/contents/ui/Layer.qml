import QtQuick

// A small window of our own above all the others (and above a fullscreen game), without a frame or a place in the taskbar.
// What is in it is `body`. With `input` it takes the pointer, with `keys` the keyboard; else it is only there to look at.
Loader {
    id: layer
    property Component body
    property bool shown: false
    property string at: "bottom"        // bottom, corner (bottom left), right or left (at the top, or "right low"), or full
    property real wide: 0
    property real high: 0
    property bool input: false
    property bool keys: false
    property bool asks: false           // takes the keyboard when you click in it
    property string kind: "on-screen-display"      // what KWin takes it for: notification, dialog…
    property string on: ""              // the screen, by name; "" is the first one
    readonly property bool there: !!item && item.visible
    signal ready()                      // it is on the screen, so things can start to move

    source: Qt.platform.pluginName.indexOf("wayland") === 0 ? "LayerWayland.qml" : "LayerX11.qml"
    onLoaded: item.layer = layer
    function screenNow() { const all = Qt.application.screens; for (let i = 0; i < all.length; ++i) if (all[i].name === on) return all[i]; return all[0]; }
}
