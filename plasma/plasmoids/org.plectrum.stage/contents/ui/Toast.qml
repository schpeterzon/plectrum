import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as Notes
import "shared"

// One notification: a hit circle in the next combo colour with the app's icon, and a line for how long it stays.
Item {
    id: toast
    required property string key
    property var toasts
    property color tone: "white"
    property bool low: false
    property real slot: 0
    signal placed()
    readonly property real u: toasts.u
    readonly property var look: toasts.skin

    // ------------------------------------------------------------------ what it says
    readonly property bool job: key.startsWith("job ")
    property var v: ({})
    function refresh() {
        const N = Notes.Notifications, r = role => toasts.read(key, role), w = {};
        w.summary = r(N.SummaryRole) || ""; w.body = r(N.BodyRole) || "";
        w.app = r(N.ApplicationNameRole) || ""; w.origin = r(N.OriginNameRole) || "";
        w.image = r(N.ImageRole) || null; w.icon = r(N.IconNameRole) || ""; w.appIcon = r(N.ApplicationIconNameRole) || "";
        w.time = r(N.TimeoutRole);
        w.urls = Array.from(r(N.UrlsRole) || [], String);
        w.names = Array.from(r(N.ActionNamesRole) || [], String); w.labels = Array.from(r(N.ActionLabelsRole) || [], String);
        w.reply = !!r(N.HasReplyActionRole); w.replyLabel = r(N.ReplyActionLabelRole) || "Reply"; w.replyHint = r(N.ReplyPlaceholderTextRole) || "Write an answer…";
        w.setup = !!r(N.ConfigurableRole);
        w.urgent = r(N.UrgencyRole) === N.CriticalUrgency;
        if (job) {
            // KDE writes a job's text with links in it: here it is one plain line
            w.body = w.body.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#0?39;/g, "'").replace(/&amp;/g, "&");
            w.state = r(N.JobStateRole); w.done = w.state === N.JobStateStopped; w.held = w.state === N.JobStateSuspended;
            w.error = r(N.JobErrorRole) || 0; w.part = r(N.PercentageRole) || 0;
            w.pause = !!r(N.SuspendableRole); w.kill = !!r(N.KillableRole);
            w.where = toasts.whereTo(key);
        }
        const again = String(r(N.UpdatedRole) || "");
        const restart = again !== toast.stamp || w.time !== v.time || w.done !== v.done;
        const landed = job && w.done && !v.done && v.summary !== undefined;
        toast.stamp = again;
        v = w;
        if (landed) burst.go();
        if (restart && moved && !leaving) life.restart();
    }
    property string stamp: ""
    // KDE's rules: its own setting, longer when there is a picture to look at, jobs until they are done (or only shortly, if you set it so)
    readonly property int patience: v.time === undefined ? 0 : v.time === -1 ? toasts.patience + (v.urls && v.urls.length ? 5000 : 0) : job && !v.done && !toasts.keepJobs ? toasts.patience : v.time
    readonly property string picture: v.urls && v.urls.length && /^file:.*\.(png|jpe?g|webp|gif|bmp|svg|avif)$/i.test(v.urls[0]) ? v.urls[0] : ""

    Component.onCompleted: { refresh(); if (toasts.moving) come(); }
    Connections {
        target: toast.toasts
        function onTouched(key) { if (key === toast.key && !toast.leaving) toast.refresh(); }
        function onWithdrawn(key) { if (key === toast.key) toast.leave("used"); }
        function onMovingChanged() { if (toast.toasts.moving) toast.come(); }
    }

    // ------------------------------------------------------------------ in, along and out
    property bool moved: false
    property bool leaving: false
    property real slide: toasts.leftward ? -width - 60 * u : width + 60 * u         // how far it is from its place
    property real lean: 0
    property real drag: 0
    height: Math.max(98 * u, words.height + 34 * u)
    onHeightChanged: placed()
    onLeavingChanged: placed()
    readonly property real stand: low ? parent.height - slot - height : slot
    y: low ? parent.height - down - height : down
    property real down: slot
    Behavior on down { enabled: toast.moved && settled.done; NumberAnimation { duration: 500; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
    Timer { id: settled; property bool done: false; interval: 60; running: toast.moved; onTriggered: done = true }
    transform: Translate { x: toast.slide + toast.drag }
    rotation: lean + drag / (40 * u)

    function come() {
        if (moved) return;
        placed();
        moved = true;
        enter.start(); land.start(); life.restart();
    }
    NumberAnimation { id: enter; target: toast; property: "slide"; to: 0; duration: 500; easing.type: Easing.OutBack; easing.overshoot: 0.9 }
    Timer { id: land; interval: 260; onTriggered: burst.go() }
    function leave(how) {
        if (leaving) return;
        leaving = true;
        life.stop(); enter.stop();
        if (typing) { typing = false; toasts.typing = false; }
        toasts.end(key, how);
        go.start();
    }
    ParallelAnimation {
        id: go
        NumberAnimation { target: toast; property: "slide"; to: (toast.toasts.leftward ? -1 : 1) * toast.width * 1.2 - toast.drag; duration: 380; easing.type: Easing.InCubic }
        NumberAnimation { target: toast; property: "lean"; to: toast.toasts.leftward ? -3 : 3; duration: 380; easing.type: Easing.InCubic }
        NumberAnimation { target: toast; property: "opacity"; to: 0; duration: 380 }
        onFinished: toast.toasts.drop(toast.key)
    }
    property real rest: 1
    NumberAnimation {
        id: life
        target: toast; property: "rest"; from: 1; to: 0
        duration: Math.max(1, toast.patience)
        onFinished: if (toast.patience > 0) toast.leave("time")
        function restart() { stop(); toast.rest = 1; if (toast.patience > 0) start(); }
    }
    readonly property bool waits: toasts.over || typing || Math.abs(drag) > 0
    Binding { target: life; property: "paused"; value: toast.waits; when: life.running }

    // ------------------------------------------------------------------ how it looks
    Rectangle {
        id: plate
        anchors.fill: parent
        radius: 18 * toast.u
        color: Qt.alpha(toast.look.c.b5, 0.97)
        border { width: 1; color: toast.v.urgent ? toast.look.c.accent : "#26ffffff" }
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.8; shadowColor: "#a0000000"; shadowVerticalOffset: 5 * toast.u }
        Item {                          // the line, inside the rounded corners
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 4 * toast.u; clip: true
            visible: toast.patience > 0
            Rectangle {
                height: 40 * toast.u; radius: 18 * toast.u; y: 4 * toast.u - height
                width: parent.width * toast.rest
                color: toast.tone
            }
        }
    }
    HoverHandler { id: near; onHoveredChanged: if (hovered) toast.toasts.seen(toast.key) }
    DragHandler {
        target: null
        yAxis.enabled: false
        cursorShape: Qt.ClosedHandCursor
        readonly property int way: toast.toasts.leftward ? -1 : 1
        onTranslationChanged: if (active) toast.drag = Math.max(-14 * toast.u, translation.x * way) * way
        onActiveChanged: if (!active) { if (toast.drag * way > 50 * toast.u) toast.leave("close"); else back.start(); }
    }
    NumberAnimation { id: back; target: toast; property: "drag"; to: 0; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
    TapHandler {
        cursorShape: Qt.PointingHandCursor
        onTapped: { if (toast.leaving) return; burst.go(); toast.toasts.link.sound("select"); toast.leave(toast.toasts.open(toast.key) ? "used" : "close"); }
    }
    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: toast.leave("close") }

    Item {
        id: disc
        x: 18 * toast.u; y: 17 * toast.u; width: 64 * toast.u; height: width
        readonly property bool face: !!toast.v.image
        Rectangle { anchors.fill: parent; radius: width / 2; color: toast.job ? toast.look.c.b6 : toast.tone; border { width: 4.5 * toast.u; color: toast.job ? "transparent" : "white" } }
        Shape {
            anchors.fill: parent
            visible: toast.job
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "#24ffffff"; strokeWidth: 5 * toast.u; fillColor: "transparent"
                PathAngleArc { centerX: disc.width / 2; centerY: centerX; radiusX: disc.width / 2 - 2.5 * toast.u; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: disc.part < 0.5 ? "transparent" : toast.v.error ? "#ff5566" : toast.tone; strokeWidth: 5 * toast.u; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                PathAngleArc { centerX: disc.width / 2; centerY: centerX; radiusX: disc.width / 2 - 2.5 * toast.u; radiusY: radiusX; startAngle: -90; sweepAngle: 3.599 * disc.part }
            }
        }
        property real part: toast.job ? toast.v.done && !toast.v.error ? 100 : toast.v.part || 0 : 0
        Behavior on part { NumberAnimation { duration: 400; easing.type: Easing.OutQuint } }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.round(parent.width * (disc.face ? 1 : 0.56)) - (disc.face ? 9 * toast.u : 0); height: width
            source: toast.v.image || toast.v.icon || toast.v.appIcon || "preferences-desktop-notification-bell"
            fallback: "preferences-desktop-notification-bell"
            layer.enabled: disc.face
            layer.effect: MultiEffect { maskEnabled: true; maskThresholdMin: 0.5; maskSpreadAtMin: 1; maskSource: round }
        }
        Item { id: round; anchors.centerIn: parent; width: parent.width - 9 * toast.u; height: width; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: width / 2 } }
        Rectangle {
            id: burst
            anchors.centerIn: parent
            property real t: 1
            function go() { bang.restart(); knock.restart(); }
            width: parent.width * (1 + 0.75 * t); height: width; radius: width / 2
            color: "transparent"
            border { width: 5 * toast.u * (1 - t); color: "white" }
            opacity: 1 - t
            visible: t < 1
            NumberAnimation { id: bang; target: burst; property: "t"; from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            id: knock
            NumberAnimation { target: disc; property: "scale"; to: 1.12; duration: 60 }
            NumberAnimation { target: disc; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        }
    }

    Column {
        id: words
        x: 100 * toast.u; y: 15 * toast.u
        width: parent.width - x - 20 * toast.u
        spacing: 3 * toast.u
        Text {
            width: parent.width - (near.hovered ? 74 * toast.u : 0)
            visible: text !== ""
            text: [toast.v.app, toast.v.origin].filter(s => s && s !== toast.v.summary).join(" · ")
            elide: Text.ElideRight; textFormat: Text.PlainText
            font { family: toast.look.font; weight: 700; pixelSize: Math.max(1, 15 * toast.u) }
            color: Qt.lighter(toast.tone, 1.15)
        }
        Text {
            width: parent.width
            text: toast.v.summary || ""
            elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap; textFormat: Text.PlainText
            font { family: toast.look.round; weight: 600; pixelSize: Math.max(1, 22 * toast.u) }
            color: "white"
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: {
                if (!toast.job) return toast.v.body || "";
                const said = toast.v.body || "";
                if (toast.v.done) return toast.v.error ? said || "It did not work" : toast.v.where ? "Done. Click to open the folder" : said || "Done";
                return Math.round(toast.v.part || 0) + " %" + (toast.v.held ? ", paused" : "") + (said ? " · " + said : "");
            }
            elide: Text.ElideRight; maximumLineCount: toast.picture ? 2 : 5; wrapMode: Text.Wrap; textFormat: toast.job ? Text.PlainText : Text.StyledText
            font { family: toast.look.font; weight: 600; pixelSize: Math.max(1, 18 * toast.u) }
            color: "white"; opacity: 0.8; linkColor: toast.look.c.accent
            onLinkActivated: url => Qt.openUrlExternally(url)
        }
        // a picture, such as a screenshot: click opens it, dragging it takes the file along
        Item {
            visible: toast.picture !== "" && pic.status !== Image.Error
            width: parent.width; height: 150 * toast.u
            Image {
                id: pic
                anchors { fill: parent; topMargin: 8 * toast.u }
                source: toast.picture; asynchronous: true; cache: false; fillMode: Image.PreserveAspectCrop
                sourceSize.width: 700
                visible: false
            }
            Rounded { anchors.fill: pic; source: pic; radius: 10 * toast.u; opacity: pic.status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
            Item {
                id: file
                anchors.fill: parent
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
                Drag.mimeData: ({ "text/uri-list": toast.picture })
                Drag.active: hold.active
                DragHandler { id: hold; target: null; onActiveChanged: if (active) file.grabToImage(r => { file.Drag.imageSource = r.url; }, Qt.size(160, 90)) }
            }
        }
        Row {
            visible: (toast.v.labels || []).length > 0 || !!toast.v.reply && !toast.typing || toast.job && !toast.v.done && (toast.v.pause || toast.v.kill)
            topPadding: 8 * toast.u; bottomPadding: 6 * toast.u
            spacing: 8 * toast.u
            Knob { visible: !!toast.v.reply; text: toast.v.replyLabel || ""; strong: true; onHit: { toast.typing = true; toast.toasts.typing = true; } }
            Repeater {
                model: toast.v.labels || []
                Knob {
                    required property string modelData
                    required property int index
                    text: modelData
                    onHit: { toast.toasts.act(toast.key, toast.v.names[index]); toast.leave("used"); }
                }
            }
            Knob { visible: toast.job && !toast.v.done && !!toast.v.pause; text: toast.v.held ? "Go on" : "Pause"; onHit: toast.toasts.job(toast.key, toast.v.held ? "go" : "pause") }
            Knob { visible: toast.job && !toast.v.done && !!toast.v.kill; text: "Cancel"; onHit: toast.toasts.job(toast.key, "stop") }
        }
        Rectangle {
            visible: toast.typing
            width: parent.width; height: 44 * toast.u; radius: 10 * toast.u
            color: toast.look.c.b6
            border { width: 2; color: field.activeFocus ? toast.look.c.accent : toast.look.c.b3 }
            TextInput {
                id: field
                anchors { fill: parent; leftMargin: 14 * toast.u; rightMargin: 14 * toast.u }
                verticalAlignment: TextInput.AlignVCenter
                clip: true; color: "white"; selectionColor: toast.look.c.accent
                font { family: toast.look.font; weight: 600; pixelSize: Math.max(1, 18 * toast.u) }
                onVisibleChanged: if (visible) forceActiveFocus()
                onAccepted: if (text !== "") { toast.toasts.answer(toast.key, text); toast.leave("used"); }
                Keys.onEscapePressed: { toast.typing = false; toast.toasts.typing = false; }
                Text { anchors { fill: parent } verticalAlignment: Text.AlignVCenter; visible: !field.text; text: toast.v.replyHint || ""; font: field.font; color: "white"; opacity: 0.45; elide: Text.ElideRight }
            }
        }
    }
    property bool typing: false

    Row {
        anchors { right: parent.right; top: parent.top; margins: 9 * toast.u }
        opacity: near.hovered ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Dot { visible: !!toast.v.setup; name: "gear"; onHit: { toast.toasts.configure(toast.key); toast.leave("time"); } }
        Dot { name: "close"; onHit: toast.leave("close") }
    }
    component Dot: Item {
        property string name
        signal hit()
        width: 34 * toast.u; height: width
        Rectangle { anchors.fill: parent; radius: width / 2; color: "white"; opacity: spot.containsMouse ? 0.16 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
        Glyph { anchors.centerIn: parent; width: 16 * toast.u; name: parent.name; opacity: 0.85 }
        MouseArea { id: spot; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.hit() }
    }
    component Knob: Rectangle {
        id: knob
        property string text
        property bool strong: false
        signal hit()
        width: Math.min(words.width, word.implicitWidth + 30 * toast.u); height: 38 * toast.u; radius: 9 * toast.u
        color: strong ? spot2.containsMouse ? Qt.lighter(toast.look.c.accent, 1.1) : toast.look.c.accent : spot2.containsMouse ? toast.look.c.b2 : toast.look.c.b3
        scale: spot2.pressed ? 0.95 : 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
        Text { id: word; anchors.centerIn: parent; width: Math.min(implicitWidth, knob.width - 20 * toast.u); elide: Text.ElideRight; text: knob.text; font { family: toast.look.font; weight: 700; pixelSize: Math.max(1, 16 * toast.u) } color: knob.strong ? "#1a1420" : "white" }
        MouseArea { id: spot2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { toast.toasts.link.sound("select"); knob.hit(); } }
    }
}
