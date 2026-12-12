import QtQuick
import "shared"

// What one side screen shows and how: right-click it, "Customise this screen…". Slides in from the right.
Item {
    id: panel
    property var look
    property var link
    property var conf                       // this screen's settings (the plasmoid's configuration)
    property real u: 1
    property bool shown: false
    property var roles: []
    property string role: ""
    property var skins: []
    signal close
    signal move
    signal touched
    function put(key, value) { conf[key] = value; }

    width: 600 * u
    visible: x < parent.width
    enabled: shown
    Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutExpo } }
    Connections {
        target: panel.link
        function onMessage(m) { if (m.t === "skins") panel.skins = m.list; }
    }
    onShownChanged: if (shown) link.send({ c: "skins" })

    Rectangle { anchors.fill: parent; color: panel.look.c.b5 }
    Rectangle { anchors.right: parent.left; width: 26 * panel.u; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#70000000" } } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: w => w.accepted = false }

    Text { id: title; x: 36 * panel.u; y: 28 * panel.u; text: "this screen"; font { family: panel.look.font; weight: 700; pixelSize: 46 * panel.u } color: "white" }
    Pill { anchors { right: parent.right; rightMargin: 30 * panel.u; verticalCenter: title.verticalCenter } ui: panel; icon: "close"; text: "Done"; onClicked: panel.close() }
    Flickable {
        id: page
        anchors { top: title.bottom; topMargin: 14 * panel.u; left: parent.left; leftMargin: 36 * panel.u; right: parent.right; rightMargin: 36 * panel.u; bottom: parent.bottom; bottomMargin: 20 * panel.u }
        clip: true
        contentHeight: col.height + 20 * panel.u
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            width: page.width
            spacing: 8 * panel.u
            Chips { ui: panel; text: "Shows"; value: panel.role; options: panel.roles; onPick: v => panel.put("role", v) }
            Pill { ui: panel; icon: "move"; text: "Move things on this screen"; visible: ["visualiser", "results", "clock", "playing", "board"].indexOf(panel.role) >= 0; onClicked: panel.move() }

            Column {
                width: parent.width
                spacing: 8 * panel.u
                visible: panel.role === "visualiser"
                Title { ui: panel; icon: "music"; text: "Visualiser" }
                Chips {
                    ui: panel; text: "Style"; value: panel.conf.vis
                    options: [["bars", "Bars"], ["ring", "Ring round the song"], ["wave", "Waveform"], ["fountain", "Kiai fountain"], ["mania", "Mania lanes"], ["judge", "Judgements"]]
                    onPick: v => panel.put("vis", v)
                }
                Slide { ui: panel; visible: panel.conf.vis === "bars"; text: "Bars"; from: 24; to: 200; step: 8; value: panel.conf.visCount; onMoved: v => panel.put("visCount", v) }
                Slide { ui: panel; visible: panel.conf.vis === "bars"; text: "Height"; from: 0.15; to: 0.8; step: 0.05; value: panel.conf.visHeight; shown: v => Math.round(v * 100) + "%"; onMoved: v => panel.put("visHeight", v) }
                Toggle { ui: panel; visible: panel.conf.vis === "bars"; text: "Mirrored"; hint: "A second row hangs down from the middle"; on: panel.conf.visMirror; onFlip: v => panel.put("visMirror", v) }
                Chips { ui: panel; visible: panel.conf.vis === "mania"; text: "Keys"; value: panel.conf.maniaKeys; options: [[4, "4K"], [7, "7K"]]; onPick: v => panel.put("maniaKeys", v) }
                Text {
                    width: parent.width
                    visible: panel.conf.vis === "mania" || panel.conf.vis === "judge"
                    text: panel.conf.vis === "mania" ? "Notes land on the beat: an osu! song's own timing when it has one, else the beat Plectrum hears."
                        : "Every beat is judged by how loud it is: loud beats are 300s, a beat with no music under it is a miss."
                    wrapMode: Text.Wrap
                    font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: panel.look.c.dim
                }
                Chips { ui: panel; text: "Colours"; value: panel.conf.visColour; options: [["combo", "The skin's combo"], ["accent", "Accent"], ["picture", "The song's picture"]]; onPick: v => panel.put("visColour", v) }
                Chips { ui: panel; text: "Strength"; value: panel.conf.visStrength; options: [["calm", "Calm"], ["normal", "Normal"], ["wild", "Wild"]]; onPick: v => panel.put("visStrength", v) }
                Slide { ui: panel; text: "Background dim"; from: 0; to: 0.9; step: 0.05; value: panel.conf.visDim; shown: v => Math.round(v * 100) + "%"; onMoved: v => panel.put("visDim", v) }
                Slide { ui: panel; text: "Background blur"; from: 0; to: 1; step: 0.05; value: panel.conf.visBlur; shown: v => Math.round(v * 100) + "%"; onMoved: v => panel.put("visBlur", v) }
            }

            Title { ui: panel; icon: "palette"; text: "Skin on this screen"; hint: "Its background and colours here only. Windows, the pointer and the sounds keep the desktop's skin." }
            ListView {
                width: parent.width; height: Math.min(420 * panel.u, count * 58 * panel.u)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: [{ id: "", name: "Same as the desktop", combo: [] }].concat(panel.skins)
                delegate: MouseArea {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool on: (panel.conf.screenSkin || "") === modelData.id
                    width: ListView.view.width; height: 58 * panel.u
                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onEntered: panel.link.sound("hover", index % 12)
                    onClicked: { panel.put("screenSkin", modelData.id); panel.link.sound("select", 2); }
                    Rectangle { anchors { fill: parent; bottomMargin: 6 * panel.u } radius: 10 * panel.u; color: row.on ? panel.look.deepen(panel.look.c.accent, 0.34) : row.containsMouse ? panel.look.c.b3 : panel.look.c.b4 }
                    Text { x: 18 * panel.u; y: (parent.height - 6 * panel.u - height) / 2; width: parent.width - 140 * panel.u; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.name; font { family: panel.look.font; weight: 700; pixelSize: 19 * panel.u } color: "white" }
                    Row {
                        anchors { right: parent.right; rightMargin: 16 * panel.u }
                        y: (parent.height - 6 * panel.u - height) / 2
                        spacing: 3 * panel.u
                        Repeater { model: (row.modelData.combo || []).slice(0, 5); Rectangle { required property string modelData; width: 9 * panel.u; height: 22 * panel.u; radius: 4 * panel.u; color: modelData } }
                    }
                }
            }
        }
    }
}
