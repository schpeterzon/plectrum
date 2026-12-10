import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.private.kicker as Kicker
import "shared"

// Plectrum's KRunner: a search bar that drops in at the top of the screen (Alt+Space, or the button in the panel).
// The results come from KRunner's own plugins: apps, files, settings, sums, units, windows...
PlasmoidItem {
    id: root

    property var bar: null
    preferredRepresentation: fullRepresentation
    toolTipMainText: "Search"
    toolTipSubText: "Apps, files, settings and sums (Alt+Space)"

    function toggle() {
        if (!bar)
            bar = drop.createObject(root, { visualParent: root });
        if (!bar.visible)
            bar.visualParent = here.aim();
        bar.toggle();
    }
    Connections { target: Plasmoid; function onActivated() { root.toggle(); } }

    Look { id: theme; skin: link.look }
    Link { id: link }
    Here { id: here; link: link; fallback: root }
    Kicker.RunnerModel {
        id: finder
        appletInterface: root
        mergeResults: true
    }

    fullRepresentation: MouseArea {        // the button in the panel, lit like osu!'s toolbar buttons
        id: button
        readonly property bool upright: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        Layout.minimumWidth: upright ? 0 : height
        Layout.minimumHeight: upright ? width : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: link.sound("hover", 4)
        onClicked: root.toggle()
        Accessible.name: root.toolTipMainText
        Accessible.role: Accessible.Button
        Rectangle {
            anchors.fill: parent
            color: "white"
            opacity: button.pressed ? 0.2 : button.containsMouse ? 0.1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }
        Glyph {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.48
            name: "search"
            ink: button.containsMouse ? String(theme.c.accent) : "#ffffff"
            scale: button.pressed ? 0.85 : 1
            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        }
    }

    Component {
        id: drop
        Kicker.DashboardWindow {
            id: win
            onVisibleChanged: here.dim(visible)
            backgroundColor: "transparent"
            keyEventProxy: page.input
            onKeyEscapePressed: page.back()
            mainItem: Item {
                id: page
                anchors.fill: parent
                readonly property alias input: search
                readonly property real g: Kirigami.Units.gridUnit
                readonly property bool shown: win.visible
                readonly property var results: finder.count > 0 ? finder.modelForRow(0) : null
                property bool leaving: false
                property real enter: 0
                onShownChanged: {
                    if (!shown) return;
                    leaving = false; search.text = ""; list.currentIndex = 0;
                    search.forceActiveFocus();
                    enter = 0; opening.restart();
                    link.sound("open");
                }
                NumberAnimation { id: opening; target: page; property: "enter"; to: 1; duration: 420; easing.type: Easing.OutExpo }

                function back() {
                    link.sound("back");
                    if (search.text !== "") search.text = "";
                    else win.toggle();
                }
                function launch(i) {
                    if (leaving || !page.results || i < 0 || i >= list.count)
                        return;
                    leaving = true;
                    link.sound("launch");
                    const model = page.results;
                    win.toggle();
                    model.trigger(i, "", null);
                }
                function step(d) {
                    const n = Math.max(0, Math.min(list.count - 1, list.currentIndex + d));
                    if (n !== list.currentIndex) { list.currentIndex = n; link.sound("hover", n % 8); }
                }

                MouseArea { anchors.fill: parent; onClicked: page.back() }
                Rectangle { anchors.fill: parent; color: "#0d0a14"; opacity: 0.35 * page.enter }

                Item {
                    id: column
                    width: Math.min(page.width - page.g * 4, page.g * 42)
                    x: (page.width - width) / 2
                    y: page.g * 5 + (1 - page.enter) * -page.g * 3
                    height: box.height + list.height + hint.height + page.g * 1.2
                    opacity: page.enter
                    MouseArea { anchors.fill: parent }      // clicks here do not close it

                    // ---------------------------------------------------- the search box
                    Item {
                        id: box
                        width: parent.width; height: page.g * 3.6
                        Slant { anchors.fill: parent; radius: page.g * 0.7; color: theme.c.b6; opacity: 0.97; border { width: 2; color: search.activeFocus ? theme.c.accent : theme.c.b3 } }
                        Glyph { x: page.g * 1.3; anchors.verticalCenter: parent.verticalCenter; width: page.g * 1.35; name: "search"; ink: String(theme.c.accent) }
                        TextInput {
                            id: search
                            anchors { fill: parent; leftMargin: page.g * 3.5; rightMargin: page.g * 1.5 }
                            verticalAlignment: TextInput.AlignVCenter
                            font { family: theme.font; weight: 600; pixelSize: page.g * 1.55 }
                            color: "white"
                            selectionColor: theme.c.accent
                            clip: true
                            focus: true
                            property int was: 0
                            onTextChanged: { finder.query = text; list.currentIndex = 0; }
                            onTextEdited: { link.sound(text.length < was ? "erase" : "tick", Math.floor(Math.random() * 4)); was = text.length; }
                            Keys.onPressed: e => {
                                if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) page.step(1);
                                else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) page.step(-1);
                                else if (e.key === Qt.Key_PageDown) page.step(5);
                                else if (e.key === Qt.Key_PageUp) page.step(-5);
                                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) page.launch(list.currentIndex);
                                else if (e.key === Qt.Key_Escape) page.back();
                                else return;
                                e.accepted = true;
                            }
                            Text {
                                visible: !search.text && !search.preeditText
                                anchors.verticalCenter: parent.verticalCenter
                                text: "search apps, files, settings…"
                                font: search.font
                                color: "#70ffffff"
                            }
                        }
                    }

                    // ---------------------------------------------------- the results, as small plates
                    ListView {
                        id: list
                        anchors { top: box.bottom; topMargin: page.g * 0.6 }
                        width: parent.width
                        height: Math.min(count, 7) * (page.g * 3 + spacing)
                        spacing: page.g * 0.3
                        model: search.text !== "" ? page.results : null
                        clip: true
                        interactive: count > 7
                        highlightMoveDuration: 160
                        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }
                        delegate: MouseArea {
                            id: row
                            required property int index
                            required property var model
                            readonly property bool current: ListView.isCurrentItem
                            readonly property color own: theme.combo(index)
                            width: list.width; height: page.g * 3
                            hoverEnabled: true
                            onEntered: if (list.currentIndex !== index) { list.currentIndex = index; link.sound("rowhover", index % 12); }
                            onClicked: page.launch(index)
                            Slant {
                                anchors { fill: parent; leftMargin: row.current ? 0 : page.g * 0.8 }
                                radius: page.g * 0.45
                                lean: 0.12
                                color: row.current ? theme.deepen(row.own, 0.3) : theme.c.b5
                                opacity: 0.96
                                border { width: row.current ? 2 : 0; color: row.own }
                                Behavior on anchors.leftMargin { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
                                Rectangle { width: page.g * 0.35; height: parent.height; radius: parent.radius; color: row.own }
                            }
                            Kirigami.Icon {
                                id: pic
                                x: page.g * (row.current ? 1.1 : 1.8)
                                anchors.verticalCenter: parent.verticalCenter
                                width: page.g * 1.9; height: width
                                source: row.model.decoration || ""
                                Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
                            }
                            Column {
                                anchors { left: pic.right; leftMargin: page.g * 0.8; right: parent.right; rightMargin: page.g * 1.2; verticalCenter: parent.verticalCenter }
                                Text { width: parent.width; text: row.model.display || ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: theme.font; weight: 700; pixelSize: page.g * 1.05 } color: "white" }
                                Text { width: parent.width; visible: text !== ""; text: row.model.description || ""; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: theme.font; weight: 600; pixelSize: page.g * 0.75 } color: row.current ? "#e0ffffff" : theme.c.dim }
                            }
                        }
                    }
                    Rectangle {                          // a soft pill so the hint reads over any wallpaper
                        anchors { fill: hint; leftMargin: -page.g * 0.8; rightMargin: -page.g * 0.8; topMargin: -page.g * 0.25; bottomMargin: -page.g * 0.25 }
                        radius: height / 2
                        color: "#b30d0a14"
                    }
                    Text {
                        id: hint
                        anchors { top: list.bottom; topMargin: page.g * 0.75; horizontalCenter: parent.horizontalCenter }
                        text: search.text === "" ? "type a name, a file, a setting, or a sum like = 12*7" : list.count === 0 && !finder.querying ? "Nothing for “" + search.text + "”." : "Enter to open   ·   ↑↓ to choose   ·   Esc to close"
                        textFormat: Text.PlainText
                        font { family: theme.font; weight: 600; pixelSize: page.g * 0.8 }
                        color: "#e6ffffff"
                    }
                }
            }
        }
    }
}
