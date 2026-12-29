// SPDX-License-Identifier: GPL-2.0-or-later
"use strict";

// Popups grow out of what you clicked and shrink back into it. Going from one to the next, the same box slides over and
// changes shape. Menus unfold from the pointer. It stands in for two of KWin's effects, Fading Popups and Sliding Popups,
// so it also does what is left of their work: tooltips, KRunner, panels that hide and the on-screen keyboard.
const grow = 420, shrink = 260, unfold = 340;
const linked = 160;                 // a popup that closes this close to another one's opening makes way for it
const tiny = 0.1;                   // how big a popup is while it is still in its icon
const bump = 43;                    // QEasingCurve.SineCurve: up and down again
const by = (x, y) => ({ value1: x, value2: y });
const out = p => 1 - Math.pow(1 - p, 3), inOut = p => p < .5 ? 4 * p * p * p : 1 - Math.pow(2 - 2 * p, 3) / 2;
// The lock screen, the logout screen and the splash come and go by themselves.
const skip = ["ksmserver", "ksmserver-logout-greeter", "kscreenlocker_greet", "ksplashqml"];

function kind(w) {
    const name = w.windowClass.split(" ");
    if (name.some(c => skip.indexOf(c) >= 0))
        return "";
    if (w.appletPopup)
        return "box";
    if (name[0] === "krunner")
        return "top";
    if (w === effects.inputPanel || w.inputMethod)
        return "bottom";
    if (w.tooltip || w.outline)
        return "fade";
    if (w.popupWindow)
        return "menu";
    if (w.dock || w.notification || w.criticalNotification || (w.managed && name[0] === "plasmashell" && name[1] === "plasmashell"))
        return "";                  // Plectrum's own small windows move by themselves
    return w.splash || w.toolbar || w.onScreenDisplay || (!w.managed && !w.utility) ? "fade" : "";
}
function roles(w, on) {
    w.setData(Effect.WindowForceBlurRole, on);
    if (Effect.WindowForceBackgroundContrastRole !== undefined)
        w.setData(Effect.WindowForceBackgroundContrastRole, on);
}
function rect(g) { return { x: g.x + g.width / 2, y: g.y + g.height / 2, w: g.width, h: g.height }; }     // x and y are its middle
function mix(a, b, k) { return { x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, w: a.w + (b.w - a.w) * k, h: a.h + (b.h - a.h) * k }; }
function drop(w, key) { if (w[key]) { cancel(w[key].ids); delete w[key]; } }

// KWin does not say where an animation is, so every one here is written down with its start, and `now` works it out.
function part(m) { return m.time <= 0 ? 1 : Math.max(0, Math.min(1, (Date.now() - m.since) / m.time)); }
function now(w) { const m = w.plectrumBox; return m ? mix(m.a, m.b, m.ease(part(m))) : rect(w.geometry); }
function seen(w) { const m = w.plectrumFade; return m ? m.a + (m.b - m.a) * part(m) : 1; }

// Moves a window's picture from one rectangle to another.
function move(w, a, b, ms, ease, swing) {
    const g = rect(w.geometry), time = animationTime(ms), old = w.plectrumBox;
    const curve = ease === out ? QEasingCurve.OutCubic : QEasingCurve.InOutCubic;
    const list = [
        { type: Effect.Translation, from: by(a.x - g.x, a.y - g.y), to: by(b.x - g.x, b.y - g.y) },
        { type: Effect.Scale, from: by(a.w / g.w, a.h / g.h), to: by(b.w / g.w, b.h / g.h) }
    ];
    if (swing) {                    // a little further than it has to go, and back
        list.push({ type: Effect.Translation, from: by(0, 0), to: by((b.x - a.x) * .025, (b.y - a.y) * .025), curve: bump });
        list.push({ type: Effect.Scale, from: 1, to: 1.018, curve: bump });
    }
    roles(w, true);
    w.plectrumBox = { a: a, b: b, ease: ease, time: time, since: Date.now(),
                      ids: animate({ window: w, duration: time, curve: curve, animations: list }) };
    if (old) cancel(old.ids);       // only now: a closed window is gone the moment nothing moves it any more
}
function fade(w, a, b, ms, wait) {
    const time = animationTime(ms), rest = animationTime(wait || 0), old = w.plectrumFade;
    const how = { type: Effect.Opacity, to: b };
    if (!rest || a !== 1) how.from = a;                 // with a `from`, KWin does not wait
    w.plectrumFade = { a: a, b: b, time: time, since: Date.now() + (how.from === undefined ? rest : 0),
                       ids: animate({ window: w, delay: rest, duration: time, curve: QEasingCurve.Linear, animations: [how] }) };
    if (old) cancel(old.ids);
}

