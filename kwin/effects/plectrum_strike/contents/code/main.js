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
    if (w.windowClass.split(" ").some(c => skip.indexOf(c) >= 0))
        return false;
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
function hook(w) {
    if (w.plectrumHooked || !w.windowStartUserMovedResized)     // older KWin: no lift, everything else still works
        return;
    w.plectrumHooked = true;
    w.windowStartUserMovedResized.connect(() => lift(w));
    w.windowFinishUserMovedResized.connect(() => drop(w));
}
effects.stackingOrder.forEach(hook);
effects.windowAdded.connect(hook);
effects.windowDataChanged.connect((w, role) => {
    const key = role === Effect.WindowAddedGrabRole ? "plectrumIn" : role === Effect.WindowClosedGrabRole ? "plectrumOut" : "";
    if (key && w[key] && effect.isGrabbed(w, role)) { cancel(w[key]); delete w[key]; roles(w, null); }
});
effect.animationEnded.connect(w => roles(w, null));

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
function readSettings() {
    flashlight = effect.readConfig("Flashlight", false) === true || String(effect.readConfig("Flashlight", false)) === "true";
    shineAll();
}
effect.configChanged.connect(readSettings);
effects.windowActivated.connect(shineAll);
effects.windowAdded.connect(shine);
effects.windowClosed.connect(w => { if (w.plectrumDim) { cancel(w.plectrumDim); delete w.plectrumDim; } });
readSettings();
