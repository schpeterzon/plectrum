import QtQuick

// Which virtual desktop you came to: a ball rolls to its number.
Item {
    id: pager
    property var look
    property real u: 1
    property int columns: 1
    property int rows: 1
    property int count: 1
    property int now: 0                 // from 0
    property int was: 0
    property bool up: false             // in the picture
    readonly property real cell: 104 * u
    readonly property real frame: 5 * u

    function start(from, to) { roll.stop(); was = from; ball.shown = from; ball.col = from % columns; ball.row = Math.floor(from / columns); now = to; }
    function go(late) { wait.duration = late ? 110 : 0; roll.restart(); }       // late: once the pill is up

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        y: pager.up ? parent.height - height - 92 * pager.u : parent.height - 40 * pager.u
        width: pager.columns * pager.cell + 2 * pager.frame; height: pager.rows * pager.cell * 0.86 + 2 * pager.frame
        radius: pager.rows > 1 ? pager.cell * 0.5 : height / 2
        opacity: pager.up ? 1 : 0
        scale: pager.up ? 1 : 0.85
        color: Qt.tint("#e6100c18", Qt.alpha(pager.look.c.accent, 0.42))
        border { width: pager.frame; color: "white" }
        Behavior on y { NumberAnimation { duration: pager.up ? 420 : 260; easing.type: pager.up ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 } }
        Behavior on scale { NumberAnimation { duration: pager.up ? 420 : 260; easing.type: pager.up ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 } }
        Behavior on opacity { NumberAnimation { duration: pager.up ? 120 : 240 } }

        Repeater {
            model: pager.count
            Text {
                required property int index
                x: pager.frame + (index % pager.columns) * pager.cell; y: pager.frame + Math.floor(index / pager.columns) * pager.cell * 0.86
                width: pager.cell; height: pager.cell * 0.86
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: index + 1
                font { family: pager.look.round; weight: 600; pixelSize: Math.max(1, 34 * pager.u) }
                color: "white"; opacity: 0.8
            }
        }
        Rectangle {
            id: ball
            property real col: 0
            property real row: 0
            property int shown: 0
            x: pager.frame + col * pager.cell + (pager.cell - width) / 2; y: pager.frame + (row * pager.cell + (pager.cell - pager.frame) / 2) * 0.86 + pager.frame * 0.43 - height / 2
            width: 74 * pager.u; height: width; radius: width / 2
            rotation: (col + row) * 360
            color: pager.look.c.accent
            border { width: pager.frame; color: "white" }
            Text {
                anchors.centerIn: parent
                text: ball.shown + 1
                font { family: pager.look.round; weight: 600; pixelSize: Math.max(1, 38 * pager.u) }
                color: "white"
            }
        }
    }
    SequentialAnimation {
        id: roll
        PauseAnimation { id: wait }
        ParallelAnimation {
            NumberAnimation { target: ball; property: "col"; to: pager.now % pager.columns; duration: 550; easing.type: Easing.OutBack; easing.overshoot: 0.6 }
            NumberAnimation { target: ball; property: "row"; to: Math.floor(pager.now / pager.columns); duration: 550; easing.type: Easing.OutBack; easing.overshoot: 0.6 }
            SequentialAnimation { PauseAnimation { duration: 180 } ScriptAction { script: ball.shown = pager.now } }
        }
    }
}
