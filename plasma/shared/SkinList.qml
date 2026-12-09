import QtQuick
import QtQuick.Dialogs
import QtCore

// Pick an osu! skin. Used by the desktop's settings panel and by KDE's own settings window.
Item {
    id: picker
    property var look
    property var link
    property real u: 1
    property var skins: []
    property bool busy: false
    property string error: ""
    property string search: ""
    readonly property var found: skins.filter(s => (s.name + " " + s.author).toLowerCase().includes(search.toLowerCase()))
    signal touched

    function load() { link.send({ c: "skins" }); }
    function use(id) { if (!busy) { error = ""; link.send({ c: "skin", id: id }); link.sound("select", 2); } }
    Connections {
        target: picker.link
        function onMessage(m) {
            if (m.t === "skins") picker.skins = m.list;
            else if (m.t === "skinning") { picker.busy = m.on; picker.error = m.error || ""; }
        }
        function onOnlineChanged() { if (picker.link.online) picker.load(); }
    }
    FileDialog {
        id: choose
        title: "Choose an osu! skin"
        nameFilters: ["osu! skins (*.osk *.zip)"]
        currentFolder: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        onAccepted: picker.use(decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
    }
    Row {
        id: tools
        spacing: 8 * picker.u
        Repeater {
            model: [["plus", "Add a skin"], ["dice", "Random"], ["folder", "Folder"]]
            Rectangle {
                id: t
                required property var modelData
                required property int index
                width: (picker.width - 16 * picker.u) / 3; height: 52 * picker.u; radius: 10 * picker.u
                color: area.containsMouse ? picker.look.c.b2 : picker.look.c.b3
                Behavior on color { ColorAnimation { duration: 120 } }
                Row {
                    anchors.centerIn: parent
                    spacing: 10 * picker.u
                    Glyph { anchors.verticalCenter: parent.verticalCenter; width: 21 * picker.u; name: t.modelData[0]; ink: String(picker.look.c.accent) }
                    Text { text: t.modelData[1]; font { family: picker.look.font; weight: 700; pixelSize: 20 * picker.u } color: "white" }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: picker.link.sound("hover", t.index)
                    onClicked: { picker.touched(); t.index === 0 ? choose.open() : t.index === 1 ? picker.use("random") : picker.link.send({ c: "skinfolder" }); }
                }
            }
        }
    }
    Rectangle {
        id: find
        visible: picker.skins.length > 8
        anchors { top: tools.bottom; topMargin: 10 * picker.u; left: parent.left; right: parent.right }
        height: visible ? 50 * picker.u : 0; radius: 10 * picker.u
        color: picker.look.c.b6
        TextInput {
            anchors { fill: parent; leftMargin: 18 * picker.u; rightMargin: 18 * picker.u }
            verticalAlignment: TextInput.AlignVCenter
            font { family: picker.look.font; weight: 600; pixelSize: 21 * picker.u }
            color: "white"; selectionColor: picker.look.c.accent; clip: true
            onTextEdited: { picker.search = text; picker.touched(); }
            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "search " + picker.skins.length + " skins"; font: parent.font; color: "#80ffffff" }
        }
    }
    Text {
        id: trouble
        anchors { top: find.bottom; topMargin: 8 * picker.u; left: parent.left; right: parent.right }
        text: picker.busy ? "Changing skin…" : picker.error
        height: text ? implicitHeight + 4 * picker.u : 0
        wrapMode: Text.Wrap; textFormat: Text.PlainText
        font { family: picker.look.font; weight: 600; pixelSize: 20 * picker.u }
        color: picker.busy ? picker.look.c.dim : "#ff8095"
    }
    ListView {
        id: list
        anchors { top: trouble.bottom; topMargin: 6 * picker.u; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: 7 * picker.u
        model: picker.found
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: picker.touched()
        delegate: Rectangle {
            id: item
            required property var modelData
            required property int index
            readonly property bool on: (picker.look.skin ? picker.look.skin.id : "default") === modelData.id
            width: list.width; height: 74 * picker.u; radius: 12 * picker.u
            color: on ? picker.look.deepen(picker.look.c.accent, 0.34) : mouse.containsMouse ? picker.look.c.b3 : picker.look.c.b4
            Behavior on color { ColorAnimation { duration: 140 } }
            Image {
                id: thumb
                x: 10 * picker.u; anchors.verticalCenter: parent.verticalCenter
                width: 56 * picker.u; height: width
                source: item.modelData.thumb
                mipmap: true; asynchronous: true
                scale: mouse.containsMouse ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutElastic } }
                Rectangle { visible: !item.modelData.thumb; anchors.fill: parent; anchors.margins: 3 * picker.u; radius: width / 2; color: item.modelData.combo[0]; border { width: 5 * picker.u; color: "white" } }
            }
            Column {
                x: 80 * picker.u; width: parent.width - x - 96 * picker.u
                anchors.verticalCenter: parent.verticalCenter
                Text { width: parent.width; text: item.modelData.name; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: picker.look.font; weight: 700; pixelSize: 21 * picker.u } color: "white" }
                Text { width: parent.width; visible: text !== ""; text: item.modelData.author; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: picker.look.font; weight: 600; pixelSize: 17 * picker.u } color: "#b0ffffff" }
            }
            Row {
                anchors { right: parent.right; rightMargin: 16 * picker.u; verticalCenter: parent.verticalCenter }
                spacing: 3 * picker.u
                Repeater { model: item.modelData.combo.slice(0, 5); Rectangle { required property string modelData; width: 10 * picker.u; height: 24 * picker.u; radius: 4 * picker.u; color: modelData; border { width: 1; color: "#30ffffff" } } }
            }
            MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: picker.link.sound("hover", item.index % 12); onClicked: { picker.touched(); picker.use(item.modelData.id); } }
        }
        Text {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            visible: picker.skins.length < 2
            height: 170 * picker.u
            text: "No osu! skins yet. Press “Add a skin” and pick an .osk file, or drop one on the desktop. If osu! is installed here, its skins show up by themselves."
            wrapMode: Text.Wrap
            font { family: picker.look.font; weight: 600; pixelSize: 20 * picker.u }
            color: picker.look.c.dim
        }
    }
}
