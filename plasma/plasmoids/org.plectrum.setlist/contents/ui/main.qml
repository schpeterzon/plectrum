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
    toolTipMainText: "Setlist"
    toolTipSubText: "Apps, files and settings"

    function toggle() {
        if (!list)
            list = window.createObject(root, { visualParent: root });
        list.toggle();
    }
    Connections { target: Plasmoid; function onActivated() { root.toggle(); } }

    Look { id: theme; finish: Plasmoid.configuration.finish }
    Link { id: wire }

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
        Pick {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.60
            height: width * 1.14
            color: theme.strings[1]
            rotation: button.pressed ? 12 : button.containsMouse ? -26 : -12
            scale: button.pressed ? 0.85 : button.containsMouse ? 1.14 : 1
            Behavior on rotation { NumberAnimation { duration: 420; easing.type: Easing.OutElastic } }
            Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutElastic } }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.24
                spacing: parent.width * 0.075
                Repeater {
                    model: 3
                    Rectangle { required property int index; anchors.horizontalCenter: parent.horizontalCenter; width: button.height * (0.36 - index * 0.085); height: Math.max(1.5, button.height * 0.035); radius: height / 2; color: theme.ink }
                }
            }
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
            backgroundColor: "transparent"
            onKeyEscapePressed: page.back()
            onVisibleChanged: page.reset()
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
