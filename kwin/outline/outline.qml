// SPDX-License-Identifier: GPL-2.0-or-later
import QtCore
import QtQuick
import QtQuick.Window as QuickWindow
import org.kde.kwin
import org.kde.kirigami as Kirigami

// Where a window will land when you drag it to an edge: the playfield opens from under the window and says what it is.
// KWin loads this file instead of its own grey frame (kwinrc [Outline] QmlPath) and hands it `outline`. The window
// covers the whole screen, so that going from one edge to the next is one movement.
// KWin keeps the file it started with until you log out. So when another look has taken over since (or the switch in
// Plectrum's settings is off), this one steps aside for KDE's frame.
QuickWindow.Window {
    id: win
    property bool gliding: false
    property bool landing: false
    property bool away: false               // Plectrum is not in use: KDE's frame shows instead
    property rect room                      // the screen the zone is on
    property rect area                      // that, without the panels
    property string label
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property int calm: Kirigami.Units.longDuration > 1 ? 1 : 0     // animations are switched off in KDE's settings

    flags: Qt.BypassWindowManagerHint | Qt.FramelessWindowHint | Qt.WindowTransparentForInput
    color: "transparent"
    x: room.x; y: room.y
    width: Math.max(1, room.width); height: Math.max(1, room.height)
    visible: false              // not bound to outline.active: it stays for the landing
    onSceneGraphError: (error, message) => console.warn("plectrum outline:", message)

    Settings {                              // only ever read
        id: kwinrc
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/kwinrc"
    }
    property var kde: null                  // KDE's frame, while it does the work. It follows `outline` by itself
    function handOver() {
        kwinrc.sync();
        const ours = String(kwinrc.value("Outline/QmlPath", "")).startsWith("plectrum/") && String(kwinrc.value("Plugins/plectrum_eventsEnabled", "")) === "true";
        if (ours && kde) {
            kde.destroy();
            kde = null;
        } else if (!ours && !kde) {
            const at = ["kwin-wayland", "kwin"].map(d => String(StandardPaths.locate(StandardPaths.GenericDataLocation, d + "/outline/plasma/outline.qml"))).find(f => f);
            const made = at ? Qt.createComponent(at) : null;
            if (made && made.status === Component.Ready) kde = made.createObject(null);      // not in this window: it would stay as hidden as this one
            else console.warn("plectrum outline: KDE's own is not there", made ? made.errorString() : "");
        }
        return !ours;
    }
    Component.onCompleted: handOver()

    function named(g) {
        const near = (a, b) => Math.abs(a - b) <= 24, a = area, w = g.width, h = g.height;
        const left = near(g.x, a.x), right = near(g.x + w, a.x + a.width), top = near(g.y, a.y), bottom = near(g.y + h, a.y + a.height);
        const wide = left && right, tall = top && bottom;
        if (wide && tall) return "Whole screen";
        if (tall && near(w, a.width / 2)) return left ? "Left half" : right ? "Right half" : "";
        if (wide && near(h, a.height / 2)) return top ? "Top half" : bottom ? "Bottom half" : "";
        if ((left || right) && (top || bottom) && near(w, a.width / 2) && near(h, a.height / 2))
            return (top ? "Top " : "Bottom ") + (left ? "left" : "right") + " quarter";
        return Math.round(w) + " × " + Math.round(h);          // one of your own tiles
    }
    function aim(g) {
        zone.x = g.x - room.x; zone.y = g.y - room.y;
        zone.width = g.width; zone.height = g.height;
    }
    function open(g) {
        const s = Workspace.screenAt(Qt.point(g.x + g.width / 2, g.y + g.height / 2));
        const at = Workspace.clientArea(Workspace.FullScreenArea, s, Workspace.currentDesktop), other = at.x !== room.x || at.y !== room.y;
        room = at;
        area = Workspace.clientArea(Workspace.MaximizeArea, s, Workspace.currentDesktop);
        label = named(g);
        return other;
    }
    function touchdown() {
        if (outline.active) return;
        const w = Workspace.activeWindow;
        landing = !(w && w.move);           // still dragging: it only left the edge again
        visible = true;
        land.restart();
    }
    Connections {
        target: outline
        function onActiveChanged() {
            if (outline.active) {
                win.away = win.handOver();
                if (win.away) return;
                const from = outline.visualParentGeometry;
                land.stop(); win.landing = false;
                win.gliding = false;
                win.open(outline.geometry);
                win.aim(from.width > 0 && from.height > 0 ? from : outline.geometry);
                zone.opacity = 0;
                win.gliding = true;
                win.visible = true;
                win.aim(outline.geometry);
                zone.opacity = 1;
            } else if (win.away) {
                return;
            } else if (win.calm) {
                Qt.callLater(win.touchdown);        // KWin hides this window right after telling us
            } else {
                win.visible = false;
            }
        }
        function onGeometryChanged() {
            if (win.away || !outline.active || outline.geometry.width <= 0) return;
            win.gliding = !win.open(outline.geometry);        // onto another screen: no way there to show
            win.aim(outline.geometry);
            win.gliding = true;
        }
    }

    Item {
        id: zone
        readonly property real u: Math.max(0.7, win.height / 1080)
        readonly property real gap: 10 * u
        Behavior on x { enabled: win.gliding; NumberAnimation { duration: 420 * win.calm; easing { type: Easing.OutBack; overshoot: 0.6 } } }
        Behavior on y { enabled: win.gliding; NumberAnimation { duration: 420 * win.calm; easing { type: Easing.OutBack; overshoot: 0.6 } } }
        Behavior on width { enabled: win.gliding; NumberAnimation { duration: 420 * win.calm; easing { type: Easing.OutBack; overshoot: 0.6 } } }
        Behavior on height { enabled: win.gliding; NumberAnimation { duration: 420 * win.calm; easing { type: Easing.OutBack; overshoot: 0.6 } } }
        Behavior on opacity { enabled: win.gliding && !win.landing; NumberAnimation { duration: 140 * win.calm } }

        Rectangle {
            id: field
            anchors { fill: parent; margins: zone.gap }
            radius: 18 * zone.u
            color: Qt.alpha(win.accent, 0.2)
            border { width: Math.max(1, 2 * zone.u); color: Qt.alpha(win.accent, 0.55) }
        }
        Repeater {      // the playfield's corners
            model: 4
            Item {
                id: corner
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index > 1
                readonly property real size: Math.min(46 * zone.u, zone.width / 3, zone.height / 3)
                x: atRight ? zone.width - zone.gap * 2.4 - size : zone.gap * 2.4
                y: atBottom ? zone.height - zone.gap * 2.4 - size : zone.gap * 2.4
                width: size; height: size
                Rectangle { width: corner.size; height: 5 * zone.u; radius: height / 2; color: win.accent; y: corner.atBottom ? corner.size - height : 0 }
                Rectangle { width: 5 * zone.u; height: corner.size; radius: width / 2; color: win.accent; x: corner.atRight ? corner.size - width : 0 }
            }
        }
        Rectangle {
            id: tag
            anchors.centerIn: parent
            visible: win.label !== "" && !win.landing
            width: words.implicitWidth + 44 * zone.u; height: 50 * zone.u; radius: height / 2
            scale: Math.min(1, (zone.width - 60 * zone.u) / width)
            color: win.accent
            Text {
                id: words
                anchors.centerIn: parent
                text: win.label
                font { family: "Quicksand"; weight: 700; pixelSize: 21 * zone.u }
                color: win.accent.hslLightness > 0.45 ? "#1a1420" : "white"
            }
        }
    }
    Rectangle {         // let go: a hit in the middle of it
        id: ring
        readonly property real full: Math.min(zone.width, zone.height) * 0.62
        visible: win.landing
        x: zone.x + (zone.width - width) / 2; y: zone.y + (zone.height - height) / 2
        width: full; height: full; radius: full / 2
        color: "transparent"
        border { width: 7 * zone.u; color: "white" }
    }
    SequentialAnimation {
        id: land
        ParallelAnimation {
            NumberAnimation { target: zone; property: "opacity"; from: 1; to: 0; duration: 260; easing.type: Easing.OutQuad }
            NumberAnimation { target: ring; property: "scale"; from: 0.45; to: 1.1; duration: 380; easing.type: Easing.OutCubic }
            NumberAnimation { target: ring; property: "opacity"; from: 0.75; to: 0; duration: 380; easing.type: Easing.OutQuad }
        }
        ScriptAction { script: { win.landing = false; win.visible = false; } }
    }
}
