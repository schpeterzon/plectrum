// SPDX-License-Identifier: GPL-2.0-or-later
"use strict";

// To the next virtual desktop: the windows of this one glide out one after another, and the ones of the next follow with
// a little swing. The desktop itself stays; the stage moves its triangles more slowly (Stage.qml).
// Every window knows where it is on its way, so going on, or back, in the middle of it starts from there.
const out = { time: 500, wait: 0, step: 55, at: t => t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2 };
const come = { time: 720, wait: 100, step: 75, at: t => 1 + 1.595 * Math.pow(t - 1, 3) + 0.595 * Math.pow(t - 1, 2) };
const by = p => ({ value1: p.x, value2: p.y });
const zero = { x: 0, y: 0 };

function where(w) {                 // how far from its place it is now
    const g = w.plectrumGlide;
    if (!g) return null;
    if (g.held) return g.to;
    const e = g.how.at(Math.max(0, Math.min(1, (Date.now() - g.start) / Math.max(1, g.time))));
    return { x: g.from.x + (g.to.x - g.from.x) * e, y: g.from.y + (g.to.y - g.from.y) * e };
}
function stop(w) {
    const g = w.plectrumGlide;
    if (g) { for (const ids of [g.ids, g.fade, g.turn]) if (ids) cancel(ids); delete w.plectrumGlide; }
}
// KWin's own `delay` does not hold an animation back once it has a `from`. So one that waits for its turn is frozen at
// its start, and an animation that moves nothing says when the wait is over.
function thaw(w) {
    const g = w.plectrumGlide;
    if (!g || !g.turn || Date.now() < g.start - 4)
        return;
    delete g.turn;
    freezeInTime(g.ids, -1);
    if (g.fade) freezeInTime(g.fade, -1);
}
function go(w, from, to, how, turn, alpha) {
    const moving = !!w.plectrumGlide;       // it only turns round: at once, not when it is its turn
    stop(w);
    const time = animationTime(how.time), wait = moving ? 0 : animationTime(how.wait + how.step * turn);
    const d = { x: from.x - to.x, y: from.y - to.y };
    const all = { window: w, duration: time, fullScreen: true, keepAlive: false };
    const ids = animate(Object.assign({ animations: how === out ? [
        { type: Effect.Translation, from: by(from), to: by(to), curve: QEasingCurve.InOutCubic }
    ] : [   // a third with KWin's OutBack, the rest with OutCubic: it swings less far past the end
        { type: Effect.Translation, from: by({ x: to.x + d.x * 0.35, y: to.y + d.y * 0.35 }), to: by(to), curve: QEasingCurve.OutBack },
        { type: Effect.Translation, from: by({ x: d.x * 0.65, y: d.y * 0.65 }), to: by(zero), curve: QEasingCurve.OutCubic }
    ] }, all));
    const fade = alpha ? animate(Object.assign({ animations: [{ type: Effect.Opacity, from: alpha[0], to: alpha[1], curve: QEasingCurve.Linear }] }, all, { duration: time * 0.6 })) : null;
    const g = w.plectrumGlide = { ids: ids, fade: fade, from: from, to: to, start: Date.now() + wait, time: time, how: how };
    if (wait < 5) return;
    freezeInTime(ids, 0);
    if (fade) freezeInTime(fade, 0);
    g.turn = animate({ window: w, duration: wait, keepAlive: false, animations: [{ type: Effect.Translation, from: by(zero), to: by(zero) }] });
}

// One screen: windows cross the whole of it. With a second one beside it they would run over that, so there they only
// go a little way and fade.
function step(screen, way) {
    const g = screen.geometry, all = effects.virtualScreenGeometry;
    const free = way.x ? all.width <= g.width + 1 : all.height <= g.height + 1;
    return { free: free, x: way.x * (free ? g.width * 1.04 : 160), y: way.y * (free ? g.height * 1.04 : 120) };
}
function cell(d) {                  // its column and row in the pager
    const wide = Math.max(1, effects.desktopGridWidth), n = d.x11DesktopNumber - 1;
    return { x: n % wide, y: Math.floor(n / wide) };
}
function toward(a, b) {
    const p = cell(a), q = cell(b);
    return { x: Math.sign(q.x - p.x), y: Math.sign(q.y - p.y) };
}
const mine = (w, screen) => (!screen || !w.screen || w.screen === screen) && !w.minimized && !w.deleted && w.isOnActivity(effects.currentActivity);