// Where a popup comes from: the pointer if it is on a panel, else the middle of the side that faces the panel.
function root(w) {
    const g = w.geometry, c = effects.cursorPos, m = rect(g);
    const docks = effects.stackingOrder.filter(d => d.dock && d.visible).map(d => d.geometry);
    const over = docks.find(d => c.x >= d.x && c.x < d.x + d.width && c.y >= d.y && c.y < d.y + d.height);
    if (over)
        return over.width >= over.height ? { x: c.x, y: over.y + over.height / 2 } : { x: over.x + over.width / 2, y: c.y };
    let best = null, least = 1e9;
    docks.forEach(d => {
        const p = d.width >= d.height ? { x: Math.max(d.x, Math.min(d.x + d.width, m.x)), y: d.y + d.height / 2 }
                                      : { x: d.x + d.width / 2, y: Math.max(d.y, Math.min(d.y + d.height, m.y)) };
        const far = Math.max(Math.abs(p.x - m.x) - g.width / 2, Math.abs(p.y - m.y) - g.height / 2);
        if (far < least) { least = far; best = p; }
    });
    return best && least < 90 ? best : m;               // one that belongs to no panel grows out of its own middle
}
function small(w) { const r = w.plectrumRoot || (w.plectrumRoot = root(w)), g = w.geometry; return { x: r.x + (g.x + g.width / 2 - r.x) * tiny, y: r.y + (g.y + g.height / 2 - r.y) * tiny, w: g.width * tiny, h: g.height * tiny }; }

let last = null, opened = 0, gone = null, left = 0;     // the last popup that came and the last one that went

// The old popup and the new one are the same box for a moment: both cover the same place all the way over.
function hand(old, w) {
    const a = now(old), b = rect(w.geometry);
    w.plectrumRoot = root(w);
    move(old, a, b, grow, out, true);
    fade(old, seen(old), 0, 120, 110);
    move(w, a, b, grow, out, true);
    fade(w, 0, 1, 150);
}
function boxIn(w) {
    last = w; opened = Date.now();
    if (gone && opened - left < animationTime(linked) && !gone.plectrumHanded && gone.plectrumBox) {
        const old = gone;
        gone = null;
        hand(old, w);
        return;
    }
    move(w, small(w), rect(w.geometry), grow, out, true);
    fade(w, 0, 1, 80);
}
function boxOut(w) {
    const next = last && last !== w && !last.deleted && Date.now() - opened < animationTime(linked) ? last : null;
    if (last === w) last = null;
    if (next) {
        w.plectrumHanded = true;
        hand(w, next);
        return;
    }
    gone = w; left = Date.now();
    move(w, now(w), small(w), shrink, inOut, false);
    fade(w, seen(w), 0, 100, seen(w) < 1 ? 0 : 160);
}

// A menu opens from the corner the pointer is at. A list under a box, with the pointer somewhere above it, just rolls down.
function menuIn(w) {
    const g = w.geometry, c = effects.cursorPos, near = 24;
    fade(w, 0, 1, 70);
    if (g.height < 60)
        return;
    const l = Math.abs(c.x - g.x), r = Math.abs(c.x - g.x - g.width);
    const t = Math.abs(c.y - g.y), b = Math.abs(c.y - g.y - g.height);
    const side = Math.min(l, r) <= near && Math.min(t, b) <= near * 2 ? (l <= r ? Effect.Left : Effect.Right) : 0;
    const from = (c.y > g.y + g.height / 2 ? Effect.Bottom : Effect.Top) | side;
    roles(w, true);
    w.plectrumClip = { time: animationTime(unfold), since: Date.now(), ids: animate({
        window: w, duration: animationTime(unfold), curve: QEasingCurve.OutQuart, keepAlive: false,
        animations: [{ type: Effect.Clip, sourceAnchor: from, targetAnchor: from, from: by(side ? .3 : 1, .08), to: by(1, 1) }]
    }) };
}

