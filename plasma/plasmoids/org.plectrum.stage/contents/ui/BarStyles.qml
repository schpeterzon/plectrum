import QtQuick
import "shared"

// The taskbar's four styles, each drawn at work on a little bar of its own. Pick one and the real taskbar changes with it.
Grid {
    id: pick
    property var ui
    property string value
    property bool moving: false             // the section is on screen
    property bool own: true                 // tiles in the combo's colours, not all in one
    property int at: 1                      // the "window" in front
    signal picked(string value)
    readonly property var styles: [["circles", "Hit circles"], ["slider", "Slider"], ["plates", "Plates"], ["icons", "Just icons"]]
    columns: 2
    spacing: 10 * ui.u
    Timer { interval: 1300; repeat: true; running: pick.moving; onTriggered: pick.at = (pick.at + 1) % 4 }

    Repeater {
        model: pick.styles
        Rectangle {
            id: card
            required property var modelData
            required property int index
            readonly property string style: modelData[0]
            readonly property bool on: pick.value === style
            readonly property real t: 50 * pick.ui.u        // the little bar's height
            readonly property real cell: ({ circles: 56, slider: 50, plates: 58, icons: 46 })[style] * pick.ui.u
            width: (pick.width - pick.spacing) / 2; height: 126 * pick.ui.u; radius: 14 * pick.ui.u
            color: on ? pick.ui.look.deepen(pick.ui.look.c.accent, 0.3) : area.containsMouse ? pick.ui.look.c.b3 : pick.ui.look.c.b4
            Behavior on color { ColorAnimation { duration: 160 } }
            border { width: on ? 3 * pick.ui.u : 0; color: pick.ui.look.c.accent }
            scale: area.pressed ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
            Accessible.name: modelData[1]
            Accessible.role: Accessible.RadioButton
            Accessible.checked: on

            Item {
                id: strip
                x: (parent.width - width) / 2; y: 16 * pick.ui.u
                width: card.cell * 4; height: card.t
                function tone(i) { return pick.own ? pick.ui.look.combo(i) : pick.ui.look.c.accent; }
                Rectangle { anchors { fill: parent; leftMargin: -12 * pick.ui.u; rightMargin: -12 * pick.ui.u } radius: 10 * pick.ui.u; color: Qt.alpha(pick.ui.look.c.b6, 0.85) }
                Rectangle {         // the slider's track
                    visible: card.style === "slider"
                    anchors { fill: parent; margins: card.t * 0.09 }
                    radius: height / 2
                    color: Qt.alpha(pick.ui.look.c.accent, 0.22)
                    border { width: Math.max(1.5, card.t * 0.05); color: Qt.alpha("white", 0.85) }
                }
                Item {              // what marks the window in front
                    x: pick.at * card.cell; width: card.cell; height: card.t
                    Behavior on x { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }
                    Disc { visible: card.style === "slider"; anchors.centerIn: parent; width: card.t * 0.86; height: width; look: pick.ui.look; tone: strip.tone(pick.at) }
                    Rectangle {
                        visible: card.style === "circles"
                        anchors.centerIn: parent
                        width: card.t * 1.04; height: width; radius: width / 2
                        color: "transparent"; border { width: card.t * 0.05; color: "white" }
                    }
                    Rectangle { visible: card.style === "icons"; anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: parent.width * 0.62; height: card.t * 0.08; radius: height / 2; color: strip.tone(pick.at) }
                }
                Repeater {
                    model: ["globe", "folder", "music", "gear"]
                    Item {
                        id: tile
                        required property string modelData
                        required property int index
                        readonly property bool front: pick.at === index
                        x: index * card.cell; width: card.cell; height: card.t
                        Slant {
                            visible: card.style === "plates"
                            anchors { fill: parent; leftMargin: 2 * pick.ui.u; rightMargin: 2 * pick.ui.u; topMargin: 4 * pick.ui.u; bottomMargin: 4 * pick.ui.u }
                            radius: 5 * pick.ui.u
                            color: tile.front ? strip.tone(tile.index) : Qt.alpha("white", 0.09)
                            Behavior on color { ColorAnimation { duration: 260 } }
                        }
                        Disc { visible: card.style === "circles"; anchors.centerIn: parent; width: card.t * 0.86; height: width; look: pick.ui.look; tone: strip.tone(tile.index) }
                        Glyph {
                            anchors.centerIn: parent
                            width: Math.round(card.t * (card.style === "circles" || card.style === "slider" ? 0.36 : 0.44)); name: tile.modelData
                            opacity: tile.front || card.style === "circles" ? 1 : 0.6
                            scale: tile.front ? 1.1 : 1
                            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                        }
                    }
                }
            }
            Text {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 * pick.ui.u }
                text: card.modelData[1]
                font { family: pick.ui.look.font; weight: 700; pixelSize: 20 * pick.ui.u }
                color: "white"; opacity: card.on ? 1 : 0.85
            }
            MouseArea {
                id: area
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onEntered: pick.ui.link.sound("hover", card.index)
                onClicked: {
                    if (card.on) return;
                    pick.ui.link.sound("select", card.index);
                    pick.picked(card.style);
                    pick.ui.touched();
                }
            }
        }
    }
}
