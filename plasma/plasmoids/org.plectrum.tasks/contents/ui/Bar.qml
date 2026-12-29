import QtQuick
import "shared"

// The row of apps. Everything that belongs to the row and not to one app is here: the slider's body and its ball, the
// light behind the window in front, and the bar that slides along under it.
ListView {
    id: list
    required property var bar
    property real titleSize: 0
    property int hovered: -1
    property int windowsShown: 0            // tiles that are windows, not just pins
    property real pointer: 0                // along the row, while an app is dragged
    property bool fresh: true               // the first fill: no growing one by one
    readonly property real contentLong: bar.upright ? contentHeight : contentWidth
    readonly property real long: bar.upright ? height : width
    readonly property bool crowded: bar.tasks.count * bar.cell + bar.titled * titleSize > long + 2
    readonly property Item now: bar.now
    readonly property color accent: bar.theme.c.accent
    readonly property bool rolling: bar.style === "slider"

    orientation: bar.upright ? ListView.Vertical : ListView.Horizontal
    // the model comes later, when it knows the pins (main.qml)
    interactive: false
    clip: crowded
    cacheBuffer: 100000                     // every tile exists, so that Meta+7 and the minimise animation find it
    boundsBehavior: Flickable.StopAtBounds
    readonly property var row: list         // inside a tile "list" would be its own property
    delegate: Task { bar: row.bar; list: row }

    function count_() { let n = 0; for (let i = 0; i < count; ++i) { const t = itemAtIndex(i); if (t && t.window) ++n; } windowsShown = n; }
    function recount() { Qt.callLater(count_); }
    // The model changed shape: when it is done, every tile reads its row again, and new tiles take the place of those they follow
    property bool stirring: false
    property var going: []
    property var before: []                 // after a reset (the pins were put in a new order) every tile is new, but should not look it
    function keep() { before = []; for (let i = 0; i < count; ++i) { const t = itemAtIndex(i); if (t && !t.arriving) before.push({ app: t.app, lit: t.lit, shown: t.shown, grown: t.grown, replaced: false, yieldTo() { this.replaced = true; } }); } }
    function gone(tile) { going.push(tile); stir(); }
    function stir() { stirring = true; Qt.callLater(settle); }
    function settle() {
        stirring = false;
        forceLayout();                      // the list makes new tiles when it draws, which on a slow or hidden screen is later than this
        const here = [];
        for (let i = 0; i < count; ++i) { const t = itemAtIndex(i); if (t) { t.read(); here.push(t); } }
        const old = before.concat(going.filter(t => t && t.leaving && !t.replaced));
        for (const t of here) {
            if (!t.arriving) continue;
            const was = old.find(o => o.app === t.app && !o.replaced) || here.find(o => o !== t && !o.arriving && o.app === t.app && !o.window && !o.replaced);
            t.arrive(was || null);
        }
        going = old.filter(t => !t.replaced && t.leaving);
        before = [];
        count_();
        bar.moved();
    }
    Connections {
        target: list.bar.tasks
        function onRowsInserted(p) { if (!p.valid) list.stir(); }
        function onRowsRemoved(p) { if (!p.valid) list.stir(); }
        function onRowsMoved() { list.stir(); }
        function onLayoutChanged() { list.stir(); }
        function onModelAboutToBeReset() { list.keep(); }
        function onModelReset() { list.stir(); }
        function onDataChanged(from, to, roles) {
            if (list.stirring || from.parent.valid) return;
            for (let i = from.row; i <= to.row; ++i) { const t = list.itemAtIndex(i); if (t && !t.arriving) t.read(roles); }
        }
    }
    onModelChanged: stir()
    // The list may begin somewhere else than at 0 when the first tiles changed: the view goes with it at once
    readonly property real start: bar.upright ? originY : originX
    onStartChanged: { if (!crowded) { scroll.stop(); if (bar.upright) contentY = start; else contentX = start; } Qt.callLater(follow); }
    function follow() {                     // more apps than fit: keep the one in front in view
        if (!crowded) { scroll.to = start; } else if (now) {
            const from = (bar.upright ? now.y : now.x) - start, size = bar.upright ? now.height : now.width, at = (bar.upright ? contentY : contentX) - start;
            const edge = bar.cell * 0.8;
            scroll.to = start + Math.max(0, Math.min(contentLong - long, from - edge < at ? from - edge : from + size + edge > at + long ? from + size + edge - long : at));
        } else return;
        scroll.restart();
    }
    NumberAnimation { id: scroll; target: list; property: list.bar.upright ? "contentY" : "contentX"; duration: 420; easing.type: Easing.OutExpo }
    onNowChanged: { marker.go(); Qt.callLater(follow); }
    onCrowdedChanged: Qt.callLater(follow)
    onContentLongChanged: bar.moved()
    onLongChanged: bar.moved()
    Timer { interval: 900; running: true; onTriggered: list.fresh = false }

    moveDisplaced: Transition { NumberAnimation { properties: "x,y"; duration: 260; easing.type: Easing.OutExpo } }
    move: Transition { NumberAnimation { properties: "x,y"; duration: 260; easing.type: Easing.OutExpo } }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => list.bar.turn(e.angleDelta.y || -e.angleDelta.x)
    }

    // ------------------------------------------------------------ the slider's body: it snakes in, as osu!'s do
    Item {
        id: track
        parent: list.contentItem
        z: -2
        visible: list.rolling && list.count > 0
        readonly property real thick: list.bar.dot + Math.max(2, list.bar.thick * 0.06)
        property real snake: 0
        readonly property real run: Math.max(thick, list.contentLong * snake - (list.bar.cell - thick))
        x: list.bar.upright ? (list.width - thick) / 2 : list.start + (list.bar.cell - thick) / 2
        y: list.bar.upright ? list.start + (list.bar.cell - thick) / 2 : (list.height - thick) / 2
        width: list.bar.upright ? thick : run
        height: list.bar.upright ? run : thick
        NumberAnimation on snake { from: 0; to: 1; duration: 900; easing.type: Easing.OutCubic; running: track.visible }
        Rectangle {
            anchors.fill: parent
            radius: track.thick / 2
            border { width: Math.max(1.5, track.thick * 0.055); color: Qt.alpha("white", 0.82) }
            readonly property color core: list.bar.theme.deepen(list.accent, 0.34)
            readonly property color rim: list.bar.theme.deepen(list.accent, 0.16)
            gradient: Gradient {
                orientation: list.bar.upright ? Gradient.Horizontal : Gradient.Vertical
                GradientStop { position: 0; color: Qt.alpha(track.children[0].rim, 0.82) }
                GradientStop { position: 0.5; color: Qt.alpha(track.children[0].core, 0.82) }
                GradientStop { position: 1; color: Qt.alpha(track.children[0].rim, 0.82) }
            }
        }
    }

    // ------------------------------------------------------------ what marks the window in front, and glides from app to app
    Item {
        id: marker
        parent: list.contentItem
        z: -1
        property bool shown: false
        property real along: 0              // the middle of the tile, along the row
        property real wide: 0
        property bool jump: true            // it was not there: appear in place, don't cross the bar
        property Item on: null              // the last tile that was in front
        readonly property real target: !on ? along : (list.bar.upright ? on.y : on.x) + (on === list.bar.held ? on.offset : 0)
        readonly property real targetWide: !on ? wide : list.bar.upright ? on.height : on.width
        function go() {
            if (list.now) { jump = !shown; on = list.now; along = target; wide = targetWide; jump = false; shown = true; hop.restart(); wait.stop(); }
            else wait.restart();
        }
        onTargetChanged: if (on) along = target
        onTargetWideChanged: if (on) wide = targetWide
        Timer { id: wait; interval: 60; onTriggered: if (!list.now) { marker.shown = false; marker.on = null; } }     // between two windows nothing is in front for a moment
        Behavior on along { enabled: !marker.jump && list.bar.held === null; SpringAnimation { spring: 4.6; damping: 0.42; epsilon: 0.05 } }
        Behavior on wide { enabled: !marker.jump; SpringAnimation { spring: 4.6; damping: 0.5; epsilon: 0.05 } }
        property real there: shown ? 1 : 0
        Behavior on there { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        property real pop: 0
        SequentialAnimation {
            id: hop
            NumberAnimation { target: marker; property: "pop"; to: 1; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: marker; property: "pop"; to: 0; duration: 420; easing.type: Easing.OutBack }
        }
        x: list.bar.upright ? 0 : along
        y: list.bar.upright ? along : 0
        width: list.bar.upright ? list.width : wide
        height: list.bar.upright ? wide : list.height
        readonly property color tone: on && list.bar.colours !== "accent" ? on.tone : list.accent
        opacity: there

        // slider: the ball, really rolling, with its follow circle
        Item {
            visible: list.rolling
            x: list.bar.upright ? (parent.width - width) / 2 : (list.bar.cell - width) / 2
            y: list.bar.upright ? (list.bar.cell - height) / 2 : (parent.height - height) / 2
            width: list.bar.dot; height: width
            Rectangle {                     // the follow circle: wide while it travels
                anchors.centerIn: parent
                width: parent.width * (1.02 + 0.16 * marker.pop); height: width; radius: width / 2
                color: Qt.alpha(marker.tone, 0.3)
                border { width: Math.max(1.5, parent.width * 0.05); color: Qt.alpha("white", Math.min(1, 0.35 + 0.6 * marker.pop)) }
            }
            Disc {
                anchors { fill: parent; margins: parent.width * 0.05 }
                look: list.bar.theme
                tone: marker.tone
                rotation: marker.along / Math.max(1, width / 2) * 180 / Math.PI
                scale: 0.96 + 0.05 * list.bar.pulse
            }
        }
        // plates: the lit plate
        Slant {
            visible: list.bar.style === "plates"
            anchors { fill: parent; margins: list.bar.thick * 0.07; leftMargin: list.bar.gap; rightMargin: list.bar.gap }
            lean: list.bar.lean
            radius: list.bar.thick * 0.1
            gradient: Gradient {
                orientation: list.bar.upright ? Gradient.Vertical : Gradient.Horizontal
                GradientStop { position: 0; color: list.bar.theme.deepen(marker.tone, 0.52) }
                GradientStop { position: 1; color: Qt.alpha(list.bar.theme.deepen(marker.tone, 0.34), 0.92) }
            }
            border { width: 1; color: Qt.alpha(marker.tone, Math.min(1, 0.55 + 0.4 * marker.pop)) }
        }
        // icons: a light behind, and the bar at the edge that faces the windows
        Item {
            visible: list.bar.style === "icons"
            anchors.fill: parent
            Rectangle {
                anchors { fill: parent; margins: list.bar.thick * 0.08 }
                radius: list.bar.thick * 0.2
                color: Qt.alpha(marker.tone, 0.2 + 0.08 * list.bar.pulse)
            }
            Rectangle {
                readonly property real t: Math.max(2, Math.round(list.bar.thick * 0.07))
                readonly property real l: (marker.wide - list.bar.thick * 0.3) * (1 - 0.25 * marker.pop)
                readonly property bool flat: !list.bar.upright
                width: flat ? l : t; height: flat ? t : l; radius: t / 2
                x: flat ? (parent.width - width) / 2 : list.bar.side === Qt.LeftEdge ? 0 : parent.width - width
                y: !flat ? (parent.height - height) / 2 : list.bar.side === Qt.TopEdge ? 0 : parent.height - height
                color: marker.tone
            }
        }
    }
    // circles: the approach ring sits on the app in front and closes in on it when it gets there
    Approach {
        parent: list.contentItem
        z: 3
        visible: list.bar.style === "circles" && marker.there > 0.01
        look: list.bar.theme
        tone: marker.tone
        size: list.bar.dot * (1.1 + 0.42 * marker.pop + 0.05 * list.bar.pulse)
        opacity: marker.there * 0.95
        x: list.bar.upright ? (list.width - width) / 2 : marker.along + (list.bar.cell - width) / 2
        y: list.bar.upright ? marker.along + (list.bar.cell - height) / 2 : (list.height - height) / 2
    }

    // ------------------------------------------------------------ things dropped on it: files open with that app, .desktop files get pinned
    DropArea {
        id: drops
        anchors.fill: parent
        property Item over: null
        function find(e) { const p = mapToItem(list.contentItem, e.x, e.y); const t = list.itemAt(p.x, p.y); if (t !== over) { over = t; hold.restart(); } }
        onEntered: e => { if (!e.hasUrls && !e.hasText) hold.stop(); find(e); }
        onPositionChanged: e => find(e)
        onExited: { over = null; hold.stop(); }
        onDropped: e => {
            const t = over;
            over = null; hold.stop();
            if (!e.hasUrls) return;
            const apps = e.urls.filter(u => /\.desktop$/.test(String(u))), files = e.urls.filter(u => !/\.desktop$/.test(String(u)));
            for (const a of apps) list.bar.tasks.requestAddLauncher(a);
            if (files.length && t) { list.bar.mark(t.app, t.window); list.bar.wire.sound("launch"); list.bar.tasks.requestOpenUrls(list.bar.idx(t.index), files); }
            e.accept(Qt.CopyAction);
        }
        Timer { id: hold; interval: 550; onTriggered: if (drops.over && drops.over.window && !drops.over.focused) list.bar.tasks.requestActivate(list.bar.idx(drops.over.index)) }     // bring the window up, to drop into it
    }
    readonly property Item dropOn: drops.containsDrag ? drops.over : null
}
