pragma Singleton
import QtQuick

// The lock behind every screen: what has been typed, and the talk with KDE, which alone checks the password. `auth` is
// the screen locker's own object. Until Plasma 6.7 KDE answers a wrong password by itself and wants a pause of three
// seconds before the next try; from 6.8 on it says when the pause is over, and has to be asked again every second.
Item {
    id: door
    property var auth: null
    property string front: ""           // the screen with the keyboard
    onAuthChanged: if (auth) asked = !!(auth.promptForSecret || auth.prompt)      // it may have asked before this was there
    property string text: ""
    property bool awake: false          // somebody is here
    property bool asked: false          // KDE waits for a password
    property bool waiting: false        // one was entered before KDE asked for it
    property bool checking: false       // one is on its way
    property bool open: false           // KDE said yes
    property bool free: false           // it did so without a password (a finger, say): any key goes in
    property string said: ""            // what KDE has to say
    readonly property bool newer: !!auth && auth.inPasswordDelay !== undefined
    readonly property bool held: newer && (auth.inPasswordDelay || !!auth.pamTimeout)
    readonly property int other: auth && awake ? auth.authenticatorTypes : 0
    property bool sure: false           // KDE names a reader until it has failed a few times
    readonly property bool finger: sure && !!(other & 1)
    readonly property bool card: sure && !!(other & 2)
    onOtherChanged: sure = false
    Timer { interval: 3500; running: door.other !== 0 && !door.sure; onTriggered: door.sure = true }
    signal missed()                     // a wrong password
    signal opening()                    // the right one: the screens clear up, then this lets go

    function wake() {
        if (free) { Qt.quit(); return; }
        if (open || !auth) return;
        rest.restart();
        if (awake) return;
        awake = true;
        auth.startAuthenticating();
    }
    function sleep() {
        if (open || !auth) return;
        rest.stop(); again.stop();
        text = ""; said = "";
        awake = asked = waiting = checking = false;
        auth.stopAuthenticating();
    }
    function type(now) {                // the hidden text field, on whichever screen has the keyboard
        if (now === text) return;
        if (free) { Qt.quit(); return; }
        if (!open && !checking) text = now;
        wake();
    }
    function enter() {
        if (!awake || free) { wake(); return; }
        if (open || checking) return;
        checking = waiting = true;
        said = "";
        rest.restart();
        answer();
    }
    // Never at once: KDE says that it asks a moment before it can take an answer, and one that comes too early is lost.
    function answer() { Qt.callLater(send); }
    function send() {
        if (!waiting || !asked || held || !awake || open) return;
        waiting = asked = false;
        auth.respond(text);
    }
    function forget() { text = ""; }    // the computer goes to sleep
    function hear(what) {
        if (!what || !awake) return;
        said = String(what).trim();
        hush.restart();
    }
    onHeldChanged: answer()

    Timer { id: rest; interval: door.text !== "" ? 30000 : 10000; onTriggered: if (!door.checking) door.sleep() }
    Timer {                             // no answer at all: start over, so that nobody is ever shut out
        interval: 40000; running: door.checking && !door.open
        onTriggered: { door.sleep(); door.wake(); door.said = "No answer. Please try again"; hush.restart(); }
    }
    Timer { id: hush; interval: 7000; onTriggered: door.said = "" }
    Timer { id: again; interval: 3000; onTriggered: if (door.awake && !door.open) door.auth.startAuthenticating() }
    Timer { interval: door.asked ? 1000 : 200; repeat: true; running: door.newer && door.awake && !door.open; onTriggered: door.auth.startAuthenticating() }
    Timer { id: go; interval: 640; onTriggered: Qt.quit() }

    Connections {
        target: door.auth
        ignoreUnknownSignals: true
        function onPromptForSecretChanged() { door.ask(door.auth.promptForSecret); }
        function onPromptChanged() { if (door.auth.prompt) { door.ask(door.auth.prompt); door.hear(door.auth.prompt); } }
        function onInfoMessageChanged() { door.hear(door.auth.infoMessage); }
        function onErrorMessageChanged() { door.hear(door.auth.errorMessage); }
        function onPamTimeoutChanged() { door.answer(); }
        function onFailed(kind) {
            if (kind != 0 || door.open) return;         // a finger that was not recognised: KDE keeps trying
            door.asked = false;
            rest.restart();
            if (door.checking) {
                door.checking = door.waiting = false;
                door.missed();
                door.text = "";
                door.said = "Wrong password";
                hush.restart();
            }
            if (door.newer) door.auth.startAuthenticating(); else again.restart();
        }
        function onSucceeded() {
            if (door.open) return;
            door.open = true;
            rest.stop(); again.stop();
            if (door.newer) door.auth.stopAuthenticating();     // or it would go on asking
            if (door.auth.hadPrompt) { door.opening(); go.start(); }
            else { door.free = true; door.said = "Unlocked. Press any key"; }
        }
    }
    function ask(what) { if (!what) return; asked = true; answer(); }
}
