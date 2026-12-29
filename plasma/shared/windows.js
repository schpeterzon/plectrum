.pragma library
// What to call a window: for Alt+Tab and the overview, which run inside KWin.
function idOf(w) { return String(w && (w.desktopFileName || w.resourceClass) || "").replace(/\.desktop$/, ""); }
// `known` is what the band says about the app: its name, seconds used today, and when it was last used
function appOf(id, known) { return known ? known[0] : id.split(".").pop().replace(/[-_]/g, " ").replace(/^./, c => c.toUpperCase()); }
// "Downloads — Dolphin" becomes "Downloads": the app has a line of its own
function titleOf(caption, app) {
    const cut = /^(.+?)\s+[—–-]\s+([^—–]+)$/.exec(caption), tail = cut ? cut[2].toLowerCase() : "", name = app.toLowerCase();
    return cut && name && (tail.includes(name) || name.includes(tail)) ? cut[1] : caption || app;
}
