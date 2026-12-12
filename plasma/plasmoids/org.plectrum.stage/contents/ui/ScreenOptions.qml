import QtQuick
import "shared"

// What one screen shows and how. In the panel you get by right-clicking a screen, and in the settings for every screen.
// `conf` holds that screen's settings; `put` changes one.
Column {
    id: opts
    property var ui                         // look, link, u (the panel around it)
    property var conf: ({})
    property var roles: []
    property string role: ""
    property var skins: []
    property bool movable: true             // offer "Move things on this screen" (only on the screen itself)
    signal put(string key, var value)
    signal move

    spacing: 8 * ui.u
    Chips { ui: opts.ui; text: "Shows"; value: opts.role; options: opts.roles; onPick: v => opts.put("role", v) }
    Pill { ui: opts.ui; icon: "move"; text: "Move things on this screen"; visible: opts.movable && ["visualiser", "results", "clock", "playing", "board"].indexOf(opts.role) >= 0; onClicked: opts.move() }
    Pill { ui: opts.ui; icon: "undo"; text: "Put things back where they were"; tone: 1; visible: !opts.movable && (opts.conf.layout || "{}") !== "{}"; onClicked: opts.put("layout", "{}") }

    Column {
        width: parent.width
        spacing: 8 * opts.ui.u
        visible: opts.role === "visualiser"
        Chips {
            ui: opts.ui; text: "Style"; value: opts.conf.vis || "bars"
            options: [["bars", "Bars"], ["ring", "Ring round the song"], ["wave", "Waveform"], ["fountain", "Kiai fountain"], ["mania", "Mania lanes"], ["judge", "Judgements"]]
            onPick: v => opts.put("vis", v)
        }
        Slide { ui: opts.ui; visible: (opts.conf.vis || "bars") === "bars"; text: "Bars"; from: 24; to: 200; step: 8; value: opts.conf.visCount ?? 200; onMoved: v => opts.put("visCount", v) }
        Slide { ui: opts.ui; visible: (opts.conf.vis || "bars") === "bars"; text: "Height"; from: 0.15; to: 0.8; step: 0.05; value: opts.conf.visHeight ?? 0.42; shown: v => Math.round(v * 100) + "%"; onMoved: v => opts.put("visHeight", v) }
        Toggle { ui: opts.ui; visible: (opts.conf.vis || "bars") === "bars"; text: "Mirrored"; hint: "A second row hangs down from the middle"; on: !!opts.conf.visMirror; onFlip: v => opts.put("visMirror", v) }
        Chips { ui: opts.ui; visible: opts.conf.vis === "mania"; text: "Keys"; value: opts.conf.maniaKeys ?? 4; options: [[4, "4K"], [7, "7K"]]; onPick: v => opts.put("maniaKeys", v) }
        Text {
            width: parent.width
            visible: opts.conf.vis === "mania" || opts.conf.vis === "judge"
            text: opts.conf.vis === "mania" ? "Notes land on the beat: an osu! song's own timing when it has one, else the beat Plectrum hears."
                : "Every beat is scored against the song's usual beats: as loud is a 300, softer ones are 100s and 50s, and a beat with no music under it is a miss."
            wrapMode: Text.Wrap
            font { family: opts.ui.look.font; weight: 600; pixelSize: 16 * opts.ui.u } color: opts.ui.look.c.dim
        }
        Chips { ui: opts.ui; text: "Colours"; value: opts.conf.visColour || "combo"; options: [["combo", "The skin's combo"], ["accent", "Accent"], ["picture", "The song's picture"]]; onPick: v => opts.put("visColour", v) }
        Chips { ui: opts.ui; text: "Strength"; value: opts.conf.visStrength || "normal"; options: [["calm", "Calm"], ["normal", "Normal"], ["wild", "Wild"]]; onPick: v => opts.put("visStrength", v) }
        Slide { ui: opts.ui; text: "Background dim"; from: 0; to: 0.9; step: 0.05; value: opts.conf.visDim ?? 0.35; shown: v => Math.round(v * 100) + "%"; onMoved: v => opts.put("visDim", v) }
        Slide { ui: opts.ui; text: "Background blur"; from: 0; to: 1; step: 0.05; value: opts.conf.visBlur ?? 0; shown: v => Math.round(v * 100) + "%"; onMoved: v => opts.put("visBlur", v) }
    }
    Chips {
        ui: opts.ui; text: "Skin on this screen"
        value: opts.conf.screenSkin || ""
        options: [["", "Same as the desktop"]].concat(opts.skins.map(s => [s.id, s.name]))
        onPick: v => opts.put("screenSkin", v)
    }
    Text {
        width: parent.width
        text: "A skin here brings its background and colours to this screen only. Windows, the pointer and the sounds keep the desktop's skin."
        wrapMode: Text.Wrap
        font { family: opts.ui.look.font; weight: 600; pixelSize: 16 * opts.ui.u } color: opts.ui.look.c.dim
    }
}
