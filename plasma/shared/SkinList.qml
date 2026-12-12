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
    property var favourites: []
    property bool favsOnly: false
    property bool busy: false
    property string busyText: ""
    property string error: ""
    property string search: ""
    property var added: null                // a skin that just came in from a link: wear it or try it on
    property string drawer: ""              // "link" or "browse": the row under the buttons
    property bool grow: false               // as tall as all its skins (on a page that scrolls), instead of scrolling itself
    readonly property real fullHeight: list.y + list.height + 6 * u
    readonly property var found: skins.filter(s => (!favsOnly || favourites.indexOf(s.id) >= 0) && (s.name + " " + s.author).toLowerCase().includes(search.toLowerCase()))
    signal touched

    function load() { link.send({ c: "skins" }); }
    function use(id) { if (!busy) { error = ""; added = null; link.send({ c: "skin", id: id }); link.sound("select", 2); } }
    function tryOn(id) { if (!busy) { error = ""; added = null; link.send({ c: "tryon", id: id }); link.sound("select", 3); } }
    function fav(id) { const on = favourites.indexOf(id) < 0; link.send({ c: "fav", id: id, on: on }); link.sound(on ? "select" : "back"); }
    Connections {
        target: picker.link
        function onMessage(m) {
            if (m.t === "skins") picker.skins = m.list;
            else if (m.t === "mix") picker.favourites = m.favourites || [];
            else if (m.t === "skinning") {
                picker.busy = m.on; picker.busyText = m.text || "Changing skin…"; picker.error = m.error || "";
                if (m.on) picker.added = null;      // worn or tried from the notification, Autopilot or anywhere else
            }
            else if (m.t === "fetching") {
                picker.busy = m.on; picker.busyText = "Downloading the skin…"; picker.error = m.error || "";
                if (m.card) { picker.added = m.card; picker.drawer = ""; field.text = ""; }
            }
            else if (m.t === "newskin") picker.added = { id: m.id, name: m.name };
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
            model: [["plus", "File"], ["link", "Link"], ["globe", "Browse"], ["dice", "Random"], ["folder", "Folder"]]
            Rectangle {
                id: t
                required property var modelData
                required property int index
                readonly property bool open: (index === 1 && picker.drawer === "link") || (index === 2 && picker.drawer === "browse")
                width: (picker.width - 32 * picker.u) / 5; height: 52 * picker.u; radius: 10 * picker.u
                color: open ? picker.look.deepen(picker.look.c.accent, 0.34) : area.containsMouse ? picker.look.c.b2 : picker.look.c.b3
                Behavior on color { ColorAnimation { duration: 120 } }
                Accessible.name: ["Add a skin from a file", "Add a skin from a link", "Find skins on the web", "A random skin", "Open the skins folder"][index]
                Accessible.role: Accessible.Button
                Row {
                    anchors.centerIn: parent
                    spacing: 8 * picker.u
                    Glyph { anchors.verticalCenter: parent.verticalCenter; width: 18 * picker.u; name: t.modelData[0]; ink: String(picker.look.c.accent) }
                    Text { text: t.modelData[1]; font { family: picker.look.font; weight: 700; pixelSize: 18 * picker.u } color: "white" }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: picker.link.sound("hover", t.index)
                    onClicked: {
                        picker.touched();
                        if (t.index === 0) choose.open();
                        else if (t.index === 1) { picker.drawer = picker.drawer === "link" ? "" : "link"; if (picker.drawer) field.forceActiveFocus(); picker.link.sound("open"); }
                        else if (t.index === 2) { picker.drawer = picker.drawer === "browse" ? "" : "browse"; picker.link.sound("open"); }
                        else if (t.index === 3) picker.use("random");
                        else picker.link.send({ c: "skinfolder" });
                    }
                }
            }
        }
    }
    Item {          // paste a link, or where to find skins
        id: drawer
        anchors { top: tools.bottom; topMargin: picker.drawer ? 10 * picker.u : 0; left: parent.left; right: parent.right }
        height: picker.drawer === "link" ? 52 * picker.u : picker.drawer === "browse" ? browse.height : 0
        clip: true
        Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Rectangle {
            visible: picker.drawer === "link"
            width: parent.width - get.width - 10 * picker.u; height: 52 * picker.u; radius: 10 * picker.u
            color: picker.look.c.b6
            TextInput {
                id: field
                anchors { fill: parent; leftMargin: 18 * picker.u; rightMargin: 18 * picker.u }
                verticalAlignment: TextInput.AlignVCenter
                font { family: picker.look.font; weight: 600; pixelSize: 19 * picker.u }
                color: "white"; selectionColor: picker.look.c.accent; clip: true
                onAccepted: get.clicked()
                onTextEdited: picker.touched()
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "paste a link to an .osk file"; font: parent.font; color: "#80ffffff" }
            }
        }
        Pill {
            id: get
            visible: picker.drawer === "link"
            anchors.right: parent.right
            ui: picker; icon: "download"; text: "Install"; strong: true
            height: 52 * picker.u
            enabled: /^https?:\/\/\S+$/i.test(field.text.trim()) && !picker.busy
            onClicked: { picker.error = ""; picker.added = null; picker.link.send({ c: "fetch", url: field.text.trim() }); }
        }
        Column {
            id: browse
            visible: picker.drawer === "browse"
            width: parent.width
            spacing: 8 * picker.u
            Row {
                spacing: 8 * picker.u
                Pill { ui: picker; icon: "globe"; text: "osu! skinning forum"; onClicked: picker.link.send({ c: "browse", where: "forum" }) }
                Pill { ui: picker; icon: "globe"; text: "osu! wiki: skins"; tone: 1; onClicked: picker.link.send({ c: "browse", where: "wiki" }) }
            }
            Text {
                width: parent.width
                text: "Download an .osk there and it shows up here by itself. From osu!lazer: Settings → Skin → Export, and the skin lands here too."
                wrapMode: Text.Wrap
                font { family: picker.look.font; weight: 600; pixelSize: 17 * picker.u }
                color: picker.look.c.dim
            }
        }
    }
    Item {
        id: find
        visible: picker.skins.length > 8 || picker.favourites.length > 0
        anchors { top: drawer.bottom; topMargin: 10 * picker.u; left: parent.left; right: parent.right }
        height: visible ? 50 * picker.u : 0
        Rectangle {
            anchors { left: parent.left; right: favs.left; rightMargin: 8 * picker.u }
            height: parent.height; radius: 10 * picker.u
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
        Rectangle {
            id: favs
            anchors.right: parent.right
            width: 64 * picker.u; height: parent.height; radius: 10 * picker.u
            color: picker.favsOnly ? picker.look.deepen(picker.look.c.accent, 0.34) : favArea.containsMouse ? picker.look.c.b2 : picker.look.c.b3
            Accessible.name: "Only my favourite skins"
            Accessible.role: Accessible.CheckBox
            Accessible.checked: picker.favsOnly
            Glyph { anchors.centerIn: parent; width: 22 * picker.u; name: "heart"; ink: picker.favsOnly ? "#ff6b9a" : "#ffffff"; opacity: picker.favsOnly ? 1 : 0.65 }
            MouseArea { id: favArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: picker.link.sound("hover", 4); onClicked: { picker.favsOnly = !picker.favsOnly; picker.link.sound("select"); picker.touched(); } }
        }
    }
    Item {
        id: trouble
        anchors { top: find.bottom; topMargin: 8 * picker.u; left: parent.left; right: parent.right }
        height: picker.busy || picker.error ? words.implicitHeight + 4 * picker.u : picker.added ? 52 * picker.u : 0
        Text {
            id: words
            visible: picker.busy || picker.error !== ""
            width: parent.width
            text: picker.busy ? picker.busyText : picker.error
            wrapMode: Text.Wrap; textFormat: Text.PlainText
            font { family: picker.look.font; weight: 600; pixelSize: 20 * picker.u }
            color: picker.busy ? picker.look.c.dim : "#ff8095"
        }
        Row {           // a skin just came in
            visible: !picker.busy && !picker.error && !!picker.added
            spacing: 8 * picker.u
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, picker.width - 290 * picker.u)
                text: picker.added ? "New: " + picker.added.name : ""
                elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: picker.look.font; weight: 700; pixelSize: 20 * picker.u }
                color: "white"
            }
            Pill { ui: picker; text: "Wear it"; strong: true; onClicked: picker.use(picker.added.id) }
            Pill { ui: picker; icon: "hourglass"; text: "Try"; tone: 2; onClicked: picker.tryOn(picker.added.id) }
        }
    }
    ListView {
        id: list
        anchors { top: trouble.bottom; topMargin: 6 * picker.u; left: parent.left; right: parent.right }
        height: picker.grow ? contentHeight + (empty.visible ? empty.height + 10 * picker.u : 0) : parent.height - y
        interactive: !picker.grow
        clip: !picker.grow
        spacing: 7 * picker.u
        model: picker.found
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: picker.touched()
        delegate: Rectangle {
            id: item
            required property var modelData
            required property int index
            readonly property bool on: (picker.look.skin ? picker.look.skin.id : "default") === modelData.id
            readonly property bool loved: picker.favourites.indexOf(modelData.id) >= 0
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
                x: 80 * picker.u; width: parent.width - x - 160 * picker.u
                anchors.verticalCenter: parent.verticalCenter
                Text { width: parent.width; text: item.modelData.name; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: picker.look.font; weight: 700; pixelSize: 21 * picker.u } color: "white" }
                Text { width: parent.width; visible: text !== ""; text: item.modelData.author; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: picker.look.font; weight: 600; pixelSize: 17 * picker.u } color: "#b0ffffff" }
            }
            MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: picker.link.sound("hover", item.index % 12); onClicked: { picker.touched(); picker.use(item.modelData.id); } }
            Row {
                anchors { right: heart.left; rightMargin: 10 * picker.u; verticalCenter: parent.verticalCenter }
                spacing: 3 * picker.u
                visible: !mouse.containsMouse && !tryArea.containsMouse && !heartArea.containsMouse || item.on
                Repeater { model: item.modelData.combo.slice(0, 5); Rectangle { required property string modelData; width: 10 * picker.u; height: 24 * picker.u; radius: 4 * picker.u; color: modelData; border { width: 1; color: "#30ffffff" } } }
            }
            Rectangle {         // try it on for half a minute
                anchors { right: heart.left; rightMargin: 8 * picker.u; verticalCenter: parent.verticalCenter }
                visible: (mouse.containsMouse || tryArea.containsMouse || heartArea.containsMouse) && !item.on
                width: tryWords.implicitWidth + 26 * picker.u; height: 36 * picker.u; radius: height / 2
                color: tryArea.containsMouse ? picker.look.c.accent : picker.look.c.b2
                Text { id: tryWords; anchors.centerIn: parent; text: "try on"; font { family: picker.look.font; weight: 700; pixelSize: 17 * picker.u } color: tryArea.containsMouse ? "#1a1420" : "white" }
                MouseArea { id: tryArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { picker.touched(); picker.tryOn(item.modelData.id); } }
            }
            Item {
                id: heart
                anchors { right: parent.right; rightMargin: 8 * picker.u; verticalCenter: parent.verticalCenter }
                width: 40 * picker.u; height: width
                Accessible.name: item.loved ? "Remove from favourites" : "Add to favourites"
                Accessible.role: Accessible.Button
                Glyph {
                    anchors.centerIn: parent; width: 20 * picker.u
                    name: "heart"; ink: item.loved ? "#ff6b9a" : "#ffffff"; opacity: item.loved ? 1 : heartArea.containsMouse ? 0.75 : 0.3
                    scale: heartArea.pressed ? 0.8 : heartArea.containsMouse ? 1.2 : 1
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                }
                MouseArea { id: heartArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { picker.touched(); picker.fav(item.modelData.id); } }
            }
        }
        Text {
            id: empty
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            visible: picker.skins.length < 2 || (picker.favsOnly && picker.found.length === 0)
            height: 170 * picker.u
            text: picker.favsOnly && picker.skins.length > 1 ? "No favourites yet. Press the heart next to a skin to keep it here."
                : "No osu! skins yet. Add one from a file or a link, or drop an .osk on the desktop. If osu! is installed here, its skins show up by themselves."
            wrapMode: Text.Wrap
            font { family: picker.look.font; weight: 600; pixelSize: 20 * picker.u }
            color: picker.look.c.dim
        }
    }
}
