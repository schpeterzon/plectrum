import QtQuick
import org.kde.kwindowsystem

// Whether KDE's "show desktop" is on. In a file of its own: on a system without this module only this is missing.
QtObject { readonly property bool on: KWindowSystem.showingDesktop }
