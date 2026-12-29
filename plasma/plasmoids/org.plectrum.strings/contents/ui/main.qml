import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager
import "shared"

PlasmoidItem {
    id: root

    readonly property var np: link.np
    readonly property bool playing: !!np && np.playing
    property int streak: 0
    property bool gaming: false         // a fullscreen window is up: stop animating

    toolTipMainText: np ? np.title : "Plectrum"
    toolTipSubText: np ? np.artist : "Nothing playing"
    Plasmoid.status: np || streak > 4 ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus

    Look { id: theme; skin: link.look }
    Link {
        id: link
        frames: !root.gaming
        onFrame: f => { if (f.q || f.m) root.fed(f.q ? null : f.m); }
        onMessage: m => {
            if (m.t === "tap") {
                root.streak = m.n;
                root.tapped(m.snap || 0);
                fade.restart();
            }
        }
    }
    signal fed(var levels)
    signal tapped(int snapped)
    Timer { id: fade; interval: 6000; onTriggered: root.streak = 0 }

    TaskManager.TasksModel {
        id: windows
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByScreen: true
        screenGeometry: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        function look() {
            let full = false;
            for (let i = 0; i < count && !full; ++i)
                full = data(index(i, 0), TaskManager.AbstractTasksModel.IsFullScreen) === true && data(index(i, 0), TaskManager.AbstractTasksModel.IsActive) === true;
            root.gaming = full;
        }
        onDataChanged: later.restart()
        onCountChanged: later.restart()
    }
    Timer { id: later; interval: 200; onTriggered: windows.look() }

    compactRepresentation: MouseArea {
        id: mini
        readonly property bool upright: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        property var levels: [0, 0, 0, 0, 0]
        Layout.minimumWidth: upright ? 0 : height + label.width + Math.min(height * 0.35, label.width)
        Layout.minimumHeight: upright ? width : 0
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onEntered: link.sound("hover", 1)
        onClicked: m => { if (m.button === Qt.MiddleButton) link.player("toggle"); else { link.sound("select"); root.expanded = !root.expanded; } }
        onWheel: w => link.player(w.angleDelta.y > 0 ? "prev" : "next")

        Row {           // five small bars while something plays, a note otherwise
            id: meter
            opacity: root.playing ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 260 } }
            x: (parent.height - width) / 2
            width: parent.height * 0.48; height: parent.height * 0.5
            anchors.verticalCenter: parent.verticalCenter
            spacing: width * 0.09
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    anchors.bottom: parent.bottom
                    width: meter.width * 0.128; radius: width / 2
                    height: Math.max(width, meter.height * mini.levels[index])
                    color: theme.c.accent
                    Behavior on height { NumberAnimation { duration: 90 } }
                }
            }
        }
        Glyph { opacity: 1 - meter.opacity; scale: 1 - meter.opacity * 0.4; x: (parent.height - width) / 2; anchors.verticalCenter: parent.verticalCenter; width: parent.height * 0.46; name: "music" }
        Item {          // the song's title, or the combo while you type; the row makes room for it bit by bit
            id: label
            readonly property bool counting: root.streak > 4
            readonly property string title: root.np ? root.np.title : ""
            property real turn: 1           // the old title goes out at the top, the new one comes in from below
            visible: !mini.upright
            x: parent.height * 1.02
            height: parent.height
            width: mini.upright ? 0 : counting ? combo.implicitWidth : Math.min(song.implicitWidth, mini.height * 6)
            Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }
            onTitleChanged: { old.text = song.text; song.text = title; turning.restart(); }
            Component.onCompleted: { song.text = title; turning.complete(); }
            NumberAnimation { id: turning; target: label; property: "turn"; from: 0; to: 1; duration: 460; easing.type: Easing.OutCubic }
            component Name: Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, mini.height * 6)
                elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: theme.font; weight: 700; pixelSize: mini.height * 0.36 }
                color: "white"
            }
            Item {
                anchors.fill: parent
                clip: true
                opacity: label.counting ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Name { id: old; anchors.verticalCenterOffset: -label.turn * mini.height * 0.34; opacity: Math.max(0, 1 - label.turn * 1.8) }
                Name { id: song; anchors.verticalCenterOffset: (1 - label.turn) * mini.height * 0.34; opacity: label.turn }
            }
            Text {
                id: combo
                anchors.verticalCenter: parent.verticalCenter
                text: (label.counting ? root.streak : last) + "x"
                property int last: 5
                font { family: theme.round; weight: 600; pixelSize: mini.height * 0.56 }
                color: root.streak > 99 ? "#ffcc22" : "white"
                transformOrigin: Item.Left
                opacity: label.counting ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }
        SequentialAnimation {
            id: bump
            NumberAnimation { target: combo; property: "scale"; to: 1.16; duration: 30 }
            NumberAnimation { target: combo; property: "scale"; to: 1; duration: 170; easing.type: Easing.OutBack }
        }
        Text {          // combo break
            id: lost
            x: label.x; color: "#ff6680"; opacity: 0
            font { family: theme.round; weight: 600; pixelSize: mini.height * 0.56 }
            ParallelAnimation {
                id: fall
                NumberAnimation { target: lost; property: "opacity"; from: 1; to: 0; duration: 700; easing.type: Easing.InQuad }
                NumberAnimation { target: lost; property: "y"; from: mini.height * 0.15; to: mini.height; duration: 700; easing.type: Easing.InBack }
                NumberAnimation { target: lost; property: "rotation"; from: 0; to: 24; duration: 700 }
            }
        }
        Connections {
            target: root
            function onFed(m) {
                const edge = [0, 3, 9, 26, 70, 160];
                mini.levels = m ? [0, 1, 2, 3, 4].map(i => Math.min(1, Math.sqrt(Math.max.apply(null, m.slice(edge[i], edge[i + 1])) / 255) * (1 + i * 0.15))) : [0, 0, 0, 0, 0];
            }
            function onTapped(snapped) {
                if (root.streak > 4) { bump.restart(); combo.last = root.streak; }
                if (snapped) { lost.text = snapped + "x"; fall.restart(); }
            }
        }
    }

    fullRepresentation: Item {
        id: full
        readonly property real g: Kirigami.Units.gridUnit
        readonly property var np: root.np
        readonly property string song: np ? np.title + "\n" + np.artist : ""
        Layout.preferredWidth: g * 24
        Layout.preferredHeight: g * 17.5
        Layout.minimumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight

        // everything arrives one after another each time it opens
        property real enter: 1
        function part(i) { return Math.max(0, Math.min(1, enter * 1.5 - i * 0.13)); }
        Connections {
            target: root
            function onExpandedChanged() { if (root.expanded) { full.enter = 0; opening.restart(); } }
        }
        NumberAnimation { id: opening; target: full; property: "enter"; to: 1; duration: 800; easing.type: Easing.OutCubic }
        // and a new song slides in
        property real swap: 1
        onSongChanged: { swap = 0; swapping.restart(); }
        NumberAnimation { id: swapping; target: full; property: "swap"; to: 1; duration: 650; easing.type: Easing.OutExpo }

        function clock(s) { s = Math.max(0, Math.floor(s || 0)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }

        // ------------------------------------------------------------ the cover
        Rectangle {
            id: hero
            width: parent.width; height: full.g * 10.6
            radius: full.g * 0.6
            clip: true
            color: theme.c.head
            opacity: full.part(0)
            Field { anchors.fill: parent; look: theme; unit: 0.32; time: 4; visible: blur.status !== Image.Ready }
            Image {         // the cover again, so small that it comes out blurred
                id: blur
                anchors.fill: parent
                source: full.np ? full.np.art : ""
                sourceSize: Qt.size(24, 24)
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: true
                opacity: status === Image.Ready ? 0.9 : 0
                Behavior on opacity { NumberAnimation { duration: 500 } }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#400d0a14" }
                    GradientStop { position: 0.55; color: "#a00d0a14" }
                    GradientStop { position: 1; color: "#f00d0a14" }
                }
            }
            Row {           // a small visualiser along the bottom
                id: viz
                property var levels: new Array(40).fill(0)
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: full.g * 0.6 }
                height: full.g * 2.2
                spacing: full.g * 0.12
                opacity: root.playing ? 0.75 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }
                Repeater {
                    model: 40
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: (viz.width - 39 * viz.spacing) / 40
                        height: Math.max(width * 0.6, viz.height * viz.levels[index])
                        radius: width / 2
                        color: { const a = theme.c.accent, t = index / 39; return t < 0.5 ? Qt.darker(a, 1.5 - t) : Qt.lighter(a, 0.5 + t); }     // the skin's accent, deep in the bass and light in the treble
                        Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
                    }
                }
                Connections {
                    target: root
                    enabled: root.expanded
                    function onFed(m) {
                        if (!m) { viz.levels = new Array(40).fill(0); return; }
                        const out = [];
                        for (let i = 0; i < 40; ++i) {      // spread like we hear: bass on a few bars, treble lifted so it shows
                            const a = Math.floor(Math.pow(i / 40, 2) * 190), b = Math.max(a + 1, Math.floor(Math.pow((i + 1) / 40, 2) * 190));
                            out.push(Math.min(1, Math.sqrt(Math.max.apply(null, m.slice(a, b)) / 255) * (0.9 + i / 40)));
                        }
                        viz.levels = out;
                    }
                }
            }

            Kirigami.ShadowedImage {
                id: art
                x: full.g; y: full.g
                width: full.g * 7.4; height: width
                radius: full.g * 0.45
                shadow { size: full.g * 1.2; color: "#a0000000"; yOffset: full.g * 0.2 }
                color: theme.c.b4
                source: full.np ? full.np.art : ""
                sourceSize: Qt.size(256, 256)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: full.part(1)
                scale: (0.85 + 0.15 * full.part(1)) * (0.92 + 0.08 * full.swap)
                Glyph { anchors.centerIn: parent; width: parent.width * 0.36; name: "music"; visible: parent.status !== Image.Ready; ink: String(theme.c.accent) }
            }
            Column {
                x: art.x + art.width + full.g
                width: parent.width - x - full.g
                y: full.g * 1.1
                spacing: full.g * 0.25
                opacity: full.part(2) * full.swap
                transform: Translate { x: (1 - full.part(2)) * full.g * 2 + (1 - full.swap) * full.g * 3 }
                Flow {          // which player; the others are a click away
                    width: parent.width
                    spacing: full.g * 0.3
                    Repeater {
                        model: full.np ? [{ name: full.np.name, id: full.np.player, playing: full.np.playing, current: true }].concat(full.np.others || []).slice(0, 4) : []
                        MouseArea {
                            id: chip
                            required property var modelData
                            readonly property bool current: !!modelData.current
                            width: chipText.implicitWidth + full.g * (modelData.playing ? 1.9 : 1.1); height: full.g * 1.25
                            hoverEnabled: true
                            cursorShape: current ? Qt.ArrowCursor : Qt.PointingHandCursor
                            scale: containsMouse && !current ? 1.07 : 1
                            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                            onEntered: if (!current) link.sound("hover", 2)
                            onClicked: if (!current) { link.sound("select", 2); link.send({ c: "use", name: modelData.name }); }
                            Rectangle {
                                anchors.fill: parent; radius: height / 2
                                color: chip.current ? theme.c.accent : chip.containsMouse ? "#30ffffff" : "transparent"
                                border { width: chip.current ? 0 : 1; color: "#70ffffff" }
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }
                            Rectangle {     // a dot that breathes while it plays
                                visible: chip.modelData.playing
                                x: full.g * 0.45; anchors.verticalCenter: parent.verticalCenter
                                width: full.g * 0.38; height: width; radius: width / 2
                                color: chip.current ? "#26301a" : "#b3ff66"
                                SequentialAnimation on opacity { running: chip.modelData.playing && root.expanded; loops: Animation.Infinite; NumberAnimation { to: 0.35; duration: 600; easing.type: Easing.InOutSine } NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine } }
                            }
                            Text {
                                id: chipText
                                anchors { right: parent.right; rightMargin: full.g * 0.55; verticalCenter: parent.verticalCenter }
                                text: String(chip.modelData.id).toUpperCase()
                                textFormat: Text.PlainText
                                font { family: theme.font; weight: 700; pixelSize: full.g * 0.62; letterSpacing: full.g * 0.04 }
                                color: chip.current ? "#26301a" : "white"
                            }
                        }
                    }
                }
                Text { width: parent.width; text: full.np ? full.np.title : "Nothing playing"; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: theme.font; weight: 700; pixelSize: full.g * 1.45 } lineHeight: 0.95; color: "white" }
                Text { width: parent.width; text: full.np ? full.np.artist || full.np.player : "Press play for your Music folder"; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: theme.font; weight: 600; pixelSize: full.g * 0.95 } color: "#e8ffffff" }
                Text { width: parent.width; visible: text !== ""; text: full.np && full.np.album !== full.np.artist ? full.np.album : ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: theme.font; weight: 600; pixelSize: full.g * 0.8 } color: theme.c.dim }
            }
        }

        // ------------------------------------------------------------ where we are in the song
        Item {
            id: bar
            property real at: 0
            readonly property bool can: !!full.np && full.np.len > 0 && full.np.seek
            readonly property bool hot: seek.containsMouse || seek.pressed
            anchors { left: parent.left; right: parent.right; top: hero.bottom; topMargin: full.g * 0.9 }
            height: full.g * 1.2
            opacity: full.part(3)
            FrameAnimation {
                running: root.expanded && !seek.pressed && !!full.np
                onTriggered: bar.at = full.np && full.np.len ? Math.min(1, link.position() / full.np.len) : 0
            }
            Text { id: now; anchors.verticalCenter: parent.verticalCenter; width: full.g * 2.6; text: full.clock(bar.at * (full.np ? full.np.len : 0)); font { family: theme.font; weight: 700; pixelSize: full.g * 0.75 } color: theme.c.dim; horizontalAlignment: Text.AlignLeft }
            Text { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: full.g * 2.6; text: full.np && full.np.len ? full.clock(full.np.len) : "--:--"; font { family: theme.font; weight: 700; pixelSize: full.g * 0.75 } color: theme.c.dim; horizontalAlignment: Text.AlignRight }
            Rectangle {
                id: track
                anchors { left: now.right; right: parent.right; rightMargin: full.g * 2.6; verticalCenter: parent.verticalCenter }
                height: full.g * (bar.hot ? 0.5 : 0.3); radius: height / 2
                color: theme.c.b3
                Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                Rectangle {
                    width: Math.max(parent.height, parent.width * bar.at); height: parent.height; radius: parent.radius
                    visible: bar.at > 0
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: theme.c.accent } GradientStop { position: 1; color: theme.combo(1) } }
                }
                Rectangle {     // the knob, when the pointer is near
                    x: parent.width * bar.at - width / 2; anchors.verticalCenter: parent.verticalCenter
                    width: full.g * 1.05; height: width; radius: width / 2
                    color: "white"
                    scale: bar.hot && bar.can ? (seek.pressed ? 1.2 : 1) : 0
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                }
                MouseArea {
                    id: seek
                    anchors { fill: parent; topMargin: -full.g * 0.6; bottomMargin: -full.g * 0.6 }
                    hoverEnabled: true
                    enabled: bar.can
                    cursorShape: Qt.PointingHandCursor
                    function move(x) { bar.at = Math.max(0, Math.min(1, x / width)); }
                    onPressed: m => move(m.x)
                    onPositionChanged: m => { if (pressed) move(m.x); }
                    onReleased: { link.sound("select", 1); link.player("seek", bar.at * full.np.len); }
                }
            }
        }

        // ------------------------------------------------------------ the buttons
        Item {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: full.g * 3.9
            Row {
                anchors.centerIn: parent
                spacing: full.g * 1.1
                Repeater {
                    model: ["prev", "toggle", "next"]
                    MouseArea {
                        id: btn
                        required property string modelData
                        required property int index
                        readonly property bool big: modelData === "toggle"
                        width: full.g * (big ? 3.6 : 2.6); height: width
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        opacity: full.part(4 + index * 0.5)
                        scale: (0.5 + 0.5 * full.part(4 + index * 0.5)) * (pressed ? 0.86 : containsMouse ? 1.12 : 1)
                        Behavior on scale { enabled: full.enter >= 1; NumberAnimation { duration: 480; easing.type: Easing.OutElastic } }
                        onEntered: link.sound("hover", index)
                        onClicked: { link.sound("select", index); link.player(modelData); if (big) ring.restart(); else nudge.restart(); }
                        Rectangle {
                            anchors.fill: parent; radius: width / 2
                            color: btn.big ? theme.c.accent : btn.containsMouse ? "#24ffffff" : "transparent"
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                        Rectangle {     // a ring goes out when you press play
                            id: wave
                            anchors.centerIn: parent; width: parent.width; height: width; radius: width / 2
                            color: "transparent"; border { width: full.g * 0.18; color: theme.c.accent }
                            opacity: 0
                            ParallelAnimation {
                                id: ring
                                NumberAnimation { target: wave; property: "scale"; from: 1; to: 1.7; duration: 600; easing.type: Easing.OutCubic }
                                NumberAnimation { target: wave; property: "opacity"; from: 0.8; to: 0; duration: 600; easing.type: Easing.OutQuad }
                            }
                        }
                        Glyph {
                            id: icon
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: btn.big && !root.playing ? full.g * 0.12 : 0
                            width: full.g * (btn.big ? 1.5 : 1.25)
                            name: btn.big ? (root.playing ? "pause" : "play") : btn.modelData
                            ink: !btn.big && btn.containsMouse ? String(theme.c.accent) : "#ffffff"
                            SequentialAnimation {
                                id: nudge
                                NumberAnimation { target: icon; property: "anchors.horizontalCenterOffset"; to: (btn.modelData === "next" ? 1 : -1) * full.g * 0.45; duration: 80; easing.type: Easing.OutQuad }
                                NumberAnimation { target: icon; property: "anchors.horizontalCenterOffset"; to: 0; duration: 420; easing.type: Easing.OutElastic }
                            }
                        }
                    }
                }
            }
            MouseArea {
                id: hush
                anchors { right: parent.right; rightMargin: full.g * 0.6; verticalCenter: parent.verticalCenter }
                width: full.g * 2; height: width
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                opacity: full.part(6) * (containsMouse ? 1 : 0.7)
                scale: pressed ? 0.86 : containsMouse ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutElastic } }
                onEntered: link.sound("hover", 4)
                onClicked: { link.sound("select", 4); link.send({ c: "mute", on: !link.muted }); }
                Glyph { anchors.centerIn: parent; width: full.g * 1.05; name: link.muted ? "mute" : "sound"; ink: parent.containsMouse ? String(theme.c.accent) : "#ffffff" }
                PC.ToolTip { text: link.muted ? "Turn desktop sounds on" : "Turn desktop sounds off"; visible: hush.containsMouse }
            }
        }
    }
}