// Things that live at an edge of the screen slide in and out over it, and turn round where they are.
function slide(w, away, edge) {
    const g = w.geometry, s = w.screen.geometry, old = w.plectrumSlide;
    const d = edge === "top" ? by(0, s.y - g.y - g.height) : edge === "bottom" ? by(0, s.y + s.height - g.y)
            : edge === "left" ? by(s.x - g.x - g.width, 0) : by(s.x + s.width - g.x, 0);
    const k = old ? old.a + (old.b - old.a) * (old.b ? inOut : out)(part(old)) : away ? 0 : 1, to = away ? 1 : 0;
    const time = animationTime(away ? 240 : 320);
    roles(w, true);
    w.plectrumSlide = { a: k, b: to, time: time, since: Date.now(), ids: animate({
        window: w, duration: time, curve: away ? QEasingCurve.InOutCubic : QEasingCurve.OutCubic,
        animations: [
            { type: Effect.Translation, from: by(d.value1 * k, d.value2 * k), to: by(d.value1 * to, d.value2 * to) },
            { type: Effect.Clip, from: by(1, 1), to: by(1, 1) }     // never onto the screen next door
        ]
    }) };
    if (old) cancel(old.ids);
}
function edge(w) {
    const g = w.geometry, s = w.screen.geometry;
    if (g.width >= g.height)
        return g.y + g.height / 2 < s.y + s.height / 2 ? "top" : "bottom";
    return g.x + g.width / 2 < s.x + s.width / 2 ? "left" : "right";
}

function come(w) {
    const k = kind(w);
    if (!k || effects.hasActiveFullScreenEffect || !w.visible || !effect.grab(w, Effect.WindowAddedGrabRole))
        return;
    if (k === "box") boxIn(w);
    else if (k === "menu") menuIn(w);
    else if (k === "fade") fade(w, 0, 1, 130);
    else slide(w, false, k);
}
function go(w) {
    const k = kind(w);
    if (!k || effects.hasActiveFullScreenEffect || !w.visible || w.skipsCloseAnimation || !effect.grab(w, Effect.WindowClosedGrabRole)) {
        if (w === last) last = null;
        return;
    }
    if (k === "box") boxOut(w);
    else if (k === "menu") fade(w, seen(w), 0, 120);
    else if (k === "fade") fade(w, seen(w), 0, w.outline ? 60 : 200);
    else slide(w, true, k);
}
function hook(w) {
    if (w.dock || kind(w) === "bottom" || kind(w) === "top")
        w.windowHiddenChanged.connect(() => {
            if (!effects.hasActiveFullScreenEffect && w.onCurrentDesktop && !w.minimized)
                slide(w, !w.visible, w.dock ? edge(w) : kind(w));
        });
}
effects.stackingOrder.forEach(hook);
effects.windowAdded.connect(w => { hook(w); come(w); });
effects.windowClosed.connect(go);
effects.windowDataChanged.connect((w, role) => {
    if ((role === Effect.WindowAddedGrabRole || role === Effect.WindowClosedGrabRole) && effect.isGrabbed(w, role)) {
        ["plectrumBox", "plectrumFade", "plectrumClip", "plectrumSlide"].forEach(k => drop(w, k));
        roles(w, null);
    }
});
effect.animationEnded.connect(w => {                    // KWin does not say which one ended
    let left = false;
    ["plectrumBox", "plectrumFade", "plectrumClip", "plectrumSlide"].forEach(k => {
        if (w[k] && Date.now() - w[k].since >= w[k].time - 4) delete w[k];
        else if (w[k]) left = true;
    });
    if (!left && !w.deleted) roles(w, null);
});
