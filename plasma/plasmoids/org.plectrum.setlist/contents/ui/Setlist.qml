import QtQuick
import org.kde.kirigami as Kirigami
import "shared"

/*
 * Six strings run in from the left edge to whatever is selected. Moving through the list
 * walks up and down a scale; Enter strums and launches.
 */
MouseArea {
    id: page

    property var look
    property var link
    property var apps
    property var finder
    property bool shown: false
    property int category: 0
    property bool leaving: false
    readonly property alias input: search
    readonly property real u: Math.max(0.45, Math.min(width / 1920, height / 1080))
    property bool searching: false
    property bool pending: false        // no answer to the search yet: the old list stays up
    property bool eager: false          // and Enter was already pressed
    signal closed

    function reset() {
        leaving = false;
        search.text = "";
        category = 0;
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        list.lastMouse = Qt.point(-1, -1);
        if (shown) {
            search.forceActiveFocus();
            harp.strum(24 * u);
            link.sound("open");
            enter.restart();
        }
    }
    function back() {
        if (searching) { search.text = ""; link.sound("back"); }
        else { link.sound("back"); closed(); }
    }
    function launch(i) {
        if (leaving || i < 0 || i >= list.count)
            return;
        leaving = true;
        list.currentIndex = i;
        go.from = list.model;
        link.sound("launch");
        harp.strum(60 * u);
        go.restart();
    }
    function answered() {
        patience.stop();
        if (!pending)
            return;
        pending = false;
        list.currentIndex = 0;
        if (eager) {
            eager = false;
            launch(0);
        }
    }
    Timer {
        id: patience; interval: 1200
        onTriggered: { if (page.eager) page.link.sound("error"); page.eager = page.pending = false; }
    }
    readonly property int hits: searching && finder.count > 0 ? finder.modelForRow(0).count : 0
    onHitsChanged: if (hits > 0) answered()
    function step(d) {
        const n = Math.max(0, Math.min(list.count - 1, list.currentIndex + d));
        if (n !== list.currentIndex)
            list.currentIndex = n;
        else
            link.sound("error");
    }

    onClicked: back()
    SequentialAnimation {
        id: go
        property var from
        ParallelAnimation {
            NumberAnimation { target: content; property: "opacity"; to: 0; duration: 240; easing.type: Easing.InQuad }
            NumberAnimation { target: content; property: "scale"; to: 1.06; duration: 240; easing.type: Easing.InQuad }
        }
        ScriptAction { script: { go.from.trigger(list.currentIndex, "", null); page.closed(); } }
    }
    ParallelAnimation {
        id: enter
        NumberAnimation { target: content; property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { target: content; property: "scale"; from: 0.96; to: 1; duration: 420; easing.type: Easing.OutBack }
        NumberAnimation { target: harp; property: "reach"; from: 0; to: 1; duration: 620; easing.type: Easing.OutExpo }
    }
    FrameAnimation { running: page.shown && !harp.still; onTriggered: harp.step(Math.min(frameTime, 0.05)) }

    ShaderEffect {
        anchors.fill: parent
        property real unit: page.u
        property real pulse: 0
        property real energy: 0.12
        property color core: page.look.now.mid
        property color mid: Qt.tint(page.look.ink2, Qt.alpha(page.look.now.mid, 0.35))
        property color edge: page.look.ink
        property color ink: Qt.tint(page.look.now.mid, Qt.alpha(page.look.now.dot, 0.30))
        property size size: Qt.size(width, height)
        property point centre: Qt.point(width * 0.79, height * 0.42)
        opacity: page.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        fragmentShader: Qt.resolvedUrl("shared/shaders/burst.frag.qsb")
    }

    Item {
        id: content
        anchors.fill: parent

        // -------------------------------------------------------- search
        TextInput {
            id: search
            x: 208 * page.u; y: 84 * page.u
            width: parent.width * 0.5; height: 96 * page.u
            font { family: page.look.sign; pixelSize: 72 * page.u }
            color: page.look.cream
            selectionColor: page.look.strings[0]
            clip: true
            focus: true
            onTextChanged: {
                const on = text.trim() !== "";
                page.eager = false;
                if (on !== page.searching) {
                    page.pending = on;
                    on ? patience.restart() : patience.stop();
                    page.searching = on;
                }
                page.finder.query = text;
                if (!page.pending)
                    list.currentIndex = 0;
            }
            onTextEdited: page.link.sound("tick", text.length % 9)
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Down) page.step(1);
                else if (e.key === Qt.Key_Up) page.step(-1);
                else if (e.key === Qt.Key_PageDown) page.step(7);
                else if (e.key === Qt.Key_PageUp) page.step(-7);
                else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) chips.move(e.key === Qt.Key_Tab ? 1 : -1);
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) page.pending ? page.eager = true : page.launch(list.currentIndex);
                else if (e.key === Qt.Key_Escape) page.back();
                else return;
                e.accepted = true;
            }
            Text { visible: !search.text && !search.preeditText; text: "Type to search"; font: search.font; color: Qt.alpha(page.look.dim, 0.55) }
        }

        // -------------------------------------------------------- categories
        ListView {
            id: chips
            function move(d) {
                let n = page.category;
                do { n = (n + d + count) % count; } while (n !== 0 && itemAtIndex(n) && !itemAtIndex(n).usable);
                page.category = n;
                positionViewAtIndex(n, ListView.Contain);
                list.currentIndex = 0;
                page.link.sound("select", n);
            }
            x: 208 * page.u; y: 196 * page.u
            width: parent.width * 0.56; height: 50 * page.u
            orientation: ListView.Horizontal
            spacing: 0
            clip: true
            cacheBuffer: 4000
            opacity: page.searching ? 0.25 : 1
            Behavior on opacity { NumberAnimation { duration: 160 } }
            model: page.apps
            delegate: Item {
                id: chip
                required property int index
                required property var model
                readonly property bool usable: !!model.hasChildren
                readonly property bool on: page.category === index && !page.searching
                visible: usable
                width: usable ? pill.width + 10 * page.u : 0
                height: chips.height
                Rectangle {
                    id: pill
                    width: tag.width + 44 * page.u; height: parent.height; radius: height / 2
                    color: chip.on ? page.look.strings[2] : chipHover.hovered ? Qt.alpha(page.look.cream, 0.2) : Qt.alpha(page.look.cream, 0.08)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        id: tag
                        anchors.centerIn: parent
                        text: chip.index === 0 ? "Everything" : chip.model.display
                        font { family: "Outfit"; pixelSize: 23 * page.u; weight: 500 }
                        color: chip.on ? page.look.ink : page.look.cream
                    }
                }
                HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) page.link.sound("hover", chip.index) }
                TapHandler { onTapped: { search.text = ""; page.category = chip.index; list.currentIndex = 0; page.link.sound("select", chip.index); } }
            }
        }

        // -------------------------------------------------------- strings to the selection
        Harp {
            id: harp
            property real reach: 1
            readonly property real target: list.y + (list.currentItem ? list.currentItem.y + list.currentItem.height / 2 - list.contentY : 48 * page.u)
            x: 0; width: 214 * page.u * reach; height: parent.height
            look: page.look
            unit: page.u * 0.62
            pitch: 11.5 * page.u
            cx: width / 2
            cy: target
            visible: list.count > 0
            Behavior on cy { enabled: !list.moving; SpringAnimation { spring: 7; damping: 0.34; epsilon: 0.3 } }
            onCyChanged: if (still) strum(3 * page.u)
        }

        // -------------------------------------------------------- the list
        ListView {
            id: list
            x: 160 * page.u; y: 282 * page.u
            width: parent.width * 0.50; height: parent.height - y - 70 * page.u
            clip: true
            model: page.searching && !page.pending ? (page.finder.count > 0 ? page.finder.modelForRow(0) : null) : page.apps.modelForRow(page.category)
            boundsBehavior: Flickable.DragAndOvershootBounds
            highlightMoveDuration: 180
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: height * 0.25
            preferredHighlightEnd: height * 0.75
            highlightFollowsCurrentItem: true
            onCurrentIndexChanged: if (page.shown && !page.leaving && currentIndex >= 0) page.link.sound("hover", currentIndex % 12)
            property point lastMouse
            delegate: Item {
                id: row
                required property int index
                required property var model
                readonly property bool on: ListView.isCurrentItem
                readonly property string name: model.display || ""
                readonly property string about: model.description || ""
                readonly property var picture: model.decoration
                width: ListView.view.width
                height: 92 * page.u
                Rectangle {
                    x: 16 * page.u
                    width: row.on ? parent.width - x - 20 * page.u : 76 * page.u
                    height: 78 * page.u; radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: row.on ? page.look.cream : "transparent"
                    Behavior on width { NumberAnimation { duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                }
                Kirigami.Icon {
                    id: pic
                    x: (row.on ? 34 : 28) * page.u
                    anchors.verticalCenter: parent.verticalCenter
                    width: 54 * page.u; height: width
                    source: row.picture
                    Kirigami.Theme.inherit: false       // one-colour icons take their colour from here
                    Kirigami.Theme.textColor: row.on ? page.look.ink : page.look.cream
                    scale: row.on ? 1.12 : 0.92
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
                Text {
                    id: label
                    x: (row.on ? 116 : 104) * page.u
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width * 0.52)
                    text: row.name; elide: Text.ElideRight; textFormat: Text.PlainText
                    font { family: page.look.sign; pixelSize: 35 * page.u }
                    color: row.on ? page.look.ink : page.look.cream
                    Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                }
                Text {
                    anchors { left: label.right; leftMargin: 22 * page.u; right: parent.right; rightMargin: 48 * page.u; baseline: label.baseline }
                    text: row.about; elide: Text.ElideRight; textFormat: Text.PlainText
                    font { family: "Outfit"; pixelSize: 22 * page.u }
                    color: row.on ? Qt.alpha(page.look.ink, 0.72) : Qt.alpha(page.look.dim, 0.8)
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // only a real mouse move selects; the list scrolling under a resting pointer does not
                    onPositionChanged: m => {
                        const p = mapToItem(page, m.x, m.y);
                        const first = list.lastMouse.x < 0;
                        if (first || Math.abs(p.x - list.lastMouse.x) + Math.abs(p.y - list.lastMouse.y) > 2) {
                            list.lastMouse = p;
                            if (!first)
                                list.currentIndex = row.index;
                        }
                    }
                    onClicked: page.launch(row.index)
                }
            }
        }
        Text {
            x: 208 * page.u; y: list.y + 20 * page.u
            visible: page.searching && list.count === 0 && !page.finder.querying
            text: "Nothing called “" + search.text + "”."
            font { family: "Outfit"; pixelSize: 32 * page.u }
            color: page.look.dim
        }

        // -------------------------------------------------------- the selected app, large
        Item {
            id: card
            readonly property var it: list.currentItem
            x: parent.width * 0.79 - width / 2
            y: parent.height * 0.42 - 250 * page.u
            width: 560 * page.u
            visible: !!it
            Pick {
                id: plate
                anchors.horizontalCenter: parent.horizontalCenter
                width: 400 * page.u; height: width * 1.14
                color: page.look.strings[Math.max(0, list.currentIndex) % 6]
                Behavior on color { ColorAnimation { duration: 220 } }
                Kirigami.Icon {
                    id: big
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.17
                    width: 190 * page.u; height: width
                    source: card.it ? card.it.picture : ""
                    animated: false
                }
            }
            Text {
                id: bigName
                anchors { top: plate.bottom; topMargin: 26 * page.u; horizontalCenter: parent.horizontalCenter }
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: card.it ? card.it.name : ""
                elide: Text.ElideRight; textFormat: Text.PlainText
                font { family: page.look.sign; pixelSize: 56 * page.u }
                color: page.look.cream
            }
            Text {
                anchors { top: bigName.bottom; topMargin: 4 * page.u; horizontalCenter: parent.horizontalCenter }
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText
                text: card.it ? card.it.about : ""
                font { family: "Outfit"; pixelSize: 26 * page.u }
                color: page.look.dim
            }
            Connections { target: list; function onCurrentIndexChanged() { nudge.restart(); } }
            SequentialAnimation {
                id: nudge
                NumberAnimation { target: plate; property: "rotation"; from: -7; to: 0; duration: 620; easing.type: Easing.OutElastic }
            }
        }
        Text {
            anchors { right: parent.right; bottom: parent.bottom; margins: 44 * page.u }
            text: "Enter to launch   ·   Tab for categories   ·   Esc to go back"
            font { family: "Outfit"; pixelSize: 21 * page.u }
            color: Qt.alpha(page.look.dim, 0.8)
        }
    }
}
