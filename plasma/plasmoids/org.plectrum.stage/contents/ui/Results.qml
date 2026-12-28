import QtQuick
import "shared"

// The day, as osu!'s results screen: a grade from the terminal (a command that works is a 300, one that fails a miss),
// with the combo and the time spent here.
Item {
    id: res
    property var look
    property var link
    property var host
    property real u: 1
    property rect usable
    property bool shown: false
    readonly property var st: link.stats || ({})
    readonly property var day: st.today || ({ minutes: 0, plays: 0, hits: 0, misses: 0, best: 0 })
    function hm(m) { const h = Math.floor(m / 60); return h ? h + "h " + String(m % 60).padStart(2, "0") + "m" : m + "m"; }
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 350 } }

    Block {
        name: "grade"; label: "grade"; host: res.host
        width: 480 * res.u; height: 560 * res.u
        defX: res.usable.x + res.usable.width * 0.07; defY: res.usable.y + (res.usable.height - height) / 2
        Grade { anchors.centerIn: parent; look: res.look; u: res.u; grade: res.st.grade || ""; size: 460 * res.u; scale: res.shown ? 1 : 1.6; Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.OutBack } } }
        Text {
            anchors.centerIn: parent
            width: parent.width
            visible: !res.st.grade
            text: "Use zsh with Plectrum's prompt for a while and your grade for today shows up here. (The installer sets it up with --terminal.)"
            wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
            font { family: res.look.font; weight: 700; pixelSize: 30 * res.u } color: "white"; opacity: 0.7
        }
    }
    Block {
        name: "stats"; label: "results"; host: res.host
        width: Math.min(760 * res.u, res.usable.width * 0.46); height: col.height
        defX: res.usable.x + res.usable.width * 0.5; defY: res.usable.y + (res.usable.height - height) / 2
        Column {
            id: col
            width: parent.width
            spacing: 10 * res.u
            Text { text: "results"; font { family: res.look.font; weight: 700; pixelSize: 64 * res.u } color: "white" }
            Text { text: new Date().toLocaleDateString(res.look.words, "dddd d MMMM").toLowerCase(); font { family: res.look.font; weight: 600; pixelSize: 24 * res.u } color: res.look.c.dim }
            Item { width: 1; height: 10 * res.u }
            Repeater {
                model: [
                    ["accuracy", res.st.accuracy === null || res.st.accuracy === undefined ? "—" : res.st.accuracy.toFixed(2) + "%"],
                    ["max combo", res.day.best + "x"],
                    ["300", String(res.day.hits)],
                    ["miss", String(res.day.misses)],
                    ["at the desktop", res.hm(res.day.minutes)],
                    ["songs played", String(res.day.plays)]
                ]
                Item {
                    id: line
                    required property var modelData
                    required property int index
                    width: col.width; height: 74 * res.u
                    opacity: res.shown ? 1 : 0
                    transform: Translate { x: res.shown ? 0 : 140 * res.u; Behavior on x { NumberAnimation { duration: 500 + line.index * 70; easing.type: Easing.OutExpo } } }
                    Slant { anchors.fill: parent; radius: 14 * res.u; color: line.index === 0 ? res.look.deepen(res.look.c.accent, 0.26) : res.look.c.b5; opacity: 0.94 }
                    Text { x: 34 * res.u; anchors.verticalCenter: parent.verticalCenter; text: line.modelData[0]; font { family: res.look.font; weight: 700; pixelSize: 24 * res.u; capitalization: Font.AllUppercase; letterSpacing: 2 * res.u } color: line.modelData[0] === "miss" ? "#ff6080" : line.modelData[0] === "300" ? "#66ccff" : res.look.c.dim }
                    Text { anchors { right: parent.right; rightMargin: 34 * res.u; verticalCenter: parent.verticalCenter } text: line.modelData[1]; font { family: res.look.round; weight: 600; pixelSize: 42 * res.u } color: "white" }
                }
            }
            Text {
                width: parent.width
                text: "From zsh with Plectrum's prompt: a command that works is a 300, one that fails is a miss. Counted on this computer only."
                wrapMode: Text.Wrap
                font { family: res.look.font; weight: 600; pixelSize: 18 * res.u } color: res.look.c.dim
            }
        }
    }
}