effects.desktopChanged.connect((old, now, moving, screen) => {
    if (effects.hasActiveFullScreenEffect && !effect.isActiveFullScreenEffect)
        return;
    const way = toward(old, now), going = [], coming = [];
    if (!way.x && !way.y)
        return;
    for (const w of effects.stackingOrder) {
        if (w === moving || !mine(w, screen) || w.isOnDesktop(old) === w.isOnDesktop(now))
            continue;
        (w.isOnDesktop(old) ? going : coming).push(w);
    }
    // the ones in front, seen the way they go, go first
    const first = (a, b) => (a.x - b.x) * (way.x || 0) + (a.y - b.y) * (way.y || 0);
    going.sort(first).forEach((w, i) => {
        const s = step(w.screen, way), at = where(w) || zero;
        go(w, at, { x: -s.x, y: -s.y }, out, Math.min(i, 5), s.free ? null : [1, 0]);
    });
    coming.sort(first).forEach((w, i) => {
        const s = step(w.screen, way);
        go(w, where(w) || { x: s.x, y: s.y }, zero, come, Math.min(i, 5), s.free ? null : [0, 1]);
    });
});

// Fingers on the touchpad: the windows follow them, the ones of the desktop you are heading for too. Letting go is
// desktopChanged above, or the way back.
let swiped = [];
function hold(w, at) {
    const g = w.plectrumGlide;
    if (g && g.held) {
        g.to = at;
        retarget(g.ids, by(at), 1);
        return;
    }
    stop(w);
    w.plectrumGlide = { held: true, to: at, ids: set({ window: w, duration: 1, curve: QEasingCurve.Linear, fullScreen: true, keepAlive: false, animations: [{ type: Effect.Translation, from: by(at), to: by(at) }] }) };
    swiped.push(w);
}
function swipe(old, offset, moving, screen) {
    if (effects.hasActiveFullScreenEffect && !effect.isActiveFullScreenEffect)
        return;
    const p = cell(old), way = Math.abs(offset.x) >= Math.abs(offset.y) ? { x: Math.sign(offset.x), y: 0 } : { x: 0, y: Math.sign(offset.y) };
    const next = effects.desktops.find(d => { const q = cell(d); return q.x === p.x + way.x && q.y === p.y + way.y; });
    const far = Math.min(1, Math.abs(way.x ? offset.x : offset.y)) * (next ? 1 : 0.15);       // at the end of the row they give a little
    for (const w of effects.stackingOrder) {
        if (w === moving || !mine(w, screen))
            continue;
        const here = w.isOnDesktop(old), there = !!next && w.isOnDesktop(next), s = step(w.screen, way);
        if (here && !there) hold(w, { x: -s.x * far, y: -s.y * far });
        else if (there && !here && s.free) hold(w, { x: s.x * (1 - far), y: s.y * (1 - far) });
        else if (!here && w.plectrumGlide && w.plectrumGlide.held) stop(w);                     // the other neighbour: the fingers turned round
    }
}
function letGo(old) {
    for (const w of swiped) {
        const g = w.plectrumGlide;
        if (!g || !g.held) continue;
        const home = Math.abs(g.to.x) + Math.abs(g.to.y) < 1 ? null : g.to, s = w.screen.geometry;
        if (w.onCurrentDesktop) { if (home) go(w, home, zero, come, 0); else stop(w); }
        else if (home) go(w, home, { x: Math.sign(home.x) * s.width * 1.04, y: Math.sign(home.y) * s.height * 1.04 }, out, 0);
        else stop(w);
    }
    swiped = [];
}
if (effects.desktopChanging) effects.desktopChanging.connect(swipe);
if (effects.desktopChangingCancelled) effects.desktopChangingCancelled.connect(letGo);
effects.desktopChanged.connect(() => { for (const w of swiped) if (w.plectrumGlide && w.plectrumGlide.held) stop(w); swiped = []; });

effects.windowClosed.connect(stop);
effect.animationEnded.connect(w => {        // KWin does not say which one ended
    thaw(w);
    const g = w.plectrumGlide;
    if (g && !g.held && !g.turn && Date.now() >= g.start + g.time - 4) delete w.plectrumGlide;
});
effect.isActiveFullScreenEffectChanged.connect(() => {
    const on = effect.isActiveFullScreenEffect ? true : null;
    for (const w of effects.stackingOrder) { w.setData(Effect.WindowForceBlurRole, on); w.setData(Effect.WindowForceBackgroundContrastRole, on); }
});
