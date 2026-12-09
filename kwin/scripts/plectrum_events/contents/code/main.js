// Only the name of the event leaves KWin, never anything about the window.
function play(what) { callDBus("org.plectrum.Band", "/org/plectrum/Band", "org.plectrum.Band", "Sound", what, 0); }
function real(w) { return (w.normalWindow || w.dialog) && !w.skipTaskbar && w.managed !== false; }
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
