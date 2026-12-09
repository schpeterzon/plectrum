import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory { name: "osu! skin"; icon: "preferences-desktop-theme"; source: "ConfigSkin.qml" }
    ConfigCategory { name: "Desktop"; icon: "preferences-desktop"; source: "ConfigStage.qml" }
}
