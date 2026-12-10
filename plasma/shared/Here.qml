import QtQuick
import QtQuick.Window

// Where a full-screen menu should open: on the screen the pointer is on. An item in this hidden window, moved to that
// screen, is what the menu takes as its visualParent (the menu follows its visual parent's screen).
Window {
    id: here
    property var link
    property Item fallback                  // where it opens when we do not know where the pointer is
    property string at: ""                 // the screen it last aimed at
    // tell the screens around it to dim while the menu is up
    function dim(on) { if (link) link.send({ c: "dim", on: on, screen: at }); }
    flags: Qt.Tool | Qt.FramelessWindowHint
    visible: false
    width: 1; height: 1
    color: "transparent"
    Item { id: spot }
    function aim() {
        const name = link ? link.pointer : "", all = Qt.application.screens;
        for (let i = 0; i < all.length; ++i)
            if (all[i].name === name) { screen = all[i]; at = name; return spot; }
        at = "";
        return fallback;
    }
}
