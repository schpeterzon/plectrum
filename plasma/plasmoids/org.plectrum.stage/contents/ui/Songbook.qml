import QtQuick
import "shared"

Item {
    id: book
    property var look
    property var link
    property real u: 1
    property bool active: false
    property var tracks: []
    property bool mpv: true
    signal touched
    signal closed

    function fill(m) { tracks = m.tracks; mpv = m.mpv; filter(); }
    function filter() {
        const q = search.text.toLowerCase().split(/\s+/).filter(Boolean), out = [];
        for (let i = 0; i < tracks.length; ++i) {
            const hay = (tracks[i][0] + " " + tracks[i][1]).toLowerCase();
            if (q.every(w => hay.includes(w)))
                out.push(i);
        }
        list.model = out;
    }
    onActiveChanged: if (active) { search.text = ""; search.forceActiveFocus(); }

    opacity: active ? 1 : 0
    visible: opacity > 0
    transform: Translate { y: (1 - book.opacity) * 70 * book.u }
    Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    TextInput {
        id: search
        width: parent.width * 0.5
        height: 62 * book.u
        font { family: book.look.sign; pixelSize: 46 * book.u }
        color: book.look.cream
        selectionColor: book.look.strings[0]
        clip: true
        onTextEdited: { book.filter(); book.touched(); book.link.sound("tick", text.length % 8); }
        Keys.onEscapePressed: book.closed()
        Keys.onReturnPressed: if (list.count) list.play(list.model[Math.max(0, list.currentIndex)])
        Keys.onDownPressed: list.incrementCurrentIndex()
        Keys.onUpPressed: list.decrementCurrentIndex()
        Text { visible: !search.text; text: "Type to find a song"; font: search.font; color: Qt.alpha(book.look.dim, 0.7) }
    }
    Text {
        anchors { right: parent.right; verticalCenter: search.verticalCenter }
        text: book.tracks.length + (book.tracks.length === 1 ? " song" : " songs")
        font { family: "Outfit"; pixelSize: 24 * book.u }
        color: book.look.dim
    }
    ListView {
        id: list
        function play(i) { book.link.send({ c: "track", i: i }); book.link.sound("launch"); book.touched(); }
        anchors { top: search.bottom; topMargin: 18 * book.u; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: 4 * book.u
        boundsBehavior: Flickable.DragAndOvershootBounds
        highlightMoveDuration: 160
        onMovementStarted: book.touched()
        onCurrentIndexChanged: if (book.active && currentIndex > 0) book.link.sound("hover", currentIndex % 10)
        delegate: Rectangle {
            id: row
            required property int index
            required property var modelData
            readonly property var t: book.tracks[modelData] || ["", "", 0]
            readonly property bool on: !!book.link.np && book.link.np.ours && book.link.np.title === t[0]
            readonly property bool hot: hov.hovered || ListView.isCurrentItem
            width: ListView.view.width
            height: 66 * book.u
            radius: height / 2
            color: on ? book.look.strings[2] : hot ? Qt.alpha(book.look.cream, 0.14) : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
            Rectangle {
                id: bullet
                x: (row.hot ? 26 : 18) * book.u; anchors.verticalCenter: parent.verticalCenter
                width: 14 * book.u; height: width; radius: width / 2
                color: row.on ? book.look.ink : book.look.strings[row.index % 6]
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
            }
            Text {
                id: title
                anchors { left: bullet.right; leftMargin: 22 * book.u; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, parent.width * 0.55)
                text: row.t[0]; elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: book.look.sign; pixelSize: 30 * book.u }
                color: row.on ? book.look.ink : book.look.cream
            }
            Text {
                anchors { left: title.right; leftMargin: 22 * book.u; right: time.left; rightMargin: 20 * book.u; baseline: title.baseline }
                text: row.t[1]; elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: "Outfit"; pixelSize: 23 * book.u }
                color: row.on ? book.look.ink : book.look.dim
            }
            Text {
                id: time
                anchors { right: parent.right; rightMargin: 28 * book.u; verticalCenter: parent.verticalCenter }
                text: row.t[2] ? Math.floor(row.t[2] / 60) + ":" + String(row.t[2] % 60).padStart(2, "0") : ""
                font { family: "Outfit"; pixelSize: 23 * book.u }
                color: row.on ? book.look.ink : book.look.dim
            }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) { book.touched(); book.link.sound("hover", row.index % 10); } }
            TapHandler { onTapped: list.play(row.modelData) }
        }
    }
    Text {
        anchors.centerIn: list
        width: parent.width * 0.6
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: list.count === 0 || (list.count === 1 && !search.text)
        text: !book.mpv ? "Install mpv to play songs from your Music folder."
            : search.text ? "No song matches “" + search.text + "”."
            : "Your Music folder is empty. Drop some songs in it, or add other folders in ~/.config/plectrum/band.conf."
        font { family: "Outfit"; pixelSize: 27 * book.u }
        color: book.look.dim
    }
}
