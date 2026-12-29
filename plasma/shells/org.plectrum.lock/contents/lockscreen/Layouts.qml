import QtQuick
import org.kde.plasma.workspace.components as PW
import "shared"

// The keyboard layout, when there are several: a password typed in the wrong one is wrong.
PW.KeyboardLayoutSwitcher {
    id: layouts
    property var ui
    visible: hasMultipleKeyboardLayouts
    width: visible ? pill.width : 0; height: pill.height
    acceptedButtons: Qt.NoButton            // the wheel changes it too
    Pill { id: pill; ui: layouts.ui; icon: "keyboard"; text: layouts.layoutNames.displayName || layouts.layoutNames.shortName || ""; onClicked: layouts.keyboardLayout.switchToNextLayout() }
}
