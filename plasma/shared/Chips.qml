import QtQuick

// Pick one of a few: options is [[value, label], ...]. With a text, the label sits on the left and the chips on the right.
Item {
    id: chips
    property var ui
    property string text: ""
    property var options: []
    property var value
    property var off: []                    // values that cannot be picked now
    signal pick(var value)
    width: parent ? parent.width : 400
    height: (text ? label.height + 8 * ui.u : 0) + flow.height + 6 * ui.u
    Text { id: label; visible: chips.text !== ""; text: chips.text; font { family: chips.ui.look.font; weight: 600; pixelSize: 22 * chips.ui.u } color: "white"; opacity: 0.88 }
    Flow {
        id: flow
        y: chips.text ? label.height + 8 * chips.ui.u : 0
        width: parent.width
        spacing: 8 * chips.ui.u
        Repeater {
            model: chips.options
            Rectangle {
                id: chip
                required property var modelData
                required property int index
                readonly property bool on: chips.value === modelData[0]
                readonly property bool blocked: chips.off.indexOf(modelData[0]) >= 0
                width: words.implicitWidth + 34 * chips.ui.u; height: 42 * chips.ui.u; radius: height / 2
                color: on ? chips.ui.look.c.accent : area.containsMouse && !blocked ? chips.ui.look.c.b2 : chips.ui.look.c.b3
                opacity: blocked ? 0.4 : 1
                Behavior on color { ColorAnimation { duration: 130 } }
                scale: area.pressed ? 0.94 : 1
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                Text { id: words; anchors.centerIn: parent; text: chip.modelData[1]; font { family: chips.ui.look.font; weight: 700; pixelSize: 19 * chips.ui.u } color: chip.on ? "#1a1420" : "white" }
                Accessible.name: chip.modelData[1]
                Accessible.role: Accessible.RadioButton
                Accessible.checked: chip.on
                MouseArea {
                    id: area
                    anchors.fill: parent; hoverEnabled: true; cursorShape: chip.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onEntered: chips.ui.link.sound("hover", chip.index % 6)
                    onClicked: {
                        if (chip.blocked || chip.on) return;
                        chips.ui.link.sound("select", chip.index % 4);
                        chips.pick(chip.modelData[0]);
                        if (chips.ui.touched) chips.ui.touched();
                    }
                }
            }
        }
    }
}
