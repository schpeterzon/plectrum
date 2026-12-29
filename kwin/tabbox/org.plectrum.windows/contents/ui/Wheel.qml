import QtQuick
import QtQuick.Window as QuickWindow
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami
import "shared"
import "shared/windows.js" as Windows

QuickWindow.Window {
    id: win
    property var tab
    readonly property rect at0: tab.screenGeometry
    flags: Qt.BypassWindowManagerHint | Qt.FramelessWindowHint | (tab.leaving ? Qt.WindowTransparentForInput : 0)
    x: at0.x; y: at0.y; width: at0.width; height: at0.height
    visibility: QuickWindow.Window.FullScreen       // tells KWin not to highlight the window behind this as well
    color: "transparent"
    onSceneGraphError: (error, message) => console.warn("plectrum windows:", message)

    Item {
        id: page
        anchors.fill: parent
        focus: true
        readonly property var box: win.tab
        readonly property var look: box.look
        readonly property var link: box.link
        readonly property rect at0: win.at0
        readonly property real u: Math.max(0.45, Math.min(width / 1920, height / 1080))
        readonly property int calm: Kirigami.Units.longDuration > 1 ? 1 : 0     // animations are switched off in KDE's settings
        readonly property bool leaving: box.leaving
        readonly property bool shown: true
        readonly property QtObject list: QtObject { readonly property bool moving: false; readonly property real width: page.width - wheel.x }     // for Plate.qml
        readonly property rect frame: Qt.rect(78 * u, 344 * u, Math.min(width * 0.43, 860 * u), height - (344 + 76 + 48) * u)
        readonly property alias behind: behind
        property real inn: 0                    // everything comes in
        property real dim: 0                    // the desktop darkens behind it
        property real out: 0                    // and leaves again
        property int hot: -1                    // the row under the pointer
        property point mouse: Qt.point(-1, -1)
        property real at: box.currentIndex      // where the wheel stands
        Behavior on at { enabled: page.inn > 0 && page.calm; NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }

        readonly property int row: hot >= 0 ? hot : box.currentIndex
        readonly property var info: { rows.count; const it = rows.itemAt(row); return it ? it.info : null; }
        readonly property var chosen: { rows.count; const it = rows.itemAt(box.currentIndex); return it ? it.info : null; }
        property bool flip: false
        function turn() {               // the picture follows the choice, not the pointer
            const c = chosen, was = flip ? b : a, next = flip ? a : b;
            if (!c || c.id === String(was.wid)) return;
            next.show = 0; next.blank = c.blank; next.icon = c.icon; next.wid = c.id;
            was.on = false; next.on = true; flip = !flip;
        }
        onChosenChanged: turn()
        onRowChanged: swap.restart()
        Component.onCompleted: { arrive.start(); turn(); }
        Connections {
            target: page.box
            function onCurrentIndexChanged() { page.hot = -1; page.link.sound("hover", page.box.currentIndex % 12); }
            function onAboutToShow() { leave.stop(); page.out = 0; a.fly = 0; b.fly = 0; }      // Alt+Tab again while it was closing
            function onAboutToHide() { Qt.callLater(page.go); }     // KWin picks the window right after this
        }
        function go() {
            if (!box.leaving) return;
            const w = KWin.Workspace.activeWindow, pic = flip ? b : a, picked = !!w && !!chosen && String(w.internalId) === chosen.id;
            if (picked) link.sound("select", 0);
            flight.target = picked && !pic.blank ? pic : null;
            drop.target = picked && !pic.blank ? null : pic;
            leave.restart();
        }
        ParallelAnimation {
            id: arrive
            NumberAnimation { target: page; property: "inn"; from: 0; to: 1; duration: 460 * page.calm; easing.type: Easing.OutExpo }
            NumberAnimation { target: page; property: "dim"; from: 0; to: 1; duration: 240 * page.calm; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            id: leave
            NumberAnimation { target: page; property: "out"; from: 0; to: 1; duration: 230 * page.calm; easing.type: Easing.OutCubic }
            NumberAnimation { id: flight; property: "fly"; to: 1; duration: 270 * page.calm; easing.type: Easing.OutCubic }
            NumberAnimation { id: drop; property: "show"; to: 0; duration: 160 * page.calm; easing.type: Easing.OutCubic }
        }

        Keys.onPressed: e => {          // KWin takes Tab and Esc itself
            const n = rows.count, now = box.currentIndex;
            const go = i => { if (n) box.currentIndex = Math.max(0, Math.min(n - 1, i)); };
            if (e.key === Qt.Key_Down || e.key === Qt.Key_Right) go(now + 1 === n ? 0 : now + 1);
            else if (e.key === Qt.Key_Up || e.key === Qt.Key_Left) go(now === 0 ? n - 1 : now - 1);
            else if (e.key === Qt.Key_PageDown) go(now + 5);
            else if (e.key === Qt.Key_PageUp) go(now - 5);
            else if (e.key === Qt.Key_Home) go(0);
            else if (e.key === Qt.Key_End) go(n - 1);
            else if (e.key === Qt.Key_F2) { if (n > 1) { let i; do i = Math.floor(Math.random() * n); while (i === now); link.sound("select", 3); go(i); } }
            else if (e.key === Qt.Key_Delete) page.shut(now);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) box.model.activate(now);
            else return;
            e.accepted = true;
        }
        function shut(i) {
            const it = rows.itemAt(i);
            if (it && it.closeable && typeof box.model.close === "function") { link.sound("back"); box.model.close(i); }
        }
        // a click beside the rows: back to the window you came from
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: { let i = 0; for (let k = 0; k < rows.count; ++k) if (KWin.Workspace.activeWindow && rows.itemAt(k).info.id === String(KWin.Workspace.activeWindow.internalId)) i = k; if (rows.count) page.box.model.activate(i); }
        }

        // ------------------------------------------------------------ the picture
        Item {
            id: veil
            anchors.fill: parent
            opacity: page.dim * (1 - page.out)
            Rectangle { anchors.fill: parent; color: page.look.c.b6 }
            Item { id: behind; anchors.fill: parent; clip: true }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#d00c0a14" }
                    GradientStop { position: 0.6; color: "#700c0a14" }
                    GradientStop { position: 1; color: "#a00c0a14" }
                }
            }
        }
        Shot { id: a; view: page; z: on ? 1 : 0 }
        Shot { id: b; view: page; z: on ? 1 : 0 }

        // ------------------------------------------------------------ which window it is
        ParallelAnimation {
            id: swap
            NumberAnimation { target: words; property: "shift"; from: -26 * page.u * page.calm; to: 0; duration: 340 * page.calm; easing.type: Easing.OutCubic }
            NumberAnimation { target: words; property: "opacity"; from: 0.25; to: 1; duration: 260 * page.calm; easing.type: Easing.OutCubic }
            NumberAnimation { target: big; property: "scale"; from: 0.82; to: 1; duration: 420 * page.calm; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
        }
        Item {
            x: -90 * page.u; y: 40 * page.u; z: 2
            width: page.width * 0.44 + 70 * page.u; height: 268 * page.u
            visible: !!page.info
            opacity: 1 - page.out
            transform: Translate { x: -(1 - page.inn + page.out * 0.4) * 960 * page.u }
            Slant {
                anchors.fill: parent
                radius: 20 * page.u
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.1; color: page.look.deepen(page.look.combo(page.row), 0.17) }
                    GradientStop { position: 1; color: page.look.deepen(page.look.combo(page.row), 0.34) }
                }
            }
            Kirigami.Icon {
                id: big
                anchors { right: parent.right; rightMargin: 84 * page.u; verticalCenter: parent.verticalCenter }
                width: 150 * page.u; height: width
                source: page.info ? page.info.icon : ""
                animated: false
            }
            Column {
                id: words
                property real shift: 0
                x: 168 * page.u + shift
                width: big.x - 168 * page.u - 30 * page.u
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8 * page.u
                Text {
                    width: parent.width
                    text: page.info ? page.info.title : ""
                    wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText
                    font { family: page.look.font; weight: 700; pixelSize: (text.length > 22 ? 40 : 54) * page.u }
                    lineHeight: 0.92
                    color: "white"
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: page.info && page.info.app !== page.info.title ? page.info.app : ""
                    elide: Text.ElideRight; textFormat: Text.PlainText
                    font { family: page.look.font; weight: 600; pixelSize: 24 * page.u }
                    color: "#dcffffff"
                }
                Row {
                    spacing: 8 * page.u
                    topPadding: 4 * page.u
                    Repeater {
                        model: page.info ? page.info.facts : []
                        Rectangle {
                            id: pill
                            required property string modelData
                            width: fact.implicitWidth + 28 * page.u; height: 34 * page.u; radius: height / 2
                            color: "#38000000"
                            Text { id: fact; anchors.centerIn: parent; text: pill.modelData; textFormat: Text.PlainText; font { family: page.look.font; weight: 700; pixelSize: 19 * page.u } color: "white" }
                        }
                    }
                }
            }
        }

        // ------------------------------------------------------------ the wheel
        Item {
            id: wheel
            x: page.width * 0.46; z: 2
            width: page.width - x; height: page.height
            Repeater {
                id: rows
                model: page.box.model
                onItemAdded: (i, it) => { if (i === page.box.currentIndex) Qt.callLater(page.turn); }
                Item {
                    id: row
                    required property int index
                    required property var windowId
                    required property string caption
                    required property bool minimized
                    required property bool closeable
                    required property var icon
                    required property string desktopName
                    property var info: ({ id: "", title: "", app: "", icon: "", facts: [], blank: false })
                    // asked for, not bound: KWin's windows do not tell QML when these change
                    function tell() { info = page.describe(windowId, caption, icon, minimized, desktopName); }
                    Component.onCompleted: tell()
                    onCaptionChanged: if (info.id) tell()
                    onMinimizedChanged: if (info.id) tell()
                    Connections { target: page.box; function onToldChanged() { row.tell(); } }
                    readonly property bool hot: page.hot === index
                    readonly property real d: index - page.at
                    readonly property real bow: { const q = d * 105 * page.u / Math.max(400, page.height); return q * q * 4; }
                    readonly property color own: page.look.combo(index)
                    readonly property real late: Math.max(0, 1 - page.inn * (1.35 - Math.min(0.33, Math.abs(d) * 0.08)))        // the ones further out come later
                    y: page.height * 0.47 + d * 105 * page.u - height / 2
                    width: page.list.width; height: 96 * page.u
                    visible: y > -height && y < page.height
                    opacity: Math.max(0, (1 - late) * (1 - page.out * 1.4)) * (Math.abs(d) < 1.5 ? 1 : 0.82)
                    transform: Translate { x: (row.late * row.late * 620 + page.out * 260) * page.u }
                    Plate {
                        host: page; line: row
                        title: row.info.title
                        under: row.info.app
                        icon: row.icon
                        chosen: row.index === page.box.currentIndex
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        // only a real mouse move counts; the wheel turning under a resting pointer does not
                        onPositionChanged: m => {
                            const p = mapToItem(page, m.x, m.y), first = page.mouse.x < 0;
                            if (!first && Math.abs(p.x - page.mouse.x) + Math.abs(p.y - page.mouse.y) < 3) return;
                            page.mouse = p;
                            if (!first && page.hot !== row.index) { page.hot = row.index; page.link.sound("rowhover", row.index % 12); }
                        }
                        onExited: if (page.hot === row.index) page.hot = -1
                        onClicked: m => m.button === Qt.MiddleButton ? page.shut(row.index) : page.box.model.activate(row.index)
                    }
                }
            }
        }
        function ago(t) {
            const s = (Date.now() - t) / 1000;
            return s < 60 ? "just now" : s < 3600 ? Math.round(s / 60) + " min ago" : s < 86400 ? Math.round(s / 3600) + " h ago" : Math.round(s / 86400) + " days ago";
        }
        function describe(wid, caption, icon, minimized, desktop) {
            const id = String(wid), w = KWin.Workspace.stackingOrder.find(x => String(x.internalId) === id) || null, key = box.idOf(w), known = box.told[key];
            const app = Windows.appOf(key, known), title = Windows.titleOf(caption, app);
            const active = KWin.Workspace.activeWindow, here = !!active && String(active.internalId) === id, facts = [];
            const last = box.seen[id] || known && known[2] && !(active && box.idOf(active) === key) && known[2] * 1000;
            if (here) facts.push("in front now"); else if (last) facts.push("used " + ago(last));
            if (KWin.Workspace.desktops.length > 1 && w) facts.push(w.desktops.length === 1 ? desktop : "on every desktop");
            if (KWin.Workspace.screens.length > 1 && w && w.output) facts.push(w.output.name);
            if (minimized) facts.push("minimised");
            else if (known && known[1] >= 60) facts.push((known[1] >= 3600 ? Math.floor(known[1] / 3600) + " h " : "") + Math.floor(known[1] % 3600 / 60) + " min today");
            return { id: id, title: title, app: app, icon: icon, facts: facts.slice(0, 3), blank: minimized && Qt.platform.pluginName.includes("xcb") };
        }
        Text {
            x: wheel.x; width: wheel.width; anchors.verticalCenter: parent.verticalCenter
            visible: rows.count === 0
            horizontalAlignment: Text.AlignHCenter
            text: "No open windows."
            font { family: page.look.font; weight: 600; pixelSize: 30 * page.u }
            color: "white"
            opacity: 1 - page.out
        }

        // ------------------------------------------------------------ the keys
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            z: 3
            height: 76 * page.u
            color: page.look.c.b5
            opacity: 1 - page.out
            transform: Translate { y: (1 - page.inn + page.out * 0.6) * 90 * page.u }
            Row {
                anchors { left: parent.left; leftMargin: 78 * page.u; verticalCenter: parent.verticalCenter }
                spacing: 34 * page.u
                Cap { ui: page; key: "Tab"; text: "next" }
                Cap { ui: page; key: "Shift Tab"; text: "back" }
                Cap { ui: page; key: "F2"; text: "random" }
                Cap { ui: page; key: "Del"; text: "close it" }
                Cap { ui: page; key: "Esc"; text: "stay here" }
            }
            Text {
                anchors { right: parent.right; rightMargin: 44 * page.u; verticalCenter: parent.verticalCenter }
                visible: rows.count > 0
                text: (page.box.currentIndex + 1) + " of " + rows.count + (page.box.noModifierGrab ? "" : "  ·  let go to switch")
                font { family: page.look.font; weight: 600; pixelSize: 21 * page.u }
                color: page.look.c.dim
            }
        }
    }
}
