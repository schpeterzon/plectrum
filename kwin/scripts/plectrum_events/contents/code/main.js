// What leaves KWin: the names of events, the id of the app in front (the name of its .desktop file, for the
// leaderboard) and the name of the screen the pointer is on. Never a window title or anything inside a window.
const BAND = ["org.plectrum.Band", "/org/plectrum/Band", "org.plectrum.Band"];
function play(what) { callDBus(...BAND, "Sound", what, 0); }
// no program and no name: a window of KWin's own, like the one for Alt+Tab
function real(w) { return (w.normalWindow || w.dialog) && !w.skipTaskbar && w.managed !== false && !(w.pid === -1 && !String(w.resourceClass)); }
function watch(w) {
    if (!real(w))
        return;
    w.minimizedChanged.connect(() => play(w.minimized ? "minimise" : "restore"));
    w.maximizedChanged.connect(() => play("maximise"));
}
workspace.windowList().forEach(watch);
workspace.windowAdded.connect(w => { watch(w); if (real(w)) play("winopen"); });
workspace.windowRemoved.connect(w => { if (real(w)) play("winclose"); });
workspace.currentDesktopChanged.connect(() => play("slide"));

function front(w) { callDBus(...BAND, "Focus", w && real(w) ? String(w.desktopFileName || w.resourceClass || "") : ""); }
workspace.windowActivated.connect(front);
front(workspace.activeWindow);

// menus open on the screen the pointer is on: say so when it moves to another one
let screen = "";
function pointer() {
    const o = workspace.screenAt(workspace.cursorPos), name = o ? o.name : "";
    if (name !== screen) {
        screen = name;
        callDBus(...BAND, "Pointer", name);
    }
}
workspace.cursorPosChanged.connect(pointer);
pointer();
