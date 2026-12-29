import QtQuick
import org.kde.kirigami as Kirigami
import "shared"

// The search bar that drops in at the top of the screen, and its results as small plates.
Item {
    id: page
    property var look
    property var link
    property var finder
    property bool shown: false
    readonly property alias input: search
    readonly property real g: Kirigami.Units.gridUnit
    property bool leaving: false
    property bool eager: false              // Enter was pressed before the answer was there
    property bool chose: false              // you moved to a row yourself: it stays chosen when more results come in
    property string note: ""                // what just happened, in place of the hint, before it closes
    property real enter: 0
    signal closed
    signal lit                              // a result was taken: its plate flashes

    onShownChanged: if (shown) { search.text = ""; list.lastMouse = Qt.point(-1, -1); eager = false; arrive(); link.sound("open"); }
    function arrive() {
        closing.stop();
        leaving = false;
        note = ""; read.stop();
        search.forceActiveFocus();
        opening.restart();
    }
    // out the way it came; what comes after (opening the result) waits for that
    function leave(after) {
        if (leaving) return;
        leaving = true;
        opening.stop();
        closing.after = after || null;
        closing.time = after ? 110 : 160;
        closing.restart();
    }
    NumberAnimation { id: opening; target: page; property: "enter"; to: 1; duration: 420; easing.type: Easing.OutExpo }
    SequentialAnimation {
        id: closing
        property var after: null
        property int time: 160
        NumberAnimation { target: page; property: "enter"; to: 0; duration: closing.time; easing.type: Easing.InCubic }
        ScriptAction { script: { const next = closing.after; closing.after = null; page.closed(); page.leaving = false; if (next) next(); } }
    }

    Answers {
        id: answers
        live: page.finder.count > 0 ? page.finder.modelForRow(0) : null
        busy: page.finder.querying
        onSettled: {
            if (!page.chose || list.currentIndex < 0) list.currentIndex = 0;
            if (page.eager) { page.eager = false; list.count ? page.launch(0) : page.link.sound("error"); }
        }
    }

    function back() {
        if (leaving) return;
        link.sound("back");
        if (search.text !== "") search.text = "";
        else leave();
    }
    function launch(i) {
        if (leaving || note !== "" || search.text.trim() === "") return;
        if (!answers.fresh) { eager = true; return; }
        const at = answers.place(i), model = answers.live;
        if (at < 0 || !model) return;
        const copy = answers.found.objectAt(at).copy;
        lit();
        if (copy) {
            model.trigger(at, copy.actionId, copy.actionArgument);
            link.sound("restore");
            note = "“" + answers.rows.get(i).title + "” is copied";
            read.restart();
            return;
        }
        link.sound("launch");
        leave(() => model.trigger(at, "", null));
    }
    Timer { id: read; interval: 750; onTriggered: page.leave() }
    function step(d) {
        const n = Math.max(0, Math.min(list.count - 1, list.currentIndex + d));
        if (n !== list.currentIndex) { chose = true; list.currentIndex = n; link.sound("hover", n % 8); }
    }

    MouseArea { anchors.fill: parent; onClicked: page.leave() }
    Rectangle { anchors.fill: parent; color: "#0d0a14"; opacity: 0.35 * page.enter }

    Item {
        id: column
        width: Math.min(page.width - page.g * 4, page.g * 42)
        x: (page.width - width) / 2
        y: page.g * 5 + (1 - page.enter) * -page.g * 3
        height: box.height + list.height + hint.height + page.g * 1.2
        opacity: page.enter
        MouseArea { anchors.fill: parent }      // clicks here do not close it

        // ---------------------------------------------------- the search box
        Item {
            id: box
            width: parent.width; height: page.g * 3.6
            Slant { anchors.fill: parent; radius: page.g * 0.7; color: page.look.c.b6; opacity: 0.97; border { width: 2; color: search.activeFocus ? page.look.c.accent : page.look.c.b3 } }
            Glyph { x: page.g * 1.3; anchors.verticalCenter: parent.verticalCenter; width: page.g * 1.35; name: "search"; ink: String(page.look.c.accent) }
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: page.g * 3.5; rightMargin: page.g * 1.5 }
                verticalAlignment: TextInput.AlignVCenter
                font { family: page.look.font; weight: 600; pixelSize: page.g * 1.55 }
                color: "white"
                selectionColor: page.look.c.accent
                clip: true
                focus: true
                readOnly: page.leaving
                property int was: 0
                onTextChanged: { page.eager = page.chose = false; page.finder.query = text; answers.query = text; }
                onTextEdited: { page.link.sound(text.length < was ? "erase" : "tick", Math.floor(Math.random() * 4)); was = text.length; }
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) page.step(1);
                    else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) page.step(-1);
                    else if (e.key === Qt.Key_PageDown) page.step(5);
                    else if (e.key === Qt.Key_PageUp) page.step(-5);
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) page.launch(list.currentIndex);
                    else if (e.key === Qt.Key_Escape) page.back();
                    else return;
                    e.accepted = true;
                }
                Text {
                    visible: !search.text && !search.preeditText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "search apps, files, settings…"
                    font: search.font
                    color: "#70ffffff"
                }
            }
        }

        // ---------------------------------------------------- the results
        ListView {
            id: list
            property point lastMouse: Qt.point(-1, -1)
            readonly property real row: page.g * 3
            anchors { top: box.bottom; topMargin: page.g * 0.6 }
            width: parent.width
            height: Math.min(count, 7) * (row + spacing)
            spacing: page.g * 0.3
            model: answers.rows
            clip: true
            interactive: count > 7
            Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
            // one light that slides from row to row, under the plates in between
            highlightFollowsCurrentItem: true
            highlightMoveDuration: 170
            highlightMoveVelocity: -1
            highlightResizeDuration: 0
            highlight: Slant {
                readonly property color own: page.look.combo(Math.max(0, list.currentIndex))
                visible: list.count > 0
                radius: page.g * 0.45
                lean: 0.12
                color: page.look.deepen(own, 0.3)
                border { width: 2; color: own }
                Behavior on color { ColorAnimation { duration: 170 } }
                Rectangle { id: spark; anchors.fill: parent; radius: parent.radius; color: "white"; opacity: 0 }
                NumberAnimation { id: glint; target: spark; property: "opacity"; from: 0.6; to: 0; duration: 240 }
                Connections { target: page; function onLit() { glint.restart(); } }
            }
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200; easing.type: Easing.OutQuad } NumberAnimation { property: "x"; from: page.g * 1.6; to: 0; duration: 320; easing.type: Easing.OutExpo } }
            move: Transition { NumberAnimation { properties: "y"; duration: 260; easing.type: Easing.OutExpo } NumberAnimation { property: "opacity"; to: 1; duration: 120 } }
            displaced: Transition { NumberAnimation { properties: "y"; duration: 260; easing.type: Easing.OutExpo } NumberAnimation { property: "x"; to: 0; duration: 200 } NumberAnimation { property: "opacity"; to: 1; duration: 120 } }
            delegate: MouseArea {
                id: line
                required property int index
                required property string key
                required property string title
                required property string sub
                required property string kind
                required property bool copies
                readonly property bool current: ListView.isCurrentItem
                width: list.width; height: list.row
                hoverEnabled: true
                // only a real mouse move counts, not a row that slides under a resting pointer
                onPositionChanged: m => {
                    const p = mapToItem(page, m.x, m.y), first = list.lastMouse.x < 0;
                    if (!first && Math.abs(p.x - list.lastMouse.x) + Math.abs(p.y - list.lastMouse.y) < 3) return;
                    list.lastMouse = p;
                    if (!first && list.currentIndex !== index) { page.chose = true; list.currentIndex = index; page.link.sound("rowhover", index % 12); }
                }
                onClicked: { list.currentIndex = index; page.launch(index); }
                Slant {
                    anchors { fill: parent; leftMargin: line.current ? 0 : page.g * 0.8 }
                    radius: page.g * 0.45
                    lean: 0.12
                    color: page.look.c.b5
                    opacity: line.current ? 0 : 0.96
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on anchors.leftMargin { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
                }
                Slant {     // its colour, at the edge
                    x: line.current ? 0 : page.g * 0.8
                    width: page.g * 0.35; height: parent.height
                    radius: page.g * 0.45
                    lean: 0.12
                    color: page.look.combo(line.index)
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
                }
                Kirigami.Icon {
                    id: pic
                    x: page.g * (line.current ? 1.1 : 1.8)
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.g * 1.9; height: width
                    source: answers.icons[line.key] || ""
                    animated: false
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
                }
                Column {
                    anchors { left: pic.right; leftMargin: page.g * 0.8; right: sort.left; rightMargin: page.g * 0.8; verticalCenter: parent.verticalCenter }
                    Text { width: parent.width; text: line.title; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: page.look.font; weight: 700; pixelSize: page.g * 1.05 } color: "white" }
                    Text { width: parent.width; visible: text !== ""; text: line.sub; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: page.look.font; weight: 600; pixelSize: page.g * 0.75 } color: line.current ? "#e0ffffff" : page.look.c.dim }
                }
                Text {      // what kind of thing it is
                    id: sort
                    anchors { right: parent.right; rightMargin: page.g * 1.2; verticalCenter: parent.verticalCenter }
                    text: line.kind.toLowerCase(); textFormat: Text.PlainText
                    font { family: page.look.font; weight: 600; pixelSize: page.g * 0.75 }
                    color: line.current ? "#c0ffffff" : page.look.c.dim
                    opacity: line.current ? 1 : 0.7
                }
            }
        }
        Rectangle {                          // a soft pill so the hint reads over any wallpaper
            anchors { fill: hint; leftMargin: -page.g * 0.8; rightMargin: -page.g * 0.8; topMargin: -page.g * 0.25; bottomMargin: -page.g * 0.25 }
            radius: height / 2
            color: "#b30d0a14"
        }
        Text {
            id: hint
            anchors { top: list.bottom; topMargin: page.g * 0.75; horizontalCenter: parent.horizontalCenter }
            text: page.note !== "" ? page.note : search.text === "" ? "type a name, a file, a setting, or a sum like = 12*7" : list.count === 0 && answers.fresh ? "Nothing for “" + search.text + "”." : (list.currentItem && list.currentItem.copies ? "Enter to copy" : "Enter to open") + "   ·   ↑↓ to choose   ·   Esc to close"
            textFormat: Text.PlainText
            font { family: page.look.font; weight: 600; pixelSize: page.g * 0.8 }
            color: "#e6ffffff"
        }
    }
}
