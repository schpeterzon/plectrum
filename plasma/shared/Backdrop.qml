import QtQuick

// A picture that fills its box and fades into the next one, once that one has loaded.
Item {
    id: box
    property string source: ""
    property int duration: 900
    property int front: 0                   // which of the two pictures is showing
    property int waiting: -1                // which one is loading the next picture
    property string showing: ""             // the source of the one in front, as it was given (Qt rewrites urls)
    readonly property Image current: front === 0 ? a : b
    readonly property bool ready: showing !== "" && current.status === Image.Ready
    readonly property real cover: current.opacity      // 1 once it hides what is behind it

    onSourceChanged: {
        if (source === showing) { waiting = -1; return; }      // back to the one in front before the next arrived
        const spare = front === 0 ? b : a;
        waiting = 1 - front;
        spare.source = source;
        if (source === "" || spare.status === Image.Ready) take(waiting);   // nothing: fade out; seen before: no wait
    }
    function take(i) { front = i; showing = source; waiting = -1; }

    component Pic: Image {
        property int me
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.min(2560, Math.ceil(box.width)), Math.min(1600, Math.ceil(box.height)))
        asynchronous: true
        smooth: true
        visible: opacity > 0
        opacity: box.front === me && status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: box.duration; easing.type: Easing.InOutQuad } }
        onStatusChanged: if (status === Image.Ready && box.waiting === me) box.take(me)
    }
    Pic { id: a; me: 0 }
    Pic { id: b; me: 1 }
}
