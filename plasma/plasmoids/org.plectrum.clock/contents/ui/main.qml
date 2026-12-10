import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import "shared"

// The clock from osu!'s toolbar: a small clock face with a ticking second hand, the time, and how long this session
// has been running. Click it for a calendar.
PlasmoidItem {
    id: root

    property var now: new Date()
    readonly property int since: link.stats ? link.stats.since : 0
    readonly property string timeFormat: Qt.locale().timeFormat(Locale.ShortFormat)

    function clock(d) { return Qt.formatTime(d, root.timeFormat); }
    function running() {
        if (!since)
            return "";
        const m = Math.max(0, Math.floor((now.getTime() / 1000 - since) / 60)), h = Math.floor(m / 60);
        return "running " + (h ? h + "h " + String(m % 60).padStart(2, "0") + "m" : m + "m");
    }
    function day(d) { return (Qt.locale().dayName(d.getDay(), Locale.LongFormat) + " " + d.getDate() + " " + Qt.locale().standaloneMonthName(d.getMonth(), Locale.LongFormat)).toLowerCase(); }

    toolTipMainText: Qt.formatDate(now, Qt.locale().dateFormat(Locale.LongFormat))
    toolTipSubText: running()
    preferredRepresentation: compactRepresentation

    Look { id: theme; skin: link.look }
    Link { id: link }
    Timer { interval: 1000 - root.now.getMilliseconds() + 20; running: true; repeat: true; onTriggered: root.now = new Date() }

    // a hand of the clock below: it turns about the middle of its parent
    component Hand: Rectangle {
        property real turn: 0
        property real reach: 0.3
        width: Math.max(1, parent.width * 0.08); height: parent.height * reach
        x: (parent.width - width) / 2; y: parent.height / 2 - height
        radius: width / 2
        antialiasing: true
        transformOrigin: Item.Bottom
        rotation: turn
    }
    // a clock face: white hands, the second hand in the accent and springing to each second
    component Face: Item {
        id: face
        property real ring: Math.max(1, width * 0.085)
        property bool ready: false
        readonly property real seconds: root.now.getHours() * 3600 + root.now.getMinutes() * 60 + root.now.getSeconds()
        Component.onCompleted: Qt.callLater(() => face.ready = true)
        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border { width: face.ring; color: "white" } antialiasing: true }
        Hand { turn: face.seconds / 120; reach: 0.27; color: "white" }                     // hours: 360° in 12 h
        Hand { turn: face.seconds / 10 % 360; reach: 0.37; color: "white" }               // minutes
        Hand {
            turn: face.seconds * 6
            reach: 0.4; width: Math.max(1, face.width * 0.05)
            color: theme.c.accent
            Behavior on rotation { enabled: face.ready; NumberAnimation { duration: 380; easing.type: Easing.OutElastic; easing.amplitude: 1.6; easing.period: 0.4 } }
        }
        Rectangle { anchors.centerIn: parent; width: face.width * 0.16; height: width; radius: width / 2; color: theme.c.accent }
    }

    compactRepresentation: MouseArea {
        id: mini
        readonly property bool upright: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        readonly property real h: upright ? width : height
        Layout.minimumWidth: upright ? 0 : row.width + h * 0.5
        Layout.minimumHeight: upright ? face.height + stamp.height + h * 0.3 : 0
        hoverEnabled: true
        onEntered: link.sound("hover", 2)
        onClicked: { link.sound(root.expanded ? "back" : "open"); root.expanded = !root.expanded; }
        Rectangle {     // lights up like the buttons on osu!'s toolbar
            anchors.fill: parent
            color: "white"
            opacity: mini.pressed ? 0.2 : mini.containsMouse || root.expanded ? 0.1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.max(2, mini.h * 0.06)
            color: theme.c.accent
            opacity: root.expanded ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
        Item {
            id: row
            anchors.centerIn: parent
            width: mini.upright ? mini.width : face.width + mini.h * 0.22 + words.width
            height: mini.upright ? face.height + stamp.height : mini.h
            Face {
                id: face
                width: mini.h * (mini.upright ? 0.5 : 0.52); height: width
                x: mini.upright ? (row.width - width) / 2 : 0
                y: mini.upright ? 0 : (row.height - height) / 2
            }
            Column {
                id: words
                visible: !mini.upright
                x: face.width + mini.h * 0.22
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    text: root.clock(root.now)
                    font { family: theme.round; weight: 600; pixelSize: mini.h * (sub.visible ? 0.36 : 0.42) }
                    color: "white"
                }
                Text {
                    id: sub
                    visible: text !== "" && mini.h > 26
                    text: root.running()
                    font { family: theme.font; weight: 700; pixelSize: mini.h * 0.2 }
                    color: theme.c.dim
                }
            }
            Text {
                id: stamp
                visible: mini.upright
                anchors { horizontalCenter: parent.horizontalCenter; top: face.bottom; topMargin: mini.h * 0.06 }
                text: Qt.formatTime(root.now, "hh:mm")
                font { family: theme.round; weight: 600; pixelSize: mini.h * 0.24 }
                color: "white"
            }
        }
    }

    fullRepresentation: Item {
        id: full
        readonly property real g: Kirigami.Units.gridUnit
        readonly property var today: new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())
        property int year: today.getFullYear()
        property int month: today.getMonth()
        property int picked: -1
        readonly property int firstDay: Qt.locale().firstDayOfWeek
        readonly property int lead: (new Date(year, month, 1).getDay() - firstDay + 7) % 7
        Layout.preferredWidth: g * 20
        Layout.preferredHeight: adjust.y + adjust.height     // grows with the font, never cuts the last week
        Layout.minimumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight

        function turn(by) {
            const d = new Date(year, month + by, 1);
            year = d.getFullYear(); month = d.getMonth(); picked = -1;
            link.sound("select", by > 0 ? 2 : 1);
            flip.from = by > 0 ? g * 3 : -g * 3; flip.restart();
        }
        function home() { year = today.getFullYear(); month = today.getMonth(); picked = -1; }

        // the parts come in one after another each time it opens
        property real enter: 1
        function part(i) { return Math.max(0, Math.min(1, enter * 1.6 - i * 0.12)); }
        Connections {
            target: root
            function onExpandedChanged() { if (root.expanded) { full.home(); full.enter = 0; opening.restart(); } }
        }
        NumberAnimation { id: opening; target: full; property: "enter"; to: 1; duration: 750; easing.type: Easing.OutCubic }

        // ------------------------------------------------------------ the time, big
        Item {
            id: head
            width: parent.width; height: full.g * 6.2
            opacity: full.part(0)
            clip: true
            Rectangle {
                anchors.fill: parent
                radius: full.g * 0.6
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: theme.deepen(theme.c.accent, 0.36) }
                    GradientStop { position: 1; color: theme.deepen(theme.c.accent, 0.22) }
                }
            }
            Field { anchors.fill: parent; look: theme; unit: 0.3; time: 3; opacity: 0.35 }
            Face {
                id: big
                x: full.g * 1.1; anchors.verticalCenter: parent.verticalCenter
                width: full.g * 4; height: width
                scale: 0.7 + 0.3 * full.part(1)
            }
            Column {
                x: big.x + big.width + full.g * 1.1
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - full.g
                opacity: full.part(1)
                transform: Translate { x: (1 - full.part(1)) * full.g * 2 }
                Text { text: Qt.formatTime(root.now, root.timeFormat.indexOf("s") < 0 ? root.timeFormat.replace("mm", "mm:ss") : root.timeFormat); font { family: theme.round; weight: 600; pixelSize: full.g * 2.3 } color: "white" }
                Text { width: parent.width; text: root.day(root.now); elide: Text.ElideRight; font { family: theme.font; weight: 700; pixelSize: full.g * 0.95 } color: "white" }
                Text { visible: text !== ""; text: root.running(); font { family: theme.font; weight: 600; pixelSize: full.g * 0.75 } color: "#d8ffffff" }
            }
        }

        // ------------------------------------------------------------ the month
        Item {
            id: bar
            anchors { top: head.bottom; topMargin: full.g * 0.8; left: parent.left; right: parent.right }
            height: full.g * 2
            opacity: full.part(2)
            component Arrow: MouseArea {
                id: arrow
                property int by: 1
                width: full.g * 2; height: width
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: link.sound("hover", by > 0 ? 3 : 1)
                onClicked: full.turn(by)
                scale: pressed ? 0.86 : containsMouse ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                Rectangle { anchors.fill: parent; radius: width / 2; color: arrow.containsMouse ? "#24ffffff" : "transparent" }
                Glyph { anchors.centerIn: parent; width: full.g * 0.9; name: "back"; rotation: arrow.by > 0 ? 180 : 0; ink: arrow.containsMouse ? String(theme.c.accent) : "#ffffff" }
            }
            Arrow { by: -1; anchors { left: parent.left; verticalCenter: parent.verticalCenter } }
            Arrow { by: 1; anchors { right: parent.right; verticalCenter: parent.verticalCenter } }
            MouseArea {
                id: title
                anchors.centerIn: parent
                width: name.width + full.g; height: parent.height
                hoverEnabled: true
                cursorShape: off ? Qt.PointingHandCursor : Qt.ArrowCursor
                readonly property bool off: full.year !== full.today.getFullYear() || full.month !== full.today.getMonth()
                onClicked: if (off) { link.sound("back"); full.home(); }
                Text {
                    id: name
                    anchors.centerIn: parent
                    text: Qt.locale().standaloneMonthName(full.month, Locale.LongFormat).toLowerCase() + " " + full.year
                    font { family: theme.font; weight: 700; pixelSize: full.g * 1.15 }
                    color: title.off && title.containsMouse ? theme.c.accent : "white"
                }
            }
        }
        Row {
            id: names
            anchors { top: bar.bottom; topMargin: full.g * 0.5; horizontalCenter: parent.horizontalCenter }
            opacity: full.part(3)
            Repeater {
                model: 7
                Text {
                    required property int index
                    readonly property int wd: (full.firstDay + index) % 7
                    width: grid.cell; horizontalAlignment: Text.AlignHCenter
                    text: Qt.locale().dayName(wd, Locale.ShortFormat).toLowerCase()
                    font { family: theme.font; weight: 700; pixelSize: full.g * 0.72 }
                    color: wd === 0 || wd === 6 ? theme.combo(1) : theme.c.dim
                }
            }
        }
        Grid {
            id: grid
            readonly property real cell: (full.width - full.g) / 7
            anchors { top: names.bottom; topMargin: full.g * 0.35; horizontalCenter: parent.horizontalCenter }
            columns: 7
            opacity: full.part(4)
            transform: Translate { id: slid; x: 0 }
            NumberAnimation { id: flip; target: slid; property: "x"; to: 0; duration: 420; easing.type: Easing.OutExpo }
            Repeater {
                id: days
                model: 42
                MouseArea {
                    id: cell
                    required property int index
                    readonly property var date: new Date(full.year, full.month, 1 - full.lead + index)
                    readonly property bool inMonth: date.getMonth() === full.month
                    readonly property bool isToday: date.getTime() === full.today.getTime()
                    readonly property bool weekend: date.getDay() === 0 || date.getDay() === 6
                    width: grid.cell; height: full.g * 2.05
                    hoverEnabled: true
                    onEntered: if (inMonth) link.sound("rowhover", index % 12)
                    onClicked: { full.picked = index; link.sound("select", index % 4); burst.restart(); }
                    // today is a hit circle; the day you click gets a ring in a combo colour
                    Rectangle {
                        id: disc
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height) * 0.9; height: width; radius: width / 2
                        color: cell.isToday ? theme.c.accent : cell.containsMouse ? "#1fffffff" : "transparent"
                        border { width: cell.isToday ? Math.max(2, full.g * 0.14) : full.picked === cell.index ? Math.max(2, full.g * 0.12) : 0; color: cell.isToday ? "white" : theme.combo(cell.index) }
                        scale: cell.pressed ? 0.9 : cell.containsMouse ? 1.08 : 1
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                    }
                    Rectangle {     // the approach circle closing in, when you click a day
                        id: approach
                        anchors.centerIn: parent
                        width: disc.width; height: width; radius: width / 2
                        color: "transparent"
                        border { width: Math.max(2, full.g * 0.1); color: theme.combo(cell.index) }
                        opacity: 0
                        ParallelAnimation {
                            id: burst
                            NumberAnimation { target: approach; property: "scale"; from: 1; to: 1.6; duration: 420; easing.type: Easing.OutCubic }
                            NumberAnimation { target: approach; property: "opacity"; from: 0.9; to: 0; duration: 420 }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: cell.date.getDate()
                        font { family: theme.round; weight: cell.isToday ? 600 : 500; pixelSize: full.g * 0.95 }
                        color: cell.isToday ? "white" : !cell.inMonth ? "#55ffffff" : cell.weekend ? theme.combo(1) : "white"
                    }
                }
            }
            WheelHandler { onWheel: e => full.turn(e.angleDelta.y > 0 ? -1 : 1) }
        }
        MouseArea {
            id: adjust
            anchors { top: grid.bottom; topMargin: full.g * 0.2; right: parent.right }
            width: adjustText.width + full.g; height: full.g * 1.6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            opacity: full.part(5)
            onEntered: link.sound("hover", 4)
            onClicked: { link.sound("select"); root.expanded = false; KCMUtils.KCMLauncher.openSystemSettings("kcm_clock"); }
            Text { id: adjustText; anchors.centerIn: parent; text: "set date and time"; font { family: theme.font; weight: 700; pixelSize: full.g * 0.75 } color: adjust.containsMouse ? theme.c.accent : theme.c.dim }
        }
    }
}
