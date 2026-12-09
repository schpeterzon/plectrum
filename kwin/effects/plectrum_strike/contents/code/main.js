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
effects.windowDataChanged.connect((w, role) => {
    const key = role === Effect.WindowAddedGrabRole ? "plectrumIn" : role === Effect.WindowClosedGrabRole ? "plectrumOut" : "";
    if (key && w[key] && effect.isGrabbed(w, role)) { cancel(w[key]); delete w[key]; roles(w, null); }
});
effect.animationEnded.connect(w => roles(w, null));
