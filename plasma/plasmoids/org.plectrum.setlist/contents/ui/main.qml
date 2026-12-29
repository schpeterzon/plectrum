import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.private.kicker as Kicker
import "shared"

PlasmoidItem {
    id: root

    property var list: null
    preferredRepresentation: fullRepresentation
    toolTipMainText: "Apps"
    toolTipSubText: "Search for apps, files and settings"

    function toggle() {
        if (!list)
            list = window.createObject(root, { visualParent: root });
        if (list.visible) {         // the key again: out, or back in if it was on its way out
            list.page.leaving ? list.page.arrive() : list.page.leave();
            return;
        }
        list.visualParent = here.aim();
        list.toggle();
    }
    Connections { target: Plasmoid; function onActivated() { root.toggle(); } }

    Look { id: theme; skin: wire.look }
    Link { id: wire }
    Here { id: here; link: wire; fallback: root }

    fullRepresentation: MouseArea {
        id: button
        readonly property bool upright: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        Layout.minimumWidth: upright ? 0 : height * 1.15
        Layout.minimumHeight: upright ? width * 1.15 : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: wire.sound("hover", 3)
        onClicked: root.toggle()
        Accessible.name: root.toolTipMainText
        Accessible.role: Accessible.Button
        Circle {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.78
            look: theme
            scale: button.pressed ? 0.85 : button.containsMouse ? 1.16 : 1
            Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutElastic } }
        }
    }

    Kicker.RootModel {
        id: appModel
        autoPopulate: false
        appletInterface: root
        appNameFormat: 0
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: true
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        showFavoritesPlaceholder: false
        Component.onCompleted: refresh()
    }
    Kicker.RunnerModel {
        id: findModel
        appletInterface: root
        mergeResults: true
        favoritesModel: appModel.favoritesModel
    }

    Component {
        id: window
        Kicker.DashboardWindow {
            id: dash
            property alias page: page
            onVisibleChanged: here.dim(visible)
            backgroundColor: "transparent"
            onKeyEscapePressed: page.back()
            keyEventProxy: page.input
            mainItem: Setlist {
                id: page
                anchors.fill: parent
                look: theme
                link: wire
                apps: appModel
                finder: findModel
                shown: dash.visible
                onClosed: dash.toggle()
            }
        }
    }
}
