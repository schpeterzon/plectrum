import QtQuick
import QtCore
import "shared"
import "shared/icons.js" as Icons

// KDE's screen locker loads this. It shows Plectrum's lock screen, and KDE's own whenever ours cannot be used: it did
// not load, another look has taken over, the settings say no, the graphics are drawn by the processor, or somebody asked
// for it.
Item {
    id: root
    // what the screen locker sets
    property bool debug: false
    property string notification
    property bool viewVisible: false
    property bool suspendToRamSupported: false
    property bool suspendToDiskSupported: false
    signal clearPassword()
    signal notificationRepeated()
    signal suspendToDisk()
    signal suspendToRam()

    implicitWidth: 800
    implicitHeight: 600

    Worn { id: worn; source: "../../../../../plectrum/Worn.qml" }

    Settings {          // only ever read. A program that puts on another look takes our window script out, not what makes KDE load this
        id: kwinrc
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/kwinrc"
    }

    readonly property var choices: {
        const kde = StandardPaths.locate(StandardPaths.GenericDataLocation, "plasma/shells/org.kde.plasma.desktop/contents/lockscreen/LockScreen.qml");
        const theirs = [String(kde), "qrc:/fallbacktheme/LockScreen.qml"].filter(s => s !== "");
        const ours = String(kwinrc.value("Plugins/plectrum_eventsEnabled", "")) === "true" && worn.set.lock !== false && GraphicsInfo.api !== GraphicsInfo.Software;
        return ours ? [Qt.resolvedUrl("Lock.qml")].concat(theirs) : theirs;
    }
    property int choice: 0
    property bool ready: false
    Component.onCompleted: { Icons.drawn.yes = true; ready = true; }

    Loader {
        id: screen
        anchors.fill: parent
        focus: true
        source: root.ready ? root.choices[root.choice] : ""
        onStatusChanged: if (status === Loader.Error && root.choice < root.choices.length - 1) Qt.callLater(root.other)
        onLoaded: {
            if (item.viewVisible !== undefined) item.viewVisible = Qt.binding(() => root.viewVisible);
            if (item.worn !== undefined) item.worn = worn;
        }
    }
    Connections {
        target: screen.item
        ignoreUnknownSignals: true
        function onAway() { root.other(); }
    }
    function other() { choice = Math.min(choice + 1, choices.length - 1); }
}
