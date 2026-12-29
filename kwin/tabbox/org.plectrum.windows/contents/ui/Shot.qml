import QtQuick
import QtQuick.Effects
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami

// One window as the song's picture: sharp on the left, and blurred over the whole screen. Two of these take turns.
Item {
    id: shot
    property var view
    property var wid: null                      // the window's id in KWin, null: nothing to draw
    property var icon
    property bool blank: false                  // on X11 a minimised window has no picture
    property bool on: false
    property real show: 0
    property real fly: 0                        // 0: the picture in the list, 1: the window's real place
    property alias back: backdrop
    readonly property var client: thumb.client
    readonly property rect real: {
        const g = client ? client.frameGeometry : null;
        return g && g.width > 0 ? Qt.rect(g.x - view.at0.x, g.y - view.at0.y, g.width, g.height) : Qt.rect(0, 0, 1600, 1000);
    }
    readonly property rect rest: {
        const r = view.frame, s = Math.min(r.width / real.width, r.height / real.height, 1), w = real.width * s, h = real.height * s;
        return Qt.rect(r.x + (r.width - w) / 2, r.y + (r.height - h) / 2, w, h);
    }
    function mix(a, b) { return a + (b - a) * fly; }
    anchors.fill: parent
    visible: wid !== null && show > 0.001
    onOnChanged: { turn.stop(); turn.to = on ? 1 : 0; turn.start(); }
    NumberAnimation { id: turn; target: shot; property: "show"; duration: shot.on ? 300 * shot.view.calm : 220 * shot.view.calm; easing.type: Easing.OutCubic; onStopped: if (!shot.on && shot.show < 0.01) shot.wid = null }

    Item {
        id: holder
        x: shot.mix(shot.rest.x, shot.real.x); y: shot.mix(shot.rest.y, shot.real.y)
        width: shot.mix(shot.rest.width, shot.real.width); height: shot.mix(shot.rest.height, shot.real.height)
        opacity: shot.show
        scale: (1 + (1 - shot.show) * 0.05) * (shot.view.leaving ? 1 : 0.9 + shot.view.inn * 0.1)
        Kirigami.ShadowedRectangle {        // under the picture, for a glow in the accent colour. A window has its own shadow when it is big
            anchors.fill: parent
            opacity: 1 - shot.fly
            radius: 12 * shot.view.u
            color: shot.view.look.c.b5
            shadow { size: 46 * shot.view.u; color: "#a0000000"; yOffset: 10 * shot.view.u }
        }
        Kirigami.Icon { anchors.centerIn: parent; visible: shot.blank; width: Math.min(parent.width, parent.height) * 0.4; height: width; source: shot.icon || ""; animated: false }
        KWin.WindowThumbnail { id: thumb; anchors.fill: parent; wId: shot.wid !== null ? shot.wid : "" }
    }
    // a small copy, blurred small and drawn big: the same picture for a fraction of the work
    ShaderEffectSource { id: small; sourceItem: shot.wid !== null ? thumb : null; textureSize: Qt.size(256, Math.max(16, Math.round(256 * shot.real.height / shot.real.width))); width: 256; height: textureSize.height; visible: false; smooth: true }
    MultiEffect {
        id: backdrop
        parent: shot.view.behind
        source: small
        width: small.width; height: small.height
        anchors.centerIn: parent
        scale: Math.max(shot.view.width / width, shot.view.height / height) * 1.14
        visible: shot.visible && !shot.blank
        opacity: shot.show
        autoPaddingEnabled: false
        blurEnabled: true; blur: 1; blurMax: 20
        saturation: 0.15
        z: shot.on ? 1 : 0
    }
}
