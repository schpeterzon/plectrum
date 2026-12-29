// SPDX-License-Identifier: GPL-2.0-or-later
"use strict";

// Windows spring up into place, and drop away when they close. Dialogs do the same, only less.
const skip = ["ksmserver", "ksmserver-logout-greeter", "ksplashqml", "plasmashell", "org.kde.plasmashell", "spectacle", "org.kde.spectacle", "krunner", "org.kde.krunner"];
const inTime = animationTime(340), outTime = animationTime(200);

function ours(w) {
    if (effects.hasActiveFullScreenEffect || (w.deleted && w.skipsCloseAnimation))
        return false;
    if (w.desktopWindow || w.dock || w.outline || w.lockScreen || w.popupWindow || w.tooltip || w.notification || w.criticalNotification || w.onScreenDisplay || w.splash)
        return false;
    if (!w.windowClass.trim() || w.windowClass.split(" ").some(c => skip.indexOf(c) >= 0))
        return false;               // no name at all: a window of KWin's own, like the one for Alt+Tab
    return w.hasDecoration || (w.managed && (w.normalWindow || w.dialog));
}
function roles(w, on) {
    w.setData(Effect.WindowForceBackgroundContrastRole, on);
    w.setData(Effect.WindowForceBlurRole, on);
}
// The app menu and the search bar are windows over the whole screen. What is in them moves by itself; the blur behind
// them would still come and go in one frame, so they fade.
function sheet(w) {
    return w.normalWindow && w.windowClass.split(" ").some(c => c === "plasmashell" || c === "org.kde.plasmashell")
        && !effects.hasActiveFullScreenEffect && w.width >= w.screen.geometry.width && w.height >= w.screen.geometry.height;
}
effects.windowAdded.connect(w => {
    if (!sheet(w) || effect.isGrabbed(w, Effect.WindowAddedGrabRole))
        return;
    roles(w, true);
    w.plectrumIn = animate({ window: w, duration: animationTime(170), curve: QEasingCurve.OutQuad, animations: [{ type: Effect.Opacity, from: 0, to: 1 }] });
});
effects.windowClosed.connect(w => {
    if (!sheet(w) || effect.isGrabbed(w, Effect.WindowClosedGrabRole))
        return;
    if (w.plectrumIn) { cancel(w.plectrumIn); delete w.plectrumIn; }
    roles(w, true);
    w.plectrumOut = animate({ window: w, duration: animationTime(170), curve: QEasingCurve.InOutQuad, animations: [{ type: Effect.Opacity, to: 0 }] });
});
effects.windowAdded.connect(w => {
    if (!ours(w) || !w.visible || effect.isGrabbed(w, Effect.WindowAddedGrabRole))
        return;
    const k = w.dialog || w.modal || w.transient ? 0.5 : 1;
    roles(w, true);
    w.plectrumIn = animate({
        window: w, duration: inTime, curve: QEasingCurve.OutBack,
        animations: [
            { type: Effect.Scale, from: 1 - 0.12 * k, to: 1 },
            { type: Effect.Translation, from: { value1: 0, value2: 46 * k }, to: { value1: 0, value2: 0 } },
            { type: Effect.Opacity, from: 0, to: 1, curve: QEasingCurve.OutCubic }
        ]
    });
});
effects.windowClosed.connect(w => {
    if (!ours(w) || effect.isGrabbed(w, Effect.WindowClosedGrabRole))
        return;
    if (w.plectrumIn) { cancel(w.plectrumIn); delete w.plectrumIn; }
    const k = w.dialog || w.modal || w.transient ? 0.5 : 1;
    roles(w, true);
    w.plectrumOut = animate({
        window: w, duration: outTime, curve: QEasingCurve.InQuad,
        animations: [
            { type: Effect.Scale, to: 1 - 0.08 * k },
            { type: Effect.Translation, to: { value1: 0, value2: 60 * k } },
            { type: Effect.Opacity, to: 0 }
        ]
    });
});
// Grabbing a window by its title lifts it a little, like picking up a card; letting go drops it back with a bounce.
// The lift is a few pixels whatever the size, so the spot under the pointer barely moves.
function settle(w, key) { if (w[key]) { cancel(w[key]); delete w[key]; } }
function lift(w) {
    if (!w.move || !ours(w))
        return;
    if (w.plectrumIn) { settle(w, "plectrumIn"); roles(w, null); }
    settle(w, "plectrumDrop");
    w.plectrumLift = 1 + Math.min(0.025, 14 / Math.max(w.width, w.height, 1));
    w.plectrumHold = set({
        window: w, duration: animationTime(150), curve: QEasingCurve.OutCubic,
        animations: [{ type: Effect.Scale, to: w.plectrumLift }]
    });
}
function drop(w) {
    if (!w.plectrumHold)
        return;
    settle(w, "plectrumHold");
    w.plectrumDrop = animate({
        window: w, duration: animationTime(320), curve: QEasingCurve.OutBack,
        animations: [{ type: Effect.Scale, from: w.plectrumLift, to: 1 }]
    });
}
// A window that jumps to a new place, because you snapped it with the keyboard say, glides there and lands with a small
// bounce. KWin's own effects do maximising and full screen, and Wobbly Windows does a window you let go of.
const landTime = animationTime(320), bump = 43;         // QEasingCurve.SineCurve: up and down again
function middle(g) { return { x: g.x + g.width / 2, y: g.y + g.height / 2, w: g.width, h: g.height }; }
function still(w) { w.plectrumStill = Date.now(); if (w.plectrumLand) { cancel(w.plectrumLand.ids); delete w.plectrumLand; roles(w, null); } }
function land(w, before) {
    const on = w.plectrumLand, g = w.geometry, t = Date.now();
    if (w.move || w.resize || w.fullScreen || !w.visible || !ours(w) || w.plectrumIn || t - (w.plectrumStill || 0) < 400)
        return;
    if (!on && Math.max(Math.abs(g.width - before.width), Math.abs(g.height - before.height), Math.abs(g.x - before.x), Math.abs(g.y - before.y)) < 40)
        return;
    let a = middle(before);
    if (on) {                                           // still on its way to somewhere else: go on from where it is now
        const k = 1 - Math.pow(1 - Math.min(1, (t - on.since) / Math.max(1, landTime)), 3);
        a = { x: on.a.x + (a.x - on.a.x) * k, y: on.a.y + (a.y - on.a.y) * k, w: on.a.w + (a.w - on.a.w) * k, h: on.a.h + (a.h - on.a.h) * k };
        cancel(on.ids);
    }
    const b = middle(g);
    roles(w, true);
    w.plectrumLand = { a: a, since: t, ids: animate({
        window: w, duration: landTime, curve: QEasingCurve.OutCubic, keepAlive: false,
        animations: [
            { type: Effect.Translation, from: { value1: a.x - b.x, value2: a.y - b.y }, to: { value1: 0, value2: 0 } },
            { type: Effect.Scale, from: { value1: a.w / b.w, value2: a.h / b.h }, to: { value1: 1, value2: 1 } },
            { type: Effect.Scale, from: 1, to: 1.016, curve: bump }
        ]
    }) };
}
// The loading screen and the lock screen leave the circle where the desktop has it. When they are gone the panel drops in,
// and after unlocking the windows come back.
const arriveTime = animationTime(760);
function arrive(windows) {
    if (effects.hasActiveFullScreenEffect) return;
    effects.stackingOrder.forEach(w => {
        if (!w.visible || w.deleted || w.minimized) return;
        if (w.dock) {
            const s = w.screen.geometry, wide = w.width >= w.height;
            const dx = wide ? 0 : w.x + w.width / 2 < s.x + s.width / 2 ? -w.width : w.width;
            const dy = !wide ? 0 : w.y + w.height / 2 < s.y + s.height / 2 ? -w.height : w.height;
            animate({ window: w, duration: arriveTime, curve: QEasingCurve.OutBack, animations: [{ type: Effect.Translation, from: { value1: dx * 1.4, value2: dy * 1.4 }, to: { value1: 0, value2: 0 } }] });
        } else if (windows && ours(w)) {
            settle(w, "plectrumIn");
            roles(w, true);
            animate({ window: w, duration: animationTime(420), curve: QEasingCurve.OutCubic, animations: [{ type: Effect.Opacity, from: 0, to: 1 }, { type: Effect.Scale, from: 0.96, to: 1 }] });
        }
    });
}
effects.windowClosed.connect(w => { if (w.windowClass.indexOf("ksplashqml") >= 0) arrive(false); });
if (effects.screenLockingChanged) effects.screenLockingChanged.connect(locked => { if (!locked) arrive(true); });

