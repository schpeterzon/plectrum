import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import "shared"

// What you see when you point at an app: live pictures of its windows, or just their names. Point at one to see where it
// is, click to go there, or close it. The app that plays music gets its buttons too.
Item {
    id: tip
    required property var bar
    property Item tile: null
    readonly property var look: bar.theme
    readonly property real u: Kirigami.Units.gridUnit
    readonly property int amount: tile ? tile.amount : 0
    readonly property bool pictures: bar.preview === "pictures" && amount > 0 && amount <= 6
    readonly property bool plays: !!tile && !!bar.wire.np && !!bar.wire.np.entry && bar.wire.np.entry === tile.app
    property int tick: 0                        // titles and the like are read again when this changes
    readonly property bool open: visible && !!Window.window && Window.window.visible

    function show(t) { if (tile !== t) { off.stop(); bar.highlight([]); tile = t; } ++tick; }
    function hide() { if (tile) tile.hideImmediately(); }
    function at(n) { return bar.idx(tile.index, tile.group ? n : -1); }
    Connections { target: tip.bar.tasks; enabled: tip.open; function onDataChanged() { again.start(); } function onLayoutChanged() { again.start(); } function onRowsInserted() { again.start(); } function onRowsRemoved() { again.start(); } function onRowsMoved() { again.start(); } }
    Timer { id: again; interval: 60; onTriggered: ++tip.tick }
    Timer { id: off; interval: 90; onTriggered: tip.bar.highlight([]) }
    onOpenChanged: if (!open) bar.highlight([])

    implicitWidth: Math.ceil(column.implicitWidth + u * 0.8)
    implicitHeight: Math.ceil(column.implicitHeight + u * 0.8)
    Layout.minimumWidth: implicitWidth; Layout.maximumWidth: implicitWidth
    Layout.minimumHeight: implicitHeight; Layout.maximumHeight: implicitHeight

    Column {
        id: column
        anchors.centerIn: parent
        spacing: tip.u * 0.45
        Row {
            spacing: tip.u * 0.5
            Rectangle { width: tip.u * 0.22; height: names.height; radius: width / 2; color: tip.tile ? tip.tile.tone : "white" }
            Column {
                id: names
                Text {
                    text: tip.tile ? tip.tile.d.AppName || tip.tile.d.title || "" : ""
                    textFormat: Text.PlainText
                    color: tip.look.c.text; font { family: tip.look.round; weight: 600; pixelSize: tip.u * 0.86 }
                }
                Text {
                    readonly property string about: tip.tile ? tip.tile.launcher ? tip.tile.d.GenericName || "" : tip.amount > 1 ? tip.amount + " windows" : "" : ""
                    visible: text !== ""
                    text: about + (tip.tile && tip.tile.badge && tip.tile.badge.n > 0 ? (about ? ", " : "") + tip.tile.badge.n + " new" : "") + (tip.tile && tip.tile.progress >= 0 ? (about ? ", " : "") + Math.round(tip.tile.progress * 100) + "% done" : "")
                    textFormat: Text.PlainText
                    color: tip.look.c.dim; font { family: tip.look.font; weight: 600; pixelSize: tip.u * 0.66 }
                }
            }
        }
        Grid {
            visible: tip.amount > 0
            columns: !tip.pictures || tip.bar.upright ? 1 : Math.min(3, Math.max(1, tip.amount))
            spacing: tip.pictures ? tip.u * 0.45 : 1
            Repeater {
                model: tip.amount
                Item {
                    id: card
                    required property int index
                    readonly property real across: tip.pictures ? tip.u * (tip.amount > 3 ? 9.5 : 11.5) : tip.u * 15
                    readonly property var row: { tip.tick; return tip.tile ? tip.at(index) : null; }
                    readonly property string title: row ? String(tip.bar.tasks.data(row, 0) || "") : ""
                    readonly property var ids: row ? tip.bar.role(row, "WinIdList") || [] : []
                    readonly property bool now: !!row && tip.bar.role(row, "IsActive") === true
                    readonly property bool down: !!row && tip.bar.role(row, "IsMinimized") === true
                    readonly property string key: String(ids[0] || "")
                    width: across
                    height: tip.pictures ? across * 0.5625 + tip.u * 1.45 : tip.u * 1.7
                    scale: press.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }

                    Rectangle {
                        anchors.fill: parent
                        radius: tip.u * 0.4
                        color: Qt.alpha(point.hovered ? tip.look.c.b2 : tip.look.c.b3, point.hovered ? 0.95 : tip.pictures ? 0.6 : 0)
                        border { width: card.now ? 2 : 0; color: tip.tile ? tip.tile.tone : "white" }
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                    Item {
                        id: shot
                        visible: tip.pictures
                        x: tip.u * 0.25; y: tip.u * 0.25
                        width: parent.width - x * 2; height: card.across * 0.5625 - x
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, parent.height) * 0.45; height: width
                            source: tip.tile ? tip.tile.icon : ""
                            opacity: live.seen ? 0 : card.down ? 0.45 : 0.9
                            Behavior on opacity { NumberAnimation { duration: 220 } }
                        }
                        Loader {
                            id: live
                            readonly property bool seen: !!item && item.ready
                            readonly property size full: item ? item.full : Qt.size(16, 9)
                            readonly property real k: full.width > 0 && full.height > 0 ? Math.min(shot.width / full.width, shot.height / full.height) : 0
                            anchors.centerIn: parent
                            width: Qt.platform.pluginName === "xcb" || !k ? shot.width : full.width * k
                            height: Qt.platform.pluginName === "xcb" || !k ? shot.height : full.height * k
                            opacity: seen ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 220 } }
                            active: tip.pictures && tip.open && !card.down && card.key !== ""
                            source: Qt.platform.pluginName === "xcb" ? "ThumbX11.qml" : "ThumbWayland.qml"
                            Binding { target: live.item; property: "win"; value: card.ids[0]; when: !!live.item }
                        }
                    }
                    Text {
                        anchors { left: parent.left; right: bin.left; bottom: parent.bottom; leftMargin: tip.u * 0.45; rightMargin: tip.u * 0.2 }
                        height: tip.pictures ? tip.u * 1.4 : parent.height
                        verticalAlignment: Text.AlignVCenter
                        text: card.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: tip.look.c.text; opacity: card.down ? 0.6 : 1
                        font { family: tip.look.font; weight: card.now ? 700 : 600; pixelSize: tip.u * 0.68 }
                    }
                    HoverHandler { id: point; onHoveredChanged: if (hovered) { off.stop(); peek.restart(); } else { peek.stop(); off.restart(); } }
                    Timer { id: peek; interval: 380; onTriggered: if (tip.bar.cfg.task_peek !== false && !card.down && card.key) tip.bar.highlight([card.key]) }
                    MouseArea {
                        id: press
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => {
                            peek.stop();
                            tip.bar.highlight([]);
                            if (m.button === Qt.MiddleButton) { tip.bar.tasks.requestClose(card.row); return; }
                            tip.bar.wire.sound("select", card.index);
                            tip.bar.tasks.requestActivate(card.row);
                            tip.hide();
                        }
                    }
                    Rectangle {
                        id: bin
                        anchors { right: parent.right; bottom: parent.bottom; rightMargin: tip.u * 0.2; bottomMargin: (tip.pictures ? tip.u * 1.4 : parent.height) / 2 - height / 2 }
                        width: tip.u * 1.1; height: width; radius: width / 2
                        color: gone.containsMouse ? "#ff3d6e" : "transparent"
                        opacity: point.hovered ? 1 : 0.45
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Glyph { anchors.centerIn: parent; width: parent.width * 0.55; height: width; name: "close"; ink: "white" }
                        MouseArea { id: gone; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { peek.stop(); tip.bar.highlight([]); tip.bar.tasks.requestClose(card.row); } }
                    }
                }
            }
        }
        Row {                       // this app plays the music
            visible: tip.plays
            spacing: tip.u * 0.35
            Repeater {
                model: ["prev", tip.plays && tip.bar.wire.np.playing ? "pause" : "play", "next"]
                Rectangle {
                    required property string modelData
                    width: tip.u * 1.5; height: width; radius: width / 2
                    color: Qt.alpha(knob.containsMouse ? tip.look.c.accent : tip.look.c.b2, 0.9)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Glyph { anchors.centerIn: parent; width: parent.width * 0.5; height: width; name: parent.modelData; ink: "white" }
                    MouseArea { id: knob; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tip.bar.wire.player(({ prev: "prev", next: "next" })[parent.modelData] || "toggle") }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, tip.pictures && tip.amount === 1 ? tip.u * 5.9 : tip.u * 11)
                text: tip.plays ? tip.bar.wire.np.title : ""
                textFormat: Text.PlainText; elide: Text.ElideRight
                color: tip.look.c.dim; font { family: tip.look.font; weight: 600; pixelSize: tip.u * 0.66 }
            }
        }
    }
}
