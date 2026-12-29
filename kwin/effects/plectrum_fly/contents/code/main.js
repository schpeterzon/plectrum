// SPDX-License-Identifier: GPL-2.0-or-later
"use strict";

// A minimised window flies into its place in the taskbar on a curve, and back out of it with a little too much swing.
// It can turn round halfway: what you pressed last always wins.
const there = 420, back = 550;      // Task.qml lets the circle bounce at 380 of these 420 ms
const bump = 43;                    // QEasingCurve.SineCurve: up and down again
const by = (x, y) => ({ value1: x, value2: y });

function place(w) {                 // from the window's own middle to the circle's, and how small it has to get
    const i = w.iconGeometry, g = w.geometry;
    if (effects.hasActiveFullScreenEffect || !i || i.width <= 0 || i.height <= 0 || !w.onCurrentDesktop || !w.onCurrentActivity)
        return null;
    return { x: i.x + i.width / 2 - g.x - g.width / 2, y: i.y + i.height / 2 - g.y - g.height / 2,
             k: Math.max(0.02, Math.min(1, i.width / g.width, i.height / g.height)) };
}
// It is solid nearly all the way and only fades where it meets the circle.
function fade(w, wait, out) {
    unfade(w);
    const how = { type: Effect.Opacity, to: out ? 0 : 1 };
    if (!out) how.from = 0;         // with a `from`, KWin does not wait
    w.plectrumFade = animate({
        window: w, delay: Math.max(0, wait), duration: animationTime(80), curve: QEasingCurve.Linear, keepAlive: false, animations: [how]
    });
}
function unfade(w) { if (w.plectrumFade) { cancel(w.plectrumFade); delete w.plectrumFade; } }

function fly(w) {
    const p = place(w), away = w.minimized, f = w.plectrumFlight;
    if (f) {
        if (f.away === away)
            return;
        const now = Date.now();
        f.gone = Math.max(0, Math.min(f.time, f.gone + f.way * (now - f.since)));
        f.since = now;
        if (redirect(f.ids, f.way > 0 ? Effect.Backward : Effect.Forward)) {
            f.way = -f.way; f.away = away;
            unfade(w);
            if (away) fade(w, (f.way > 0 ? f.time - f.gone : f.gone) - animationTime(80), true);
            return;
        }
        cancel(f.ids);
        delete w.plectrumFlight;
    }
    unfade(w);
    if (!p)
        return;
    const time = animationTime(away ? there : back);
    w.setData(Effect.WindowForceBlurRole, true);
    const ids = animate({
        window: w, duration: time, curve: away ? QEasingCurve.InOutCubic : QEasingCurve.OutCubic, keepAlive: false,
        animations: away ? [
            { type: Effect.Translation, from: by(0, 0), to: by(p.x, 0) },
            { type: Effect.Translation, from: by(0, 0), to: by(0, p.y), curve: QEasingCurve.InQuad },
            { type: Effect.Scale, from: 1, to: p.k }
        ] : [
            { type: Effect.Translation, from: by(p.x, 0), to: by(0, 0), curve: QEasingCurve.OutExpo },
            // a third with KWin's OutBack, the rest with OutCubic: the same curve, only it swings less far past the end
            { type: Effect.Translation, from: by(0, p.y * 0.35), to: by(0, 0), curve: QEasingCurve.OutBack },
            { type: Effect.Translation, from: by(0, p.y * 0.65), to: by(0, 0) },
            { type: Effect.Scale, from: p.k, to: 1 },
            { type: Effect.Scale, from: 1, to: 1.02, curve: bump }
        ]
    });
    w.plectrumFlight = { ids: ids, away: away, way: 1, gone: 0, since: Date.now(), time: time };
    fade(w, away ? time - animationTime(80) : 0, away);
}
function hook(w) { w.minimizedChanged.connect(() => fly(w)); }
effects.stackingOrder.forEach(hook);
effects.windowAdded.connect(hook);
effect.animationEnded.connect(w => {        // KWin does not say which one ended
    const f = w.plectrumFlight, gone = f ? f.gone + f.way * (Date.now() - f.since) : 0;
    if (!f || (f.way > 0 ? gone < f.time - 4 : gone > 4))
        return;
    delete w.plectrumFlight;
    w.setData(Effect.WindowForceBlurRole, null);
});
