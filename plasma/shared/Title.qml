import QtQuick

// A heading in the settings panels, with a line of explanation under it if there is one.
Column {
    id: t
    property var ui
    property string icon: ""
    property string text
    property string hint: ""
    width: parent ? parent.width : 400
    spacing: 4 * ui.u
    topPadding: 10 * ui.u
    Row {
        spacing: 12 * t.ui.u
        Glyph { visible: t.icon !== ""; anchors.verticalCenter: parent.verticalCenter; width: 24 * t.ui.u; name: t.icon || "play"; ink: String(t.ui.look.c.accent) }
        Text { text: t.text; font { family: t.ui.look.font; weight: 700; pixelSize: 26 * t.ui.u } color: "white" }
    }
    Text { width: parent.width; visible: t.hint !== ""; text: t.hint; wrapMode: Text.Wrap; textFormat: Text.PlainText; font { family: t.ui.look.font; weight: 600; pixelSize: 17 * t.ui.u } color: t.ui.look.c.dim }
}
