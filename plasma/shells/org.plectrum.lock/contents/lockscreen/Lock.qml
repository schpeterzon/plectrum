import QtQuick
import org.kde.plasma.private.sessions as Sessions
import "shared"

// The desktop's circle stays, the windows are gone, and every key of the password is a hit circle (shared/Gate.qml).
// Door.qml does the talking with KDE, which checks the password.
Item {
    id: lock
    property var worn: null
    signal away()                           // to KDE's own lock screen
    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property var choices: worn ? worn.set : ({})
    readonly property bool here: Door.awake && !Door.open       // somebody is typing
    // the wallpaper KDE draws behind this is the skin's. If somebody chose their own for the lock screen, it stays
    readonly property bool dressed: {
        const w = typeof wallpaper !== "undefined" ? wallpaper : null, picture = w && w.configuration ? String(w.configuration.Image || "") : "";
        return !choices.own && (!picture || !lookNow.skin || decodeURIComponent(picture) === decodeURIComponent(String(lookNow.skin.lock || "")));
    }
    readonly property var lookNow: look
    readonly property var linkNow: link
    readonly property QtObject ui: QtObject { readonly property var look: lock.lookNow; readonly property var link: lock.linkNow; readonly property real u: lock.u }

    Look { id: look; skin: lock.worn ? lock.worn.look : null }
    Link {      // only for the music: the lock works without it
        id: link
        property real last: -1
        frames: !!np && np.playing && gate.moving
        onOnlineChanged: if (online) send({ c: "greeter" })
        onFrame: f => {
            if (f.q) return;
            const b = f.b / 1000;
            if (b >= 0 && last >= 0 && b < last - 0.5) gate.beat();
            last = b;
            gate.pulse = Math.max(gate.pulse, f.p / 100);
        }
    }
    Sessions.SessionManagement { id: session; onAboutToSuspend: Door.forget() }
    Connections {
        target: Door
        function onTextChanged() { input.follow(); }
        function onMissed() { gate.miss(); if (gate.front) link.sound("snap"); }
        function onOpening() { gate.clear(); if (gate.front) link.sound("select", 4); }
    }

    Gate {
        id: gate
        anchors.fill: parent
        look: lock.lookNow
        u: lock.u
        place: lock.worn ? lock.worn.at(Screen.name, width, height) : { x: width / 2, y: height / 2, size: 500 * u }
        h12: !!lock.choices.h12
        cover: link.np && link.np.wide ? link.np.art : ""
        dressed: lock.dressed
        here: lock.here
        front: Door.front === "" || Door.front === Screen.name      // the screen with the keyboard
        checking: Door.checking && !Door.open
        count: Door.text.length
        name: typeof kscreenlocker_userName !== "undefined" ? kscreenlocker_userName : ""
        said: Door.said || (caps.item && caps.item.on ? "Caps Lock is on" : Door.finger ? "Your finger works too" : Door.card ? "Your card works too" : "")
        invite: Door.free ? Door.said : "Type to unlock"
        icon: Door.free ? "check" : "lock"
    }

    // ------------------------------------------------------------------ in the corners
    Row {
        id: tools
        anchors { right: parent.right; bottom: parent.bottom; margins: 30 * lock.u }
        spacing: 12 * lock.u
        opacity: lock.here ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Loader { anchors.verticalCenter: parent.verticalCenter; source: "Power.qml" }
        Loader { Component.onCompleted: setSource("Layouts.qml", { ui: lock.ui }) }
        Pill { ui: lock.ui; icon: "moon"; text: "Sleep"; visible: session.canSuspend; onClicked: session.suspend() }
        Pill { ui: lock.ui; icon: "user"; text: "Switch user"; visible: session.canSwitchUser; onClicked: { Door.sleep(); session.switchUser(); } }
        Pill { ui: lock.ui; icon: "lock"; text: "KDE's lock screen"; onClicked: { Door.forget(); lock.away(); } }
    }
    Row {       // the music goes on
        id: song
        readonly property var np: link.np
        anchors { right: parent.right; top: parent.top; margins: 30 * lock.u }
        spacing: 14 * lock.u
        opacity: lock.here && np && (typeof config === "undefined" || !config || config.showMediaControls !== false) ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 620 * lock.u)
            elide: Text.ElideRight; textFormat: Text.PlainText
            text: song.np ? [song.np.title, song.np.artist].filter(s => s).join("  ·  ") : ""
            font { family: look.font; weight: 700; pixelSize: 22 * lock.u }
            color: "white"
        }
        Repeater {
            model: ["prev", "toggle", "next"]
            MouseArea {
                id: knob
                required property string modelData
                anchors.verticalCenter: parent.verticalCenter
                width: 46 * lock.u; height: width
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { link.player(modelData); Door.wake(); }
                Rectangle { anchors.fill: parent; radius: width / 2; color: knob.containsMouse ? look.c.accent : look.c.b3 }
                Glyph { anchors.centerIn: parent; width: 20 * lock.u; ink: knob.containsMouse ? "#1a1420" : "#ffffff"; name: knob.modelData === "toggle" ? (song.np && song.np.playing ? "pause" : "play") : knob.modelData }
            }
        }
    }
    Loader { id: caps; source: "shared/CapsLock.qml" }

    // ------------------------------------------------------------------ the keyboard and the pointer
    MouseArea {
        z: -1
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: lock.here ? Qt.ArrowCursor : Qt.BlankCursor
        property bool seen: false           // the first event only tells where the pointer already was
        onPositionChanged: { if (seen) lock.touch(); seen = true; }
        onPressed: { lock.touch(); lock.Window.window.requestActivate(); input.forceActiveFocus(); }
    }
    function touch() { gate.touch(); if (!Door.free) Door.wake(); }
    TextInput {     // a real text field, so layouts and dead keys work. Nothing of it is drawn
        id: input
        opacity: 0
        width: 1; height: 1
        focus: true
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        Accessible.name: "Password"
        function follow() { if (text !== Door.text) text = Door.text; }
        onTextEdited: { gate.touch(); Door.type(text); follow(); }
        onCursorPositionChanged: if (cursorPosition !== length && !selectedText) cursorPosition = length
        onAccepted: { gate.touch(); Door.enter(); }
        Keys.onEscapePressed: Door.sleep()
        Keys.onPressed: e => { gate.touch(); if (Door.free) Door.wake(); else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) e.accepted = true; else { Door.wake(); e.accepted = false; } }
    }
    readonly property bool active: Window.active
    onActiveChanged: if (active) { Door.front = Screen.name; input.forceActiveFocus(); }
    Component.onCompleted: {
        Door.auth = authenticator;
        input.follow();
        input.forceActiveFocus();
    }
}
