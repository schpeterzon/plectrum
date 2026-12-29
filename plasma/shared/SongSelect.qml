import QtQuick
import org.kde.kirigami as Kirigami

/*
 * osu!'s song select, for anything: details on the left, a carousel of slanted panels on the right, buttons below.
 * Whoever uses it says what a row is (describe) and what happens (launch, sub).
 */
Item {
    id: page

    property var look
    property var link
    property var model
    property bool shown: false
    property bool choosing: true                // false: clicking a row plays it and stays (songs)
    property bool closable: true                // false: it stays (the song select on a second screen), no back button
    property string hint: ""
    property string note: ""                    // "214 apps"
    property string empty: ""
    property var describe: (m, i) => ({})       // { title, sub, icon, art, wide, tag, facts: [[name, value]], on }
    property var subsOf: (m, i) => []           // [{ text }]
    property alias text: search.text
    readonly property alias input: search
    readonly property alias list: carousel
    readonly property real u: Math.max(0.45, Math.min(width / 1920, height / 1080))
    readonly property real k: height / 768      // one osu! pixel
    property int sub: -1                        // chosen action of the current row
    property alias extras: extraRow.data
    signal launched(int row, int sub)
    signal closed
    signal typed
    signal keyed(var event)
    signal randomised

    onShownChanged: if (shown) Qt.callLater(() => { if (carousel.currentIndex <= 0) carousel.positionViewAtBeginning(); })
    function reset() { sub = -1; carousel.currentIndex = 0; carousel.positionViewAtBeginning(); carousel.lastMouse = Qt.point(-1, -1); carousel.hot = -1; }
    // another list came in: its rows pour in from the right, one after the other
    function pour() { pouring.restart(); }
    NumberAnimation { id: pouring; target: carousel; property: "flow"; from: 0; to: 1; duration: 520; easing.type: Easing.OutCubic }
    function step(d) {
        const it = carousel.currentItem, subs = it ? it.subs.length : 0;
        carousel.hot = -1;
        if (Math.abs(d) === 1 && subs && sub + d >= -1 && sub + d < subs && !(d < 0 && sub < 0)) { sub += d; link.sound("hover", sub + 2); return; }
        const n = Math.max(0, Math.min(carousel.count - 1, carousel.currentIndex + d));
        if (n !== carousel.currentIndex) { sub = -1; carousel.currentIndex = n; }
    }
    function random() {
        if (carousel.count < 2) return;
        let n;
        do n = Math.floor(Math.random() * carousel.count); while (n === carousel.currentIndex);
        sub = -1; carousel.hot = -1; carousel.currentIndex = n;
        link.sound("select", 3);
        randomised();
    }

    // ---------------------------------------------------------------- details
    readonly property var info: { const it = carousel.hot >= 0 && carousel.itemAtIndex(carousel.hot) || carousel.currentItem; return it ? it.info : null; }
    readonly property int infoRow: carousel.hot >= 0 ? carousel.hot : carousel.currentIndex
    onInfoRowChanged: if (shown) swap.restart()
    ParallelAnimation {         // another row's details come in
        id: swap
        NumberAnimation { target: words; property: "shift"; from: -26 * page.u; to: 0; duration: 340; easing.type: Easing.OutCubic }
        NumberAnimation { target: words; property: "opacity"; from: 0.25; to: 1; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { targets: [big, picture]; property: "scale"; from: 0.82; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
        NumberAnimation { target: picture; property: "rotation"; from: -6; to: 0; duration: 420; easing.type: Easing.OutBack }
    }
    Item {
        x: -90 * page.u; y: 40 * page.u
        width: 930 * page.u; height: 292 * page.u
        opacity: page.info ? 1 : 0
        transform: Translate { x: page.shown ? 0 : -960 * page.u; Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutExpo } } }
        Slant {
            anchors.fill: parent
            radius: 20 * page.u
            clip: false
            border.width: 0
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.1; color: page.look.deepen(page.look.combo(page.infoRow), 0.17) }
                GradientStop { position: 1; color: page.look.deepen(page.look.combo(page.infoRow), 0.34) }
            }
        }
        Kirigami.Icon {
            id: big
            anchors { right: parent.right; rightMargin: 90 * page.u; verticalCenter: parent.verticalCenter }
            width: 170 * page.u; height: width
            source: page.info && page.info.icon || ""
            visible: source !== ""
            animated: false
        }
        Image {
            id: picture
            anchors { right: parent.right; rightMargin: 84 * page.u; verticalCenter: parent.verticalCenter }
            width: (page.info && page.info.wide ? 320 : 200) * page.u; height: (page.info && page.info.wide ? 180 : 200) * page.u
            source: page.info && page.info.art || ""
            sourceSize: Qt.size(640, 400)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Column {
            id: words
            property real shift: 0
            x: 168 * page.u + shift
            width: 480 * page.u
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * page.u
            Rectangle {
                visible: tag.text !== ""
                width: tag.width + 34 * page.u; height: 34 * page.u; radius: height / 2
                color: "#b3ff66"
                Text { id: tag; anchors.centerIn: parent; text: (page.info && page.info.tag || "").toUpperCase(); textFormat: Text.PlainText; font { family: page.look.font; weight: 700; pixelSize: 19 * page.u } color: "#26301a" }
            }
            Text {
                width: parent.width
                text: page.info ? page.info.title : ""
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: page.look.font; weight: 700; pixelSize: (text.length > 22 ? 42 : 56) * page.u }
                lineHeight: 0.92
                color: "white"
            }
            Text {
                width: parent.width
                text: page.info && page.info.sub !== page.info.title ? page.info.sub : ""
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: page.look.font; weight: 600; pixelSize: 24 * page.u }
                color: "#dcffffff"
            }
        }
    }
    Item {
        id: facts
        readonly property var rows: page.info && page.info.facts || []
        x: -90 * page.u; y: 352 * page.u
        width: 868 * page.u; height: (36 + rows.length * 42) * page.u
        visible: rows.length > 0
        transform: Translate { x: page.shown ? 0 : -960 * page.u; Behavior on x { NumberAnimation { duration: 620; easing.type: Easing.OutExpo } } }
        Slant { anchors.fill: parent; radius: 20 * page.u; color: page.look.c.b5 }
        Column {
            x: 150 * page.u; y: 18 * page.u
            Repeater {
                model: facts.rows
                Row {
                    id: fact
                    required property var modelData
                    required property int index
                    readonly property bool bar: modelData.length > 2      // [name, value, 0..1]: a bar, like osu!'s difficulty stats
                    height: 42 * page.u
                    spacing: 0
                    Text { width: 200 * page.u; anchors.verticalCenter: parent.verticalCenter; text: fact.modelData[0]; textFormat: Text.PlainText; font { family: page.look.font; weight: 600; pixelSize: 23 * page.u } color: page.look.c.dim }
                    Item {
                        visible: fact.bar
                        width: 300 * page.u; height: parent.height
                        Rectangle { id: track; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24 * page.u; height: 8 * page.u; radius: height / 2; color: "#2effffff" }
                        Rectangle {
                            id: fill
                            property real to: fact.bar ? Math.max(0, Math.min(1, fact.modelData[2])) : 0
                            property real at: 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(height, track.width * at); height: track.height; radius: height / 2
                            color: page.look.combo(fact.index)
                            // filled from the left each time another song's numbers come in
                            onToChanged: { at = 0; grow.restart(); }
                            Component.onCompleted: grow.restart()
                            NumberAnimation on at { id: grow; running: false; to: fill.to; duration: 700; easing.type: Easing.OutExpo }
                        }
                    }
                    Text { width: (fact.bar ? 120 : 420) * page.u; anchors.verticalCenter: parent.verticalCenter; text: fact.modelData[1]; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: page.look.font; weight: 700; pixelSize: 23 * page.u } color: "white" }
                }
            }
        }
    }

    // ---------------------------------------------------------------- the carousel
    ListView {
        id: carousel
        property int hot: -1
        property real flow: 1
        property point lastMouse: Qt.point(-1, -1)
        x: page.width * 0.44
        width: page.width - x
        height: page.height
        // room above and below the rows; a header and footer, because some Qt versions scroll past plain margins
        header: Item { width: 1; height: 190 * page.u }
        footer: Item { width: 1; height: 150 * page.u }
        model: page.model
        spacing: 9 * page.u
        boundsBehavior: Flickable.DragAndOvershootBounds
        highlightMoveDuration: 220
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: height * 0.30
        preferredHighlightEnd: height * 0.62
        cacheBuffer: 200
        transform: Translate { x: page.shown ? 0 : page.width * 0.6; Behavior on x { NumberAnimation { duration: 560; easing.type: Easing.OutExpo } } }
        onCurrentIndexChanged: if (page.shown && currentIndex >= 0) page.link.sound("hover", currentIndex % 12)
        // the rows arrive after the page opens; keep the first one where it belongs
        onCountChanged: if (currentIndex <= 0) Qt.callLater(() => carousel.positionViewAtBeginning())
        delegate: Item {
            id: row
            required property int index
            required property var model
            readonly property bool current: ListView.isCurrentItem
            readonly property var info: page.describe(model, index)
            readonly property var subs: current ? page.subsOf(model, index) : []
            readonly property bool hot: carousel.hot === index
            readonly property real bow: { const d = (y - carousel.contentY + 48 * page.u) / page.height - 0.5; return d * d * 4; }
            readonly property color own: page.look.combo(index)
            readonly property real late: carousel.flow >= 1 ? 0 : 1 - Math.max(0, Math.min(1, carousel.flow * 1.9 - (y - carousel.contentY) / page.height * 0.9))
            transform: Translate { x: row.late * row.late * 420 * page.u }
            opacity: 1 - row.late
            width: carousel.width
            height: (96 + subs.length * 69) * page.u
            Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }

            Plate {
                host: page; line: row
                title: row.info.title || ""
                under: row.info.sub || ""
                icon: row.info.icon
                thumb: row.info.thumb || ""
                chosen: (row.current && page.sub < 0) || !!row.info.on
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                // only a real mouse move counts; the list scrolling under a resting pointer does not
                onPositionChanged: m => {
                    const p = mapToItem(page, m.x, m.y), first = carousel.lastMouse.x < 0;
                    if (!first && Math.abs(p.x - carousel.lastMouse.x) + Math.abs(p.y - carousel.lastMouse.y) < 3)
                        return;
                    carousel.lastMouse = p;
                    if (!first && carousel.hot !== row.index) { carousel.hot = row.index; page.link.sound("rowhover", row.index % 12); }
                }
                onExited: if (carousel.hot === row.index) carousel.hot = -1
                onClicked: m => {
                    page.sub = -1;
                    carousel.currentIndex = row.index;
                    if (m.button === Qt.LeftButton) page.launched(row.index, -1);
                    else page.link.sound("open");
                }
            }
            Repeater {
                model: row.subs
                Plate {
                    host: page; line: row
                    required property int index
                    required property var modelData
                    small: true
                    y: (105 + index * 69) * page.u
                    title: modelData.text
                    chosen: page.sub === index
                    onEntered: page.link.sound("rowhover", index + 3)
                    onClicked: page.launched(row.index, index)
                }
            }
        }
    }
    // ---------------------------------------------------------------- the scroll bar, at the right edge as in osu!
    Item {
        id: bar
        readonly property real ratio: Math.min(1, carousel.visibleArea.heightRatio)
        readonly property real room: track.height - thumb.height
        readonly property bool busy: grab.pressed || grab.containsMouse || carousel.moving
        x: page.width - width; y: 186 * page.u
        width: 30 * page.u; height: page.height - y - 92 * page.u
        visible: carousel.count > 0 && ratio < 0.999
        opacity: page.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        transform: Translate { x: page.shown ? 0 : 60 * page.u; Behavior on x { NumberAnimation { duration: 560; easing.type: Easing.OutExpo } } }
        // where the list is, from 0 (top) to 1 (bottom); and the other way, for a drag or a click
        function at() { return Math.max(0, Math.min(1, carousel.visibleArea.yPosition / Math.max(0.001, 1 - carousel.visibleArea.heightRatio))); }
        function go(f) {
            carousel.cancelFlick();
            carousel.contentY = carousel.originY + Math.max(0, Math.min(1, f)) * Math.max(0, carousel.contentHeight - carousel.height);
        }
        Rectangle {
            id: track
            anchors { right: parent.right; rightMargin: 10 * page.u; top: parent.top; bottom: parent.bottom }
            width: (bar.busy ? 12 : 8) * page.u; radius: width / 2
            color: bar.busy ? "#66000000" : "#4d000000"
            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
            Rectangle {
                id: thumb
                width: parent.width; radius: width / 2
                height: Math.max(56 * page.u, track.height * bar.ratio)
                y: bar.room * bar.at()
                color: grab.pressed ? page.look.c.accent : "white"
                border { width: Math.max(1, page.u); color: "#40000000" }     // keeps it apart from a light row behind it
                opacity: bar.busy ? 1 : 0.75
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }
        }
        MouseArea {
            id: grab
            property real hold: -1      // where on the thumb it was taken; -1 for a click on the track
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onPressed: m => {
                const t = m.y - track.y - thumb.y;
                hold = t >= 0 && t <= thumb.height ? t : thumb.height / 2;
                if (bar.room > 0) bar.go((m.y - track.y - hold) / bar.room);
                carousel.hot = -1;
                page.link.sound("hover", 2);
            }
            onPositionChanged: m => { if (pressed && bar.room > 0) bar.go((m.y - track.y - hold) / bar.room); }
            onReleased: hold = -1
            onWheel: w => { carousel.flick(0, w.angleDelta.y * 8); }
        }
    }
    Text {
        x: page.width * 0.56; width: page.width * 0.38
        anchors.verticalCenter: parent.verticalCenter
        visible: carousel.count === 0 && page.empty !== ""
        text: page.empty
        wrapMode: Text.Wrap; textFormat: Text.PlainText
        font { family: page.look.font; weight: 600; pixelSize: 30 * page.u }
        color: "white"
    }

    // ---------------------------------------------------------------- search
    Item {
        x: page.width - 850 * page.u; y: 24 * page.u
        width: 900 * page.u; height: 150 * page.u
        transform: Translate { x: page.shown ? 0 : 960 * page.u; Behavior on x { NumberAnimation { duration: 480; easing.type: Easing.OutExpo } } }
        Slant { anchors.fill: parent; radius: 20 * page.u; color: page.look.c.b5 }
        MouseArea { anchors.fill: parent }
        Rectangle {
            x: 48 * page.u; y: 18 * page.u
            width: 760 * page.u; height: 62 * page.u; radius: 12 * page.u
            color: page.look.c.b6
            Glyph { x: 20 * page.u; anchors.verticalCenter: parent.verticalCenter; width: 28 * page.u; name: "search"; ink: String(page.look.c.accent) }
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: 64 * page.u; rightMargin: 16 * page.u }
                verticalAlignment: TextInput.AlignVCenter
                font { family: page.look.font; weight: 600; pixelSize: 28 * page.u }
                color: "white"
                selectionColor: page.look.c.accent
                clip: true
                focus: true
                property int was: 0
                onTextChanged: page.typed()
                onTextEdited: { page.link.sound(text.length < was ? "erase" : "tick", Math.floor(Math.random() * 4)); was = text.length; }
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Down) page.step(1);
                    else if (e.key === Qt.Key_Up) page.step(-1);
                    else if (e.key === Qt.Key_PageDown) page.step(7);
                    else if (e.key === Qt.Key_PageUp) page.step(-7);
                    else if (e.key === Qt.Key_F2) page.random();
                    else { page.keyed(e); return; }
                    e.accepted = true;
                }
                Text { visible: !search.text && !search.preeditText; anchors.verticalCenter: parent.verticalCenter; text: "type to search"; font: search.font; color: "#80ffffff" }
            }
        }
        Row { id: extraRow; x: 34 * page.u; y: 90 * page.u; height: 46 * page.u; spacing: 6 * page.u }
        Text {
            anchors { right: parent.right; rightMargin: 84 * page.u; bottom: parent.bottom; bottomMargin: 20 * page.u }
            visible: extraRow.childrenRect.width < 1
            text: page.note
            font { family: page.look.font; weight: 600; pixelSize: 21 * page.u }
            color: page.look.c.dim
        }
    }

    // ---------------------------------------------------------------- footer
    Rectangle {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 76 * page.u
        color: page.look.c.b5
        transform: Translate { y: page.shown ? 0 : 220 * page.u; Behavior on y { NumberAnimation { duration: 480; easing.type: Easing.OutExpo } } }
        MouseArea { anchors.fill: parent }
        Text {
            anchors { right: parent.right; rightMargin: 44 * page.u; verticalCenter: parent.verticalCenter }
            text: page.hint
            font { family: page.look.font; weight: 600; pixelSize: 21 * page.u }
            color: page.look.c.dim
        }
        FootButton {
            id: backButton
            visible: page.closable
            x: look.pic("back") ? 0 : -24 * page.u
            look: page.look; link: page.link; u: page.u; k: page.k
            art: look.pic("back"); tall: 999
            big: true; name: "back"; glyph: "back"; tone: "#e0407f"
            onHit: { page.link.sound("back"); page.closed(); }
        }
        FootButton {
            x: page.closable ? backButton.x + backButton.width + 22 * page.u : 0
            look: page.look; link: page.link; u: page.u; k: page.k
            art: look.pic("random"); over: look.pic("randomOver")
            name: "random"; glyph: "shuffle"; tone: "#b3ff66"
            onHit: page.random()
        }
    }
}