function hook(w) {
    if (w.plectrumHooked || !w.windowStartUserMovedResized)     // older KWin: no lift, everything else still works
        return;
    w.plectrumHooked = true;
    w.windowStartUserMovedResized.connect(() => { still(w); lift(w); });
    w.windowFinishUserMovedResized.connect(() => { if (effects.isEffectLoaded("wobblywindows")) still(w); drop(w); });
    w.windowMaximizedStateAboutToChange.connect(() => still(w));
    w.windowFullScreenChanged.connect(() => still(w));
    w.windowFrameGeometryChanged.connect((v, before) => land(w, before));
}
effects.stackingOrder.forEach(hook);
effects.windowAdded.connect(hook);
effects.windowDataChanged.connect((w, role) => {
    const key = role === Effect.WindowAddedGrabRole ? "plectrumIn" : role === Effect.WindowClosedGrabRole ? "plectrumOut" : "";
    if (key && w[key] && effect.isGrabbed(w, role)) { cancel(w[key]); delete w[key]; roles(w, null); }
});
effect.animationEnded.connect(w => {
    if (w.plectrumLand && Date.now() - w.plectrumLand.since >= landTime - 4) delete w.plectrumLand;
    roles(w, null);
});

// The Flashlight mod: everything but the window you are using goes dark. (osu!'s Flashlight follows the pointer;
// a desktop needs to see what it is working on, so here the light is the active window.)
let flashlight = false;
const dimTime = animationTime(260), dark = 0.25;
function lit(w) {
    return !flashlight || w === effects.activeWindow || !(w.desktopWindow || (ours(w) && !w.deleted));
}
function shine(w) {
    if (lit(w) && w.plectrumDim) {
        cancel(w.plectrumDim);
        delete w.plectrumDim;
        animate({ window: w, duration: dimTime, curve: QEasingCurve.OutCubic, animations: [{ type: Effect.Brightness, from: dark, to: 1 }] });
    } else if (!lit(w) && !w.plectrumDim) {
        w.plectrumDim = set({ window: w, duration: dimTime, curve: QEasingCurve.OutCubic, keepAlive: false, animations: [{ type: Effect.Brightness, to: dark }] });
    }
}
function shineAll() { effects.stackingOrder.forEach(shine); }
// A new skin: KDE recolours every window and the panel in one frame. apply.sh says "hold" before it does and "go" once
// the desktop has changed too, so the old picture of each window stays until then and fades into the new one.
let wave = null, held = [];
const fadeTime = animationTime(700), holdMost = 4000;
function hold() {
    letGo();
    if (effects.hasActiveFullScreenEffect) return;
    effects.stackingOrder.forEach(w => {
        if (!w.visible || w.deleted || w.minimized || !(w.dock || ours(w))) return;
        const ids = animate({ window: w, duration: fadeTime, curve: QEasingCurve.OutCubic, keepAlive: false, animations: [{ type: Effect.CrossFadePrevious, from: 0, to: 1 }] });
        if (freezeInTime(ids, 0)) held.push({ w: w, ids: ids });
    });
    // there are no timers here: something that does nothing, for as long as an apply.sh that never comes back may take
    const back = effects.stackingOrder.find(w => w.desktopWindow);
    if (back && held.length) { back.plectrumWait = Date.now(); animate({ window: back, duration: holdMost, animations: [{ type: Effect.Opacity, from: 1, to: 1 }] }); }
}
function letGo() {
    held.forEach(h => { if (!h.w.deleted) freezeInTime(h.ids, -1); });
    held = [];
}
effect.animationEnded.connect(w => { if (w.plectrumWait && Date.now() - w.plectrumWait >= holdMost - 50) { delete w.plectrumWait; letGo(); } });

function readSettings() {
    flashlight = effect.readConfig("Flashlight", false) === true || String(effect.readConfig("Flashlight", false)) === "true";
    shineAll();
    const now = String(effect.readConfig("Wave", "") || ""), was = wave;
    wave = now;
    if (was === null || was === now) return;            // the first look, or some other setting
    if (now.indexOf("hold") === 0) hold(); else letGo();
}
effect.configChanged.connect(readSettings);
effects.windowActivated.connect(shineAll);
effects.windowAdded.connect(shine);
effects.windowClosed.connect(w => { if (w.plectrumDim) { cancel(w.plectrumDim); delete w.plectrumDim; } });
readSettings();
