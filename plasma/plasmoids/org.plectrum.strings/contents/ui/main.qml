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

    Look { id: theme; finish: Plasmoid.configuration.finish }
    Link {
        id: link
        frames: !root.gaming
        onFrame: f => root.fed(f.q ? null : f.m)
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
        Layout.minimumWidth: upright ? 0 : height * 4.6
        Layout.preferredWidth: upright ? -1 : height * 6.2
        Layout.minimumHeight: upright ? width : 0
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: m => { if (m.button === Qt.MiddleButton) link.player("toggle"); else root.expanded = !root.expanded; }
        onWheel: w => link.player(w.angleDelta.y > 0 ? "prev" : "next")

        Harp {
            id: harp
            anchors.fill: parent
            visible: !mini.upright
            clip: true
            look: theme
            unit: height / 130
            pitch: height / 11
            cx: height * 0.62
            discRadius: disc.width / 2
            fillet: height * 0.42
            thickness: 1.15
            opacity: label.visible ? 0.32 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
        Disc {
            id: disc
            property real spin: 0
            look: theme
            cover: root.np ? root.np.art : ""
            x: (mini.upright ? mini.width / 2 : harp.cx) - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(mini.height, mini.width) * (root.np ? 0.64 : 0.0)
            height: width
            Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.OutElastic } }
        }
        Text {
            id: label
            visible: !mini.upright && (mini.containsMouse || root.streak > 4)
            anchors { left: parent.left; leftMargin: parent.height * 1.35; right: parent.right; verticalCenter: parent.verticalCenter }
            text: root.streak > 4 ? "×" + root.streak : root.np ? root.np.title : "Nothing playing"
            elide: Text.ElideRight; textFormat: Text.PlainText
            font { family: theme.sign; pixelSize: mini.height * (root.streak > 4 ? 0.56 : 0.36) }
            color: root.streak > 99 ? theme.strings[2] : theme.cream
            transformOrigin: Item.Left
        }
        SequentialAnimation {
            id: bump
            NumberAnimation { target: label; property: "scale"; to: 1.16; duration: 30 }
            NumberAnimation { target: label; property: "scale"; to: 1; duration: 170; easing.type: Easing.OutBack }
        }
        Text {          // a long streak just snapped
            id: lost
            x: label.x; color: theme.strings[0]; opacity: 0
            font: label.font
            ParallelAnimation {
                id: fall
                NumberAnimation { target: lost; property: "opacity"; from: 1; to: 0; duration: 700; easing.type: Easing.InQuad }
                NumberAnimation { target: lost; property: "y"; from: mini.height * 0.15; to: mini.height; duration: 700; easing.type: Easing.InBack }
                NumberAnimation { target: lost; property: "rotation"; from: 0; to: 24; duration: 700 }
            }
        }
        Connections {
            target: root
            function onFed(levels) { harp.levels = levels; if (levels) harp.still = false; }
            function onTapped(snapped) {
                harp.pluck(Math.floor(Math.random() * 6), 0.5 + Math.random() * 0.3, mini.height * 0.1);
                bump.restart();
                if (snapped) { lost.text = "×" + snapped; fall.restart(); harp.strum(mini.height * 0.4); }
            }
        }
        FrameAnimation {
            running: !root.gaming && mini.visible && (root.playing || !harp.still || disc.spin > 0.01)
            onTriggered: {
                const dt = Math.min(frameTime, 0.05);
                harp.step(dt);
                disc.spin += ((root.playing ? 1 : 0) - disc.spin) * Math.min(1, dt * 2.2);
                disc.angle = (disc.angle - dt * disc.spin * 1.9) % 6.2831853;
            }
        }
    }

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth: Kirigami.Units.gridUnit * 19
        Layout.preferredHeight: Kirigami.Units.gridUnit * 25
        Layout.minimumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight
        ColumnLayout {
            anchors { fill: parent; margins: Kirigami.Units.gridUnit * 0.8 }
            spacing: Kirigami.Units.smallSpacing
            Disc {
                id: bigDisc
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12.5
                Layout.preferredHeight: Layout.preferredWidth
                look: theme
                cover: root.np ? root.np.art : ""
                FrameAnimation { running: root.expanded && root.playing; onTriggered: bigDisc.angle = (bigDisc.angle - frameTime * 1.9) % 6.2831853 }
            }
            Text {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.largeSpacing
                horizontalAlignment: Text.AlignHCenter
                text: root.np ? root.np.title : "Nothing playing"
                elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: theme.sign; pixelSize: Kirigami.Units.gridUnit * 1.35 }
                color: Kirigami.Theme.textColor
            }
            PC.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.np ? [root.np.artist || root.np.player, root.np.key].filter(Boolean).join("  ·  ") : "Press play for your Music folder"
                elide: Text.ElideRight; textFormat: Text.PlainText
                opacity: 0.75
            }
            PC.Slider {
                id: seek
                Layout.fillWidth: true
                enabled: !!root.np && root.np.len > 0 && root.np.seek
                onMoved: link.player("seek", value * root.np.len)
                Timer { interval: 500; repeat: true; triggeredOnStart: true; running: root.expanded && !seek.pressed; onTriggered: seek.value = root.np && root.np.len ? link.position() / root.np.len : 0 }
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: ["prev", "toggle", "next", "mute"]
                    Rectangle {
                        id: btn
                        required property string modelData
                        required property int index
                        readonly property bool big: modelData === "toggle"
                        Layout.preferredWidth: Kirigami.Units.gridUnit * (big ? 3 : 2.3)
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: width / 2
                        color: hov.hovered ? theme.strings[index + 1] : big ? theme.cream : Qt.alpha(theme.cream, 0.13)
                        scale: tap.pressed ? 0.86 : hov.hovered ? 1.08 : 1
                        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                        Glyph {
                            anchors.centerIn: parent
                            width: parent.width * 0.44; height: width
                            name: btn.big ? (root.playing ? "pause" : "play") : btn.modelData === "mute" ? (link.muted ? "mute" : "sound") : btn.modelData
                            color: hov.hovered || btn.big ? theme.ink : theme.cream
                        }
                        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) link.sound("hover", btn.index) }
                        TapHandler { id: tap; onTapped: { link.sound("select", btn.index); if (btn.modelData === "mute") link.send({ c: "mute", on: !link.muted }); else link.player(btn.modelData); } }
                        PC.ToolTip { text: btn.modelData === "mute" ? (link.muted ? "Turn desktop sounds on" : "Turn desktop sounds off") : ""; visible: hov.hovered && text !== "" }
                    }
                }
            }
        }
    }
}
