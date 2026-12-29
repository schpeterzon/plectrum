import QtQuick
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

Item {
    readonly property bool on: caps.locked
    KeyboardIndicator.KeyState { id: caps; key: Qt.Key_CapsLock }
}
