import QtQuick

// What the skin looks like, for the screens that run outside the desktop: band/worn.py writes it to a file they can
// load. Without that file (a first login) they wear the standard colours.
Loader {
    readonly property var look: item && item.look || null
    readonly property var set: item && item.set || ({})
    function at(screen, width, height) {        // the circle of the desktop on that screen: its middle and its size
        const p = item && item.at && item.at[screen];
        return p ? { x: p[0] * width, y: p[1] * height, size: p[2] * height } : { x: width / 2, y: height / 2, size: 500 * Math.max(0.4, Math.min(width / 1920, height / 1080)) };
    }
}
