import QtQuick
import "shared"

// One section of the settings page, as in osu!lazer's: a line, the section's icon and name, then what is in it.
Column {
    id: sec
    property var ui
    property string name
    property string icon
    property bool first: false
    default property alias content: holder.data
    spacing: 0
    Item { width: 1; height: sec.first ? 4 * sec.ui.u : 34 * sec.ui.u }
    Rectangle { visible: !sec.first; width: parent.width; height: 2 * sec.ui.u; radius: height / 2; color: sec.ui.look.c.b3 }
    Item { width: 1; height: sec.first ? 0 : 28 * sec.ui.u }
    Row {
        spacing: 14 * sec.ui.u
        Glyph { anchors.verticalCenter: parent.verticalCenter; width: 30 * sec.ui.u; name: sec.icon; ink: String(sec.ui.look.c.accent) }
        Text { text: sec.name; font { family: sec.ui.look.font; weight: 700; pixelSize: 36 * sec.ui.u } color: "white" }
    }
    Item { width: 1; height: 14 * sec.ui.u }
    Column { id: holder; width: parent.width; spacing: 8 * sec.ui.u }
}
