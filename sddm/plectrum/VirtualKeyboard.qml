import QtQuick
import QtQuick.VirtualKeyboard

// Qt's keyboard for touch screens. It only types if SDDM's InputMethod= is qtvirtualkeyboard, and only then does it know
// what the focused field wants: that is how `works` can tell.
InputPanel {
    property bool wanted: false
    readonly property bool works: InputContext.inputMethodHints !== 0
    readonly property bool up: wanted && active
}
