import QtQuick

// Colours and type for everything Plectrum draws.
QtObject {
    property string finish: "auto"      // "auto" follows the colour scheme

    readonly property var finishes: ({
        "sunburst": { ink: "#12080e", ink2: "#20101a", ink3: "#341926", cream: "#ffefd2", dim: "#c7a79b",
                      core: "#8f2f1d", mid: "#431424", dot: "#ff8a3c",
                      strings: ["#ef4030", "#ff7633", "#ffb12f", "#ffe3a8", "#7fd6bd", "#38a9bd"] },
        "surf":     { ink: "#061417", ink2: "#0c2227", ink3: "#15353b", cream: "#f6f3df", dim: "#9dbcb7",
                      core: "#1f7a72", mid: "#0e3a44", dot: "#7fe3cb",
                      strings: ["#ff6b4a", "#ffa14d", "#ffd773", "#f6f3df", "#8fe3cf", "#3fb8c4"] },
        "midnight": { ink: "#090b1a", ink2: "#12162e", ink3: "#1f2549", cream: "#eef0ff", dim: "#a2a8cf",
                      core: "#3b3f9c", mid: "#1c1d52", dot: "#8f9bff",
                      strings: ["#ff5d73", "#ff9f6b", "#ffd98a", "#eef0ff", "#8ad0ff", "#6f7cff"] },
        "bubblegum": { ink: "#170a16", ink2: "#271229", ink3: "#3e1d42", cream: "#fff0f7", dim: "#d0a8c6",
                      core: "#b53c88", mid: "#4f1b5a", dot: "#ffa9d8",
                      strings: ["#ff4f7b", "#ff70b8", "#ffc46b", "#fff0f7", "#8fe6e0", "#a58bff"] }
    })
    readonly property SystemPalette _sys: SystemPalette { colorGroup: SystemPalette.Active }
    readonly property string _auto: Object.keys(finishes).find(f => Qt.colorEqual(_sys.highlight, finishes[f].strings[1])) || "sunburst"
    readonly property var now: finishes[finish] || finishes[_auto]
    readonly property color ink: now.ink
    readonly property color ink2: now.ink2
    readonly property color ink3: now.ink3
    readonly property color cream: now.cream
    readonly property color dim: now.dim
    readonly property var strings: now.strings      // low to high

    readonly property FontLoader _neon: FontLoader { source: Qt.resolvedUrl("fonts/Monoton-Regular.ttf") }
    readonly property FontLoader _sign: FontLoader { source: Qt.resolvedUrl("fonts/Righteous-Regular.ttf") }
    readonly property string neon: _neon.name
    readonly property string sign: _sign.name
}
