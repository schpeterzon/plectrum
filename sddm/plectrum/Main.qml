import QtQuick
import "shared"

// The login screen for SDDM: the desktop's circle, locked, as on the lock screen (shared/Gate.qml). SDDM checks the
// password and shows its own screen if this one ever failed to load. This runs before anybody has logged in, so all of
// it belongs to root; from the desktop it takes only values and pictures (band/worn.py), never code.
Item {
    id: login
    width: 1920; height: 1080               // until SDDM makes it as large as the screen
    readonly property real u: Math.max(0.4, Math.min(width / 1920, height / 1080))
    readonly property string folder: "file:///var/lib/plectrum/login/"
    readonly property var choices: told("set") || ({})
    readonly property var places: told("at") || ({})
    readonly property var skin: {
        const s = told("look");
        if (!s || !s.colours || !s.images || !Array.isArray(s.menu)) return null;
        s.colours = Object.assign({}, look.base, s.colours);
        for (const k in s.images) {         // pictures come from that one folder and from nowhere else
            const p = s.images[k];
            if (p && /^[a-z0-9]+-[0-9a-f]{12}\.[a-z]+$/.test(p.src) && p.w > 0 && p.h > 0) p.src = folder + p.src; else delete s.images[k];
        }
        return s;
    }
    function told(what) { try { return JSON.parse(decodeURIComponent(String(config[what] || ""))); } catch (e) { return null; } }

    readonly property var lookNow: look
    readonly property QtObject ui: QtObject { readonly property var look: login.lookNow; readonly property real u: login.u; readonly property QtObject link: QtObject { function sound() {} } }
    Look { id: look; skin: login.skin }
    FontLoader { source: "shared/fonts/Quicksand-Variable.ttf" }        // SDDM's user has only the system's fonts

    // ------------------------------------------------------------------ who, and into what
    Instantiator { id: people; model: userModel; delegate: QtObject { required property string name; required property string realName } }
    Instantiator { id: sessions; model: sessionModel; delegate: QtObject { required property string name } }
    property int who: 0
    property int session: 0
    property bool typed: false              // a name that is not in the list
    readonly property var person: people.count ? people.objectAt(Math.min(who, people.count - 1)) : null
    function step(by) {
        if (checking || !people.count) return;
        if (typed) typed = false; else who = (who + by + people.count) % people.count;
        input.text = said = "";
        input.forceActiveFocus();
    }
    function other() { typed = !typed; input.text = said = ""; if (typed) someone.forceActiveFocus(); else input.forceActiveFocus(); }

    // ------------------------------------------------------------------ the talk with SDDM
    property bool checking: false
    property string said: ""
    property string heard: ""               // what the system had to say about this try
    function enter() {
        if (checking) return;
        const name = typed ? someone.text.trim() : person ? person.name : "";
        if (!name) { if (typed) someone.forceActiveFocus(); return; }
        checking = true;
        said = heard = "";
        sddm.login(name, input.text, session);
    }
    Connections {
        target: sddm
        function onInformationMessage(message) { login.said = login.heard = String(message).trim(); }
        function onLoginFailed() {
            if (!login.checking) return;
            login.checking = false;
            gate.miss();
            input.text = "";
            login.said = login.heard || "Wrong password";
            login.touch();
        }
        function onSocketDisconnected() { login.checking = false; login.said = "The login service is gone. Switch to a console with Ctrl+Alt+F3"; }
    }

    // ------------------------------------------------------------------ what you see
    property bool awake: false
    property bool had: false                // this screen has had the keyboard
    readonly property bool active: Window.active
    readonly property bool front: active || (primaryScreen && !had)
    onActiveChanged: if (active) { had = true; (typed && !someone.text ? someone : input).forceActiveFocus(); }
    function touch() { gate.touch(); awake = true; rest.restart(); }
    Timer { id: rest; interval: 60000; onTriggered: if (input.text === "" && !login.checking) login.awake = false }
    Timer { interval: 700; running: true; onTriggered: login.touch() }

    Gate {
        id: gate
        anchors.fill: parent
        lift: panel.item && panel.item.up ? 150 * login.u : 0
        Behavior on lift { NumberAnimation { duration: 400; easing.type: Easing.OutQuint } }
        look: login.lookNow
        u: login.u
        place: {
            const p = login.places[Screen.name];
            return p && p[0] >= 0 && p[0] <= 1 && p[1] >= 0 && p[1] <= 1 && p[2] > 0 && p[2] <= 1 ? { x: p[0] * width, y: p[1] * height, size: p[2] * height } : { x: width / 2, y: height / 2, size: 500 * u };
        }
        h12: !!login.choices.h12
        here: login.awake && login.front
        checking: login.checking
        count: input.text.length
        name: login.typed || !login.person ? "" : login.person.realName || login.person.name
        said: login.said || (keyboard.capsLock ? "Caps Lock is on" : "")
        invite: login.front ? "Type to log in" : ""
    }
    Item {          // around the name: the others, or a field for one that is not in the list
        anchors.fill: gate
        opacity: gate.here && gate.begun ? 1 : 0
        visible: opacity > 0
        enabled: !login.checking
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Repeater {
            model: people.count > 1 || (login.typed && people.count) ? 2 : 0
            MouseArea {
                id: arrow
                required property int index
                x: parent.width / 2 + (index ? 1 : -1) * (Math.max(150 * login.u, login.typed ? 220 * login.u : gate.nameEnd) + 60 * login.u) - width / 2
                y: gate.nameY + 1 * login.u
                width: 46 * login.u; height: width
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { login.touch(); login.step(index ? 1 : -1); }
                Accessible.role: Accessible.Button; Accessible.name: index ? "Next user" : "Previous user"
                Rectangle { anchors.fill: parent; radius: width / 2; color: arrow.containsMouse ? look.c.accent : look.c.b3 }
                Glyph { anchors.centerIn: parent; width: 20 * login.u; rotation: arrow.index ? 180 : 0; ink: arrow.containsMouse ? "#1a1420" : "#ffffff"; name: "back" }
            }
        }
        Item {
            visible: login.typed
            anchors.horizontalCenter: parent.horizontalCenter
            y: gate.nameY; width: 400 * login.u; height: 50 * login.u
            TextInput {
                id: someone
                anchors.fill: parent
                horizontalAlignment: TextInput.AlignHCenter
                clip: true
                font { family: look.round; weight: 600; pixelSize: 39 * login.u }
                color: "white"
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                Accessible.name: "User name"
                onTextEdited: login.touch()
                onAccepted: input.forceActiveFocus()
                Keys.onTabPressed: input.forceActiveFocus()
                Keys.onEscapePressed: if (people.count) login.other()
            }
            Text { anchors.centerIn: parent; visible: someone.text === ""; text: "user name"; font: someone.font; color: "white"; opacity: 0.35 }
            Rectangle { y: parent.height + 4 * login.u; width: parent.width; height: 3 * login.u; radius: height / 2; color: someone.activeFocus ? look.c.accent : "white"; opacity: someone.activeFocus ? 1 : 0.3 }
        }
    }

    // ------------------------------------------------------------------ in the corners
    Row {
        id: tools
        anchors { right: parent.right; bottom: parent.bottom; margins: 30 * login.u }
        spacing: 12 * login.u
        opacity: gate.here && !(panel.item && panel.item.up) ? 1 : 0
        visible: opacity > 0
        enabled: !login.checking
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Pill { ui: login.ui; icon: "keyboard"; text: "Touch keyboard"; visible: !!panel.item && panel.item.works; onClicked: { panel.item.wanted = true; login.touch(); input.forceActiveFocus(); Qt.inputMethod.show(); } }
        Pill {
            readonly property var all: keyboard.layouts || []
            readonly property var now: all[keyboard.currentLayout]
            ui: login.ui; icon: "keyboard"; visible: all.length > 1
            text: now ? now.longName || now.shortName : ""
            onClicked: { keyboard.currentLayout = (keyboard.currentLayout + 1) % all.length; login.touch(); input.forceActiveFocus(); }
        }
        Pill { ui: login.ui; icon: "user"; text: login.typed ? "Back to the list" : "Another user"; visible: !login.typed || people.count > 0; onClicked: { login.touch(); login.other(); } }
        Pill {
            readonly property var now: sessions.count ? sessions.objectAt(Math.min(login.session, sessions.count - 1)) : null
            ui: login.ui; icon: "desktop"; text: now ? now.name : ""; visible: sessions.count > 1
            onClicked: { login.session = (login.session + 1) % sessions.count; login.touch(); input.forceActiveFocus(); }
        }
    }
    Row {
        anchors { right: parent.right; top: parent.top; margins: 30 * login.u }
        spacing: 12 * login.u
        opacity: tools.opacity
        visible: opacity > 0
        Pill { ui: login.ui; icon: "moon"; text: "Sleep"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
        Pill { ui: login.ui; icon: "restart"; text: "Restart"; visible: sddm.canReboot; onClicked: sddm.reboot() }
        Pill { ui: login.ui; icon: "power"; text: "Shut down"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
    }
    Loader {        // the keyboard for touch screens, where Qt's is installed
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, 1200 * login.u)
        y: item && item.up ? parent.height - item.height : parent.height
        Behavior on y { NumberAnimation { duration: 400; easing.type: Easing.OutQuint } }
        source: "VirtualKeyboard.qml"
        onLoaded: item.width = Qt.binding(() => panel.width)
        Connections { target: panel.item; function onActiveChanged() { if (!panel.item.active) panel.item.wanted = false; } }
    }

    // ------------------------------------------------------------------ the keyboard and the pointer
    MouseArea {
        z: -1
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: gate.here ? Qt.ArrowCursor : Qt.BlankCursor
        property bool seen: false           // the first event only tells where the pointer already was
        onPositionChanged: { if (seen) login.touch(); seen = true; }
        onPressed: { login.touch(); login.Window.window.requestActivate(); if (!someone.activeFocus) input.forceActiveFocus(); }
    }
    TextInput {     // the password: a real text field, so layouts and dead keys work. Nothing of it is drawn
        id: input
        opacity: 0
        width: 1; height: 1
        focus: true
        readOnly: login.checking
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        Accessible.name: "Password"
        onTextEdited: { login.said = ""; login.touch(); }
        onCursorPositionChanged: if (cursorPosition !== length && !selectedText) cursorPosition = length
        onAccepted: { login.touch(); login.enter(); }
        Keys.onEscapePressed: if (!login.checking) text = ""
        Keys.onTabPressed: if (login.typed) someone.forceActiveFocus()
        Keys.onPressed: e => {
            login.touch();
            const by = { [Qt.Key_Left]: -1, [Qt.Key_Up]: -1, [Qt.Key_Right]: 1, [Qt.Key_Down]: 1 }[e.key];
            if (by && text === "" && people.count > 1) { login.step(by); e.accepted = true; }
        }
    }
    Component.onCompleted: {
        session = Math.max(0, sessionModel.lastIndex);
        who = Math.max(0, userModel.lastIndex);
        const known = person && (!userModel.lastUser || person.name === userModel.lastUser);
        if (!person || (!known && !userModel.containsAllUsers)) { typed = true; someone.text = userModel.lastUser || ""; }
        (typed && !someone.text ? someone : input).forceActiveFocus();
    }
}
