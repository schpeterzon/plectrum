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
        if (bar.visible) {          // Alt+Space again: out, or back in if it was on its way out
            bar.page.leaving ? bar.page.arrive() : bar.page.leave();
            return;
        }
        bar.visualParent = here.aim();
        bar.toggle();
    }
    Connections { target: Plasmoid; function onActivated() { root.toggle(); } }

    Look { id: theme; skin: wire.look }
    Link { id: wire }
    Here { id: here; link: wire; fallback: root }
    Kicker.RunnerModel {
        id: runner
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
        onEntered: wire.sound("hover", 4)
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
            property alias page: page
            onVisibleChanged: here.dim(visible)
            backgroundColor: "transparent"
            keyEventProxy: page.input
            onKeyEscapePressed: page.back()
            mainItem: Search {
                id: page
                anchors.fill: parent
                look: theme
                link: wire
                finder: runner
                shown: win.visible
                onClosed: win.toggle()
            }
        }
    }
}
