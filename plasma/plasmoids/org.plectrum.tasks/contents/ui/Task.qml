import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager
import "shared"

// One app in the taskbar: a pin, a program that is starting, a window, or a group of windows.
PlasmaCore.ToolTipArea {
    id: tile
    required property int index
    required property var bar
    required property var list

    // Its row in the task model, read by position. The model tells the list about a new row before it has sorted it, so what
    // it says at that moment belongs to another app; Bar.qml calls read() when it has settled.
    property var d: ({})
    property var icon: null
    property int place: Math.max(0, index)
    property bool arriving: true
    property bool leaving: false
    function read(roles) {
        if (index < 0) return;
        const at = bar.idx(index), all = {};
        for (const r of ["AppId", "AppName", "GenericName", "IsLauncher", "IsStartup", "IsGroupParent", "IsActive", "IsMinimized", "IsDemandingAttention", "ChildCount"]) all[r] = bar.role(at, r);
        all.title = bar.tasks.data(at, 0) || all.AppName || "";
        place = index;
        if (!roles || !roles.length || Array.from(roles).includes(1)) icon = bar.tasks.data(at, 1);
        d = all;
    }
    readonly property string app: String(d.AppId || "").replace(/\.desktop$/, "")
    readonly property bool launcher: d.IsLauncher === true
    readonly property bool startup: d.IsStartup === true
    readonly property bool window: "AppId" in d && !launcher && !startup
    readonly property bool group: d.IsGroupParent === true
    readonly property bool focused: !leaving && d.IsActive === true
    readonly property bool minimised: d.IsMinimized === true
    readonly property bool calling: !leaving && (d.IsDemandingAttention === true || !!badge && badge.u && !focused)
    readonly property int amount: group ? d.ChildCount : window ? 1 : 0
    readonly property bool starting: startup || app in bar.started
    readonly property var badge: bar.badges[app] || null
    readonly property real progress: badge && badge.p >= 0 ? badge.p : app in bar.jobs ? bar.jobs[app] : -1
    readonly property bool upright: bar.upright
    readonly property bool dragged: bar.held === tile
    readonly property bool aimed: list.dropOn === tile
    property color tone: bar.colours === "accent" ? bar.theme.c.accent : bar.colours === "app" && dye.item ? dye.item.tone : bar.theme.combo(place)
    Behavior on tone { enabled: !tile.arriving; ColorAnimation { duration: 260 } }

    Component.onCompleted: list.stir()          // made after the list settled: settle again, or it stays empty

    // ------------------------------------------------------------ everything that moves
    property real grown: 0                      // 0 to 1: its place in the row
    property real shown: 0                      // 0 to 1: the picture in that place
    property bool replaced: false
    property real seed: -1                      // how lit the tile was whose place it takes
    property real lit: seed >= 0 ? seed : launcher || startup ? 0 : minimised ? 0.5 : 1
    Behavior on lit { enabled: !tile.arriving; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    property real front: focused ? 1 : 0
    Behavior on front { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    readonly property real wanted: (bar.titles === "all" ? window : bar.titles === "active" ? focused : false) ? list.titleSize : 0
    property real room: wanted                  // for the title
    Behavior on room { enabled: !tile.arriving; NumberAnimation { duration: 340; easing.type: Easing.OutExpo } }
    // the app under the pointer comes closest, its neighbours follow a little
    readonly property int away: list.hovered < 0 || bar.held ? 9 : Math.abs(list.hovered - place)
    property real near: dragged || aimed ? 1.25 : away === 0 ? 1 : away === 1 ? 0.3 : 0
    Behavior on near { SpringAnimation { spring: 5; damping: 0.36; epsilon: 0.004 } }
    property real press: 1
    Behavior on press { SpringAnimation { spring: 6; damping: 0.3; epsilon: 0.003 } }
    property real burst: 1                      // 0 to 1: the ring that flies off when it is hit
    property real hop: 0                        // the window came down into it
    property real gulp: 0                       // it caught a flying window (1), or let one go (-1)
    property real hit300: 1                     // 0 to 1: the 300 that rises out of it
    property real shake: 0
    property real grab: 0
    readonly property real offset: dragged ? list.pointer - grab - (upright ? y : x) : 0
    property real glide: 0                      // what is left of the drag after letting go
    NumberAnimation { id: settle; target: tile; property: "glide"; to: 0; duration: 260; easing.type: Easing.OutExpo }

    readonly property real wide: (bar.cell + room) * grown
    width: upright ? list.width : wide
    height: upright ? wide : list.height
    z: dragged ? 5 : 1

    function hit() { flying.restart(); }
    NumberAnimation { id: flying; target: tile; property: "burst"; from: 0; to: 1; duration: 520; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: landing
        NumberAnimation { target: tile; property: "hop"; to: 1; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: tile; property: "hop"; to: 0; duration: 520; easing.type: Easing.OutElastic; easing.amplitude: 1.2; easing.period: 0.45 }
    }
    onMinimisedChanged: {
        if (list.fresh || arriving) return;
        catching.stop(); gulping.stop(); gulp = 0;
        if (!bar.flies) (minimised ? catching : landing).restart();
        else if (minimised) catching.restart();
        else letGo.restart();
    }
    SequentialAnimation {
        id: catching
        PauseAnimation { duration: tile.bar.flies ? 380 : 170 }     // when KWin's effect (plectrum_fly) brings the window here
        ScriptAction { script: if (!tile.bar.flies) landing.restart(); else { tile.hit(); gulping.restart(); } }
    }
    SequentialAnimation {
        id: gulping
        ParallelAnimation {
            NumberAnimation { target: tile; property: "hit300"; from: 0; to: 1; duration: 620 }
            SequentialAnimation {
                NumberAnimation { target: tile; property: "gulp"; to: 1; duration: 70; easing.type: Easing.OutQuad }
                NumberAnimation { target: tile; property: "gulp"; to: 0; duration: 500; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
            }
        }
        onStopped: { tile.gulp = 0; tile.hit300 = 1; }
    }
    SequentialAnimation {
        id: letGo
        NumberAnimation { target: tile; property: "gulp"; to: -1; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: tile; property: "gulp"; to: 0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.6 }
    }
    onFocusedChanged: front_()
    onAmountChanged: { if (!list.fresh && amount > 1) counted.restart(); if (amount > 0 && bar.unmark(app)) hit(); }
    onWindowChanged: { list.recount(); bar.moved(); }
    onPlaceChanged: bar.moved()
    function front_() { if (focused) bar.now = tile; else if (bar.now === tile) bar.now = null; }

    // An app's pin, the app starting and its window are three tiles to Plasma. When one makes way for the next, that must not
    // show: the new one takes the place at once, looking as the old one did. A tile that goes therefore stays put for a
    // moment, in case its follower is on the way. If the app was just started, its window is the moment it is hit.
    function yieldTo() {
        replaced = true; hold.stop(); away_.stop();
        grown = 0; shown = 0;
        if (leaving) ListView.delayRemove = false; else back.restart();
    }
    Timer { id: back; interval: 400; onTriggered: { tile.replaced = false; tile.grown = 1; tile.shown = 1; } }     // it stayed after all
    Timer { id: hold; interval: 110; onTriggered: { tile.replaced = true; away_.start(); } }
    ListView.onRemove: {
        if (replaced) return;
        leaving = true;
        if (bar.now === tile) bar.now = null;
        if (bar.held === tile) bar.held = null;
        ListView.delayRemove = true;
        list.gone(tile);
        hold.start();
    }
    function arrive(was) {
        const mine = window && bar.unmark(app);
        coming.stop();
        if (was) {
            seed = was.lit;
            shown = Math.max(0.6, was.shown); grown = Math.max(0.6, was.grown);
            arriving = false;
            seed = -1;
            was.yieldTo();
            coming.quiet = true;
            if (mine) hit();
        } else {
            arriving = false;
            coming.quiet = !window;
            if (list.fresh) { grown = 1; late.duration = 60 + 45 * Math.min(14, index); } else late.duration = 0;
        }
        coming.start();
    }
    SequentialAnimation {
        id: away_
        ParallelAnimation {
            NumberAnimation { target: tile; property: "shown"; to: 0; duration: 170; easing.type: Easing.InCubic }
            SequentialAnimation { PauseAnimation { duration: 60 } NumberAnimation { target: tile; property: "grown"; to: 0; duration: 260; easing.type: Easing.InOutCubic } }
        }
        onStopped: tile.ListView.delayRemove = false
    }
    SequentialAnimation {
        id: coming
        property bool quiet: false
        PauseAnimation { id: late }
        ParallelAnimation {
            NumberAnimation { target: tile; property: "grown"; to: 1; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { target: tile; property: "shown"; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        ScriptAction { script: if (!coming.quiet && !tile.list.fresh) tile.hit() }
    }

    // calling for attention: the approach circle closes in on it, again and again, and then stays
    property real closing: 0                    // 0 far, 1 on the circle
    SequentialAnimation {
        running: tile.starting && !tile.calling
        loops: Animation.Infinite
        NumberAnimation { target: tile; property: "closing"; from: 0; to: 1; duration: 720; easing.type: Easing.InSine }
        PauseAnimation { duration: 90 }
    }
    SequentialAnimation {
        id: knocking
        running: tile.calling
        loops: 8
        ParallelAnimation {
            NumberAnimation { target: tile; property: "closing"; from: 0; to: 1; duration: 640; easing.type: Easing.InSine }
        }
        ParallelAnimation {
            ScriptAction { script: tile.hit() }
            SequentialAnimation {
                NumberAnimation { target: tile; property: "shake"; to: 1; duration: 60 }
                NumberAnimation { target: tile; property: "shake"; to: -0.7; duration: 90 }
                NumberAnimation { target: tile; property: "shake"; to: 0; duration: 340; easing.type: Easing.OutElastic }
            }
        }
        PauseAnimation { duration: 260 }
        onStopped: { tile.shake = 0; tile.closing = tile.calling ? 1 : 0; }
    }

    // the app's own colour, taken from its icon
    Loader {
        id: dye
        active: tile.bar.colours === "app"
        sourceComponent: Item {
            readonly property color raw: pick.dominant
            readonly property color tone: raw.hslSaturation < 0.12 ? Qt.hsla(0, 0, 0.72, 1) : Qt.hsla(raw.hslHue, Math.max(0.55, raw.hslSaturation), Math.min(0.72, Math.max(0.56, raw.hslLightness)), 1)
            Kirigami.ImageColors { id: pick; source: tile.icon }
        }
    }

    // ------------------------------------------------------------ the picture
    Item {
        id: body
        x: tile.upright ? 0 : tile.offset + tile.glide
        y: tile.upright ? tile.offset + tile.glide : 0
        width: parent.width; height: parent.height
        opacity: tile.shown * (tile.dragged ? 0.92 : 1)

        // plates: a song plate per window, with its colour along the edge. A pin has none until you point at it.
        Slant {
            visible: tile.bar.style === "plates" && opacity > 0.01
            anchors { fill: parent; margins: tile.bar.thick * 0.07; leftMargin: tile.upright ? margins_ : tile.bar.gap; rightMargin: tile.upright ? margins_ : tile.bar.gap }
            readonly property real margins_: tile.bar.thick * 0.07
            lean: tile.bar.lean
            radius: tile.bar.thick * 0.1
            opacity: Math.min(1, Math.max(tile.lit, tile.near * 0.5))
            color: Qt.alpha(tile.bar.theme.c.b3, Math.max(0, Math.min(1, (0.62 + 0.3 * tile.near) * (1 - tile.front))))
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Math.max(3, tile.bar.thick * 0.08) * (1 + 0.8 * Math.max(0, tile.near))
                radius: parent.radius
                color: tile.tone
                opacity: tile.lit
            }
        }

        // the icon's place, and what goes round it
        Item {
            id: spot
            width: tile.bar.dot; height: width
            readonly property real nudge: tile.bar.thick * (0.05 * tile.near - 0.0 * tile.press) * (tile.bar.side === Qt.BottomEdge || tile.bar.side === Qt.RightEdge ? 1 : -1)
            readonly property real fall: tile.bar.thick * 0.12 * tile.hop * (tile.bar.side === Qt.BottomEdge || tile.bar.side === Qt.RightEdge ? -1 : 1)
            x: (tile.upright ? parent.width - width : tile.bar.cell - width) / 2 + (tile.upright ? fall : tile.shake * tile.bar.thick * 0.08)
            y: (tile.upright ? tile.bar.cell - height : parent.height - height) / 2 + (tile.upright ? tile.shake * tile.bar.thick * 0.08 : fall)
            scale: tile.shown * tile.press * (1 + 0.24 * tile.gulp) * (1 + 0.13 * tile.near + tile.bar.pulse * (0.035 * tile.lit + 0.05 * tile.front))

            Disc {              // circles: lit when it runs, only its outline when it doesn't
                id: disc
                visible: tile.bar.style === "circles" && opacity > 0.01
                anchors { fill: parent; margins: parent.width * 0.03 }
                look: tile.bar.theme
                tone: tile.tone
                flash: tile.burst < 1 ? 0.7 * Math.pow(1 - tile.burst, 3) : 0
                opacity: tile.lit * (0.8 + 0.2 * Math.max(tile.front, tile.near))
            }
            Rectangle {
                visible: tile.bar.style === "circles" && opacity > 0.01
                anchors { fill: parent; margins: parent.width * 0.05 }
                radius: width / 2
                color: Qt.alpha("white", Math.max(0.05, 0.05 + 0.1 * tile.near))
                border { width: Math.max(1, parent.width * 0.035); color: "white" }
                opacity: (1 - Math.min(1, tile.lit * 1.6)) * (0.32 + 0.4 * Math.max(0, tile.near))
            }
            Rectangle {         // the hit
                visible: tile.burst < 1
                anchors.centerIn: parent
                width: parent.width * (1 + 0.75 * tile.burst); height: width; radius: width / 2
                color: "transparent"
                border { width: Math.max(1, parent.width * 0.1 * (1 - tile.burst)); color: Qt.lighter(tile.tone, 1.3) }
                opacity: 1 - tile.burst
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                // drawn at its full size and scaled from there: drawing it anew for every step of an animation makes it flicker
                width: Math.round(tile.bar.picWanted * (tile.bar.style === "circles" ? 0.94 : 1)); height: width
                scale: tile.bar.pic / tile.bar.picWanted
                smooth: true
                source: tile.icon
                roundToIconSize: false
                animated: false
                opacity: tile.bar.style === "circles" ? 1 - 0.35 * (tile.minimised ? 1 : 0) : 0.62 + 0.38 * Math.min(1, tile.lit * 1.4 + Math.max(0, tile.near))
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
            Approach {
                visible: tile.starting || tile.calling
                anchors.centerIn: parent
                look: tile.bar.theme
                tone: tile.calling ? "#ffcc22" : tile.tone
                size: parent.width * (1 + 0.95 * (1 - tile.closing))
                opacity: Math.min(1, 0.15 + tile.closing * 1.5)
            }
            Shape {             // how far along a job of this app is, filling up clockwise
                visible: tile.progress >= 0
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.alpha("black", 0.45); strokeWidth: spot.width * 0.11; fillColor: "transparent"
                    PathAngleArc { centerX: spot.width / 2; centerY: spot.width / 2; radiusX: spot.width * 0.47; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: "#b3ff66"; strokeWidth: spot.width * 0.11; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: spot.width / 2; centerY: spot.width / 2; radiusX: spot.width * 0.47; radiusY: radiusX; startAngle: -90
                        sweepAngle: 360 * Math.max(0.02, Math.min(1, tile.progress))
                        Behavior on sweepAngle { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // a window that flew into it: 300
        Text {
            visible: tile.hit300 < 1
            anchors.horizontalCenter: spot.horizontalCenter
            readonly property int up: tile.bar.side === Qt.TopEdge ? 1 : -1
            y: spot.y + (spot.height - height) / 2 + up * tile.bar.thick * 0.16 * tile.hit300
            text: "300"
            font { family: tile.bar.theme.round; weight: 600; pixelSize: Math.max(11, tile.bar.thick * 0.42) }
            color: "#7ddcff"
            style: Text.Outline; styleColor: Qt.alpha("black", 0.8)
            opacity: Math.min(1, tile.hit300 * 8) * Math.min(1, (1 - tile.hit300) * 2.2)
            scale: 1 + 0.35 * Math.pow(1 - tile.hit300, 3)
        }
        // several windows, counted like a combo
        Text {
            id: combo
            visible: tile.amount > 1
            x: Math.min(spot.x + spot.width - width * (tile.bar.style === "plates" ? 0.7 : 0.62), tile.upright ? parent.width - width - 1 : 1e6)
            y: spot.y + spot.height - height * 0.86
            text: tile.amount + "x"
            font { family: tile.bar.theme.round; weight: 600; pixelSize: Math.max(9, tile.bar.thick * 0.29) }
            color: "white"
            style: Text.Outline; styleColor: Qt.alpha("black", 0.75)
            renderType: Text.QtRendering
            transformOrigin: Item.BottomRight
            NumberAnimation on scale { id: counted; running: false; from: 1.9; to: 1; duration: 380; easing.type: Easing.OutBack }
        }
        // messages waiting
        Rectangle {
            visible: scale > 0.01
            readonly property bool on: !!tile.badge && tile.badge.n > 0
            scale: on ? 1 : 0
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
            height: Math.max(11, tile.bar.thick * 0.33); width: Math.max(height, unread.implicitWidth + height * 0.5); radius: height / 2
            x: spot.x + spot.width - width * 0.72
            y: Math.max(0, spot.y - height * 0.16)
            color: "#ff3d6e"
            border { width: 1; color: Qt.alpha("black", 0.35) }
            Text {
                id: unread
                anchors.centerIn: parent
                text: tile.badge ? (tile.badge.n > 99 ? "99+" : tile.badge.n) : ""
                font { family: tile.bar.theme.round; weight: 600; pixelSize: parent.height * 0.72 }
                color: "white"
            }
        }
        Text {                  // its number, for Meta+1 to Meta+9
            visible: tile.bar.numbers && tile.place < 9
            x: spot.x - width * 0.1; y: Math.max(0, spot.y - height * 0.12)
            text: tile.place + 1
            font { family: tile.bar.theme.round; weight: 600; pixelSize: Math.max(9, tile.bar.thick * 0.26) }
            color: "white"; opacity: 0.9
            style: Text.Outline; styleColor: Qt.alpha("black", 0.7)
        }
        Text {
            visible: tile.room > tile.bar.thick * 0.4
            x: tile.bar.cell + tile.bar.thick * (tile.bar.style === "plates" ? -0.04 : 0.02)
            width: tile.room - tile.bar.thick * 0.24
            height: parent.height
            verticalAlignment: Text.AlignVCenter
            text: (tile.group && tile.d.AppName) || tile.d.title || ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            font { family: tile.bar.theme.font; weight: tile.focused ? 700 : 600; pixelSize: Math.max(10, tile.bar.thick * 0.33) }
            color: "white"
            opacity: Math.min(1, tile.room / Math.max(1, tile.list.titleSize)) * (tile.minimised ? 0.6 : 0.8 + 0.2 * tile.front)
        }
        // slider and icons: a light for each window, up to three
        Grid {
            visible: (tile.bar.style === "icons" || tile.bar.style === "slider") && tile.lit > 0.05
            readonly property real t: Math.max(2, Math.round(tile.bar.thick * 0.07))
            columns: tile.upright ? 1 : 3
            spacing: t * 0.8
            x: tile.upright ? (tile.bar.side === Qt.LeftEdge ? inset : parent.width - width - inset) : (tile.bar.cell - width) / 2
            y: !tile.upright ? (tile.bar.side === Qt.TopEdge ? inset : parent.height - height - inset) : (tile.bar.cell - height) / 2
            readonly property real inset: tile.bar.style === "slider" ? tile.bar.thick * 0.09 : 0
            opacity: tile.lit * (1 - tile.front)
            Repeater {
                model: Math.min(3, tile.amount)
                Rectangle {
                    readonly property real l: parent.t * (tile.bar.style === "slider" || tile.amount > 1 ? 1 : 2.6)
                    width: tile.upright ? parent.t : l; height: tile.upright ? l : parent.t; radius: parent.t / 2
                    color: tile.bar.style === "slider" ? "white" : tile.tone
                }
            }
        }
    }

    // ------------------------------------------------------------ the pointer
    active: bar.preview !== "off" && !bar.menuOpen && !bar.held && !list.dropOn
    interactive: window
    location: Plasmoid.location
    mainItem: bar.tip
    onAboutToShow: bar.tip.show(tile)
    onContainsMouseChanged: {
        if (containsMouse) { list.hovered = place; bar.tip.show(tile); bar.want(app); bar.wire.sound("hover", index % 4); }
        else if (list.hovered === place) list.hovered = -1;
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        preventStealing: true
        property point from
        property bool dragged: false
        function along(m) { const p = mapToItem(tile.list.contentItem, m.x, m.y); return tile.upright ? p.y : p.x; }
        onPressed: m => {
            from = Qt.point(m.x, m.y);
            dragged = false;
            tile.press = 0.84;
        }
        onPositionChanged: m => {
            if (!(pressedButtons & Qt.LeftButton)) return;
            if (!dragged && Math.hypot(m.x - from.x, m.y - from.y) > Application.styleHints.startDragDistance) {
                dragged = true;
                tile.bar.tip.hide();
                tile.grab = tile.upright ? from.y : from.x;
                tile.list.pointer = along(m);
                tile.bar.held = tile;
            }
            if (!tile.dragged) return;
            const l = tile.list, size = tile.wide;
            l.pointer = Math.max(tile.grab, Math.min(l.contentLong - size + tile.grab, along(m)));
            const middle = l.pointer - tile.grab + size / 2, before = l.itemAtIndex(tile.index - 1), after = l.itemAtIndex(tile.index + 1);
            const mid = t => tile.upright ? t.y + t.height / 2 : t.x + t.width / 2;
            // it changes places when it covers a good part of its neighbour, and has to go back further than that to change again
            if (after && middle + size * 0.3 > mid(after)) { tile.bar.tasks.move(tile.index, tile.index + 1); tile.bar.wire.sound("rowhover"); }
            else if (before && middle - size * 0.3 < mid(before)) { tile.bar.tasks.move(tile.index, tile.index - 1); tile.bar.wire.sound("rowhover"); }
        }
        onReleased: m => {
            tile.press = 1;
            if (!tile.dragged) return;
            tile.glide = tile.offset;
            tile.bar.held = null;
            settle.restart();
            tile.bar.tasks.syncLaunchers();
            tile.bar.moved();
        }
        onCanceled: { tile.press = 1; if (tile.dragged) { tile.glide = tile.offset; tile.bar.held = null; settle.restart(); tile.bar.tasks.syncLaunchers(); } }
        onClicked: m => {
            if (dragged) return;
            if (m.button === Qt.MiddleButton) { tile.hit(); tile.bar.second(tile, tile.index, tile.launcher); }
            else if (m.button === Qt.LeftButton) {
                tile.bar.tip.hide();
                tile.hit();
                if (m.modifiers & Qt.ShiftModifier) { tile.bar.mark(tile.app, tile.window); tile.bar.wire.sound("launch"); tile.bar.tasks.requestNewInstance(tile.bar.idx(tile.index)); }
                else tile.bar.press(tile, tile.index, tile.group, tile.focused, tile.launcher);
            }
        }
    }
    // the menu opens after the press is over: opened during it, the button's release goes to the menu and the tile waits for it for ever
    TapHandler {
        acceptedButtons: Qt.RightButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        gesturePolicy: TapHandler.WithinBounds
        onPressedChanged: if (pressed) menu.start()
    }
    TapHandler {        // touch: hold it
        acceptedDevices: PointerDevice.TouchScreen
        onLongPressed: menu.start()
    }
    Timer { id: menu; interval: 0; onTriggered: tile.bar.openMenu(tile) }
    Accessible.role: Accessible.Button
    Accessible.name: (d.title || "") + (amount > 1 ? ", " + amount + " windows" : "")
    Accessible.onPressAction: { hit(); bar.press(tile, index, group, focused, launcher); }
}
