import QtQuick

// Colours, type and pictures for everything Plectrum draws. `skin` is what band/skin.py made of the current skin.
QtObject {
    property var skin: null
    readonly property var base: ({ h: 0.7083, accent: "#ff66ab", text: "#ffffff", dim: "#b4aace", b6: "#18171c", b5: "#25222a", b4: "#312e38", b3: "#403c49", b2: "#524c5d",
        deep: "#1e1641", mid: "#3c2a79", warm: "#752f95", head: "#2f284d", head2: "#443162", combo: ["#ff66ab", "#66ccff", "#b3ff66", "#ffcc22"] })
    readonly property var c: skin ? skin.colours : base
    readonly property var menu: skin ? skin.menu : ["#6644cc", "#eeaa00", "#a5cc00", "#0086c9", "#ee3399"]
    readonly property bool custom: !!skin && skin.custom
    readonly property string font: "Quicksand"
    readonly property FontLoader _round: FontLoader { source: Qt.resolvedUrl("fonts/Fredoka-Variable.ttf") }
    readonly property string round: _round.name
    readonly property var words: Qt.locale("en_GB")     // for the names of days and months: Plectrum is in English, whatever the system's region

    function pic(key) { return skin && skin.images[key] || null; }
    function combo(i) { return c.combo[((i % c.combo.length) + c.combo.length) % c.combo.length]; }
    // a strong but not blinding version, for surfaces with white text on them
    function deepen(colour, l) { const q = Qt.color(colour); return Qt.hsla(Math.max(0, q.hslHue), Math.min(q.hslSaturation, 0.6), l, 1); }
}
