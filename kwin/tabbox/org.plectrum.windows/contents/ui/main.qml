// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kwin as KWin
import "shared"
import "shared/windows.js" as Windows

/*
 * Alt+Tab as osu!'s song select: every window is a row on the wheel, the picked one is the picture. KWin keeps the
 * list, the keys and the choice; this only draws them. Letting go of Alt closes the wheel, and the picture flies to
 * where the window really is, so this stays up a moment longer than KWin's own switchers (automaticallyHide).
 */
KWin.TabBoxSwitcher {
    id: box
    automaticallyHide: false

    property bool leaving: false
    property var told: ({})             // what the band knows: the names of the apps, and when and how long they were used
    property var seen: ({})             // when each window was last in front, as far as this has watched
    property var front: null
    property string answer: ""
    property var newer: null            // the skin, if it changed since KWin first read the file

    // KWin reads Worn.qml once and then keeps it, so the band is asked as well
    readonly property Worn worn: Worn { source: "../../../../../plectrum/Worn.qml" }
    readonly property Look look: Look { skin: box.newer ? box.newer.look : box.worn.look }
    readonly property QtObject link: QtObject {
        function sound(name, i) {
            noise.arguments = [name, i || 0];
            noise.call();
        }
    }
    readonly property KWin.DBusCall noise: KWin.DBusCall { service: "org.plectrum.Band"; path: "/org/plectrum/Band"; dbusInterface: "org.plectrum.Band"; method: "Sound" }
    readonly property KWin.DBusCall ask: KWin.DBusCall {
        service: "org.plectrum.Band"; path: "/org/plectrum/Band"; dbusInterface: "org.plectrum.Band"; method: "Windows"
        onFinished: reply => {
            try {
                const m = JSON.parse(reply[0]), skin = JSON.stringify(m.look);
                box.told = m.apps;
                if (skin !== box.answer) { box.answer = skin; box.newer = { look: m.look }; }
            } catch (e) {}      // an older band
        }
    }
    function idOf(w) { return Windows.idOf(w); }
    readonly property Connections eye: Connections {
        target: KWin.Workspace
        function onWindowActivated(w) {
            if (box.front) box.seen[box.front] = Date.now();
            box.front = w ? String(w.internalId) : null;
        }
    }
    readonly property Timer end: Timer { interval: 320; onTriggered: { box.leaving = false; box.visible = false; } }

    onAboutToShow: {
        end.stop();
        leaving = false;
        ask.arguments = [JSON.stringify([...new Set(KWin.Workspace.stackingOrder.filter(w => w.normalWindow || w.dialog).map(idOf))])];
        ask.call();
    }
    onAboutToHide: if (visible) { leaving = true; end.restart(); }

    Instantiator {
        active: box.visible
        delegate: Wheel { tab: box }
    }
}
