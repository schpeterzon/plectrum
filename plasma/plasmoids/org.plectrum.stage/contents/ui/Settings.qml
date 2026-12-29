import QtQuick
import QtQuick.Dialogs
import "shared"

// Slides in from the left, like osu!lazer's settings: the sections' icons down the left side, and every section on one
// long page. Scroll through it, or press an icon to glide to its section; the icon of the section you are in is lit.
Item {
    id: panel
    property var look
    property var link
    property real u: 1
    property bool shown: false
    property bool ownWallpaper: false
    property bool hour12: false
    property bool trail: true
    property string tab: "skin"             // the section on screen now
    readonly property alias picker: picker
    readonly property var cfg: link.config
    property var mix: ({ parts: {}, sounds: {}, names: {}, loadouts: [], favourites: [], events: {} })
    property var samples: []
    property var folders: []                // where the songs come from, and how many there are
    property var update: ({ state: "", busy: false, have: "", count: 0, news: [] })       // is there a newer Plectrum?
    property bool ownBar: true              // is a taskbar of Plectrum's running? (until the answer comes: yes, so that nothing flashes by)
    property bool taking: false             // it is being put in the place of KDE's
    property var screens: ({})              // screen number -> what it shows and how (the screens tell the daemon)
    property var screenNos: []              // the other screens, in order: changes only when one comes or goes
    readonly property var sections: [["skin", "palette", "Skin"], ["mix", "layers", "Mix"], ["visual", "music", "Visualiser"], ["pointer", "pointer", "Pointer"],
        ["mods", "mods", "Mods"], ["music", "songs", "Music"], ["sound", "sound", "Sound"], ["taskbar", "taskbar", "Taskbar"], ["windows", "window", "Windows"], ["popups", "bell", "Popups"], ["desktop", "desktop", "Desktop"]]
    readonly property var roles: [["main", "Main menu"], ["songs", "Song select"], ["board", "Leaderboard"], ["visualiser", "Visualiser"], ["results", "Results"],
        ["clock", "Big clock"], ["playing", "Now playing"], ["calm", "Calm"]]
    readonly property real side: 84 * u     // the strip of icons
    signal touched
    signal configure(string key, bool value)
    signal system

    function set(key, value) { link.send({ c: "set", k: key, v: value }); }
    function skinName(id) {
        if (id === "default") return "Plectrum";
        const s = picker.skins.find(x => x.id === id);
        return s ? s.name : "a skin that is gone";
    }
    function songsIn(f) {
        const n = f.songs.toLocaleString(Qt.locale(), "f", 0) + (f.songs === 1 ? " song" : " songs");
        return (f.looking ? (f.songs ? n + " so far…" : "Looking…") : !f.there ? "Not there right now" : f.songs ? n : "No songs in it")
            + (f.own ? "" : f.src === "Music" ? "  ·  your Music folder" : "  ·  from " + f.src);
    }
    // the section at the top of the page lights its icon; an icon glides the page to its section
    readonly property var parts: [secSkin, secMix, secVisual, secPointer, secMods, secMusic, secSound, secTaskbar, secWindows, secPopups, secDesktop]
    function follow() {
        let at = 0;
        for (let i = 0; i < parts.length; ++i)
            if (parts[i].y <= page.contentY + page.height * 0.3) at = i;
        tab = sections[at][0];
    }
    function where(i) { return i === 0 ? 0 : Math.max(0, Math.min(parts[i].y - 12 * u, page.contentHeight - page.height)); }
    function jump(i) {
        aim = i;
        glide.to = where(i);
        glide.restart();
        there.restart();
    }
    function show(section) {                // straight to a section, from outside
        const i = Math.max(0, sections.findIndex(s => s[0] === section));
        if (x < 0) page.contentY = where(i);
        jump(i);
    }
    property int aim: -1                    // on the way to this section: the ones above it may still grow
    Timer { id: there; interval: 1500; onTriggered: panel.aim = -1 }
    Connections {
        target: panel.link
        function onMessage(m) {
            if (m.t === "mix") panel.mix = m;
            else if (m.t === "samples") panel.samples = m.list || [];
            else if (m.t === "folders") panel.folders = m.list || [];
            else if (m.t === "update") panel.update = m;
            else if (m.t === "bar") { panel.ownBar = m.on; panel.taking = false; if (m.error) note.say(m.error, true); }
            else if (m.t === "updating") note.say(m.ok ? "The update runs in a terminal window" : "No terminal opened. Run this in one:  plectrum update", !m.ok);
            else if (m.t === "exported") note.say(m.error ? m.error : "Saved " + m.file + " in your Downloads", !!m.error);
            else if (m.t === "screens") {
                const map = {};
                (m.list || []).forEach(s => map[s.no] = s);
                panel.screens = map;
                const nos = (m.list || []).filter(s => s.role !== "main").map(s => s.no);
                if (nos.join() !== panel.screenNos.join()) panel.screenNos = nos;
            }
        }
    }
    onShownChanged: if (shown) { link.send({ c: "samples" }); link.send({ c: "screens" }); link.send({ c: "folders" }); link.send({ c: "update" }); link.send({ c: "bar", "do": "ask" }); }
    onTabChanged: if (shown && tab === "music") link.send({ c: "folders", rescan: true });     // a drive may have come or gone

    width: side + 640 * u
    visible: x > -width
    enabled: shown
    Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutExpo } }

    Rectangle { anchors.fill: parent; color: panel.look.c.b5 }
    Rectangle { anchors.left: parent.right; width: 26 * panel.u; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#70000000" } GradientStop { position: 1; color: "transparent" } } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: panel.touched(); onWheel: w => panel.touched() }

    // ------------------------------------------------------------------ the page: every section, one after another
    Flickable {
        id: page
        anchors { fill: parent; leftMargin: panel.side }
        clip: true
        contentHeight: body.height + page.height * 0.6        // room for the last section to reach the top
        boundsBehavior: Flickable.StopAtBounds
        onContentYChanged: panel.follow()
        onMovementStarted: { panel.aim = -1; glide.stop(); panel.touched(); }
        onContentHeightChanged: if (panel.aim >= 0 && glide.to !== panel.where(panel.aim)) { glide.to = panel.where(panel.aim); glide.restart(); }
        NumberAnimation { id: glide; target: page; property: "contentY"; duration: 650; easing.type: Easing.OutExpo }
        Column {
            id: body
            x: 36 * panel.u; width: page.width - 36 * panel.u - 30 * panel.u
            Item { width: 1; height: 28 * panel.u }
            Text { text: "settings"; font { family: panel.look.font; weight: 700; pixelSize: 46 * panel.u } color: "white" }
            Text { text: "change the way Plectrum behaves"; font { family: panel.look.font; weight: 600; pixelSize: 20 * panel.u } color: panel.look.c.accent }
            Item { width: 1; height: 26 * panel.u }
            Rectangle {     // a newer Plectrum on GitHub
                visible: panel.update.state === "new"
                width: body.width; height: fresh.height + 32 * panel.u; radius: 12 * panel.u
                color: panel.look.c.b4
                border { width: 2 * panel.u; color: panel.look.c.accent }
                Column {
                    id: fresh
                    x: 24 * panel.u; width: parent.width - 42 * panel.u
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5 * panel.u
                    Item {
                        width: parent.width; height: get.height + 4 * panel.u
                        Text { anchors { left: parent.left; right: get.left; verticalCenter: get.verticalCenter } elide: Text.ElideRight; text: "A newer Plectrum is out"; font { family: panel.look.font; weight: 700; pixelSize: 24 * panel.u } color: "white" }
                        Pill { id: get; ui: panel; strong: true; icon: "download"; text: "Update"; anchors.right: parent.right; onClicked: panel.link.send({ c: "update", do: "get" }) }
                    }
                    Repeater {
                        model: panel.update.news
                        Text { required property string modelData; width: fresh.width; text: "·  " + modelData; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: panel.look.font; weight: 600; pixelSize: 17 * panel.u } color: panel.look.c.dim }
                    }
                    Text { visible: panel.update.news.length > 0 && panel.update.count > panel.update.news.length; text: "and more"; font { family: panel.look.font; weight: 600; pixelSize: 17 * panel.u } color: panel.look.c.dim }
                }
            }
            Item { visible: panel.update.state === "new"; width: 1; height: 26 * panel.u }

            Section {
                id: secSkin; ui: panel; name: "Skin"; icon: "palette"; first: true; width: body.width
                SkinList {
                    id: picker
                    grow: true
                    width: parent.width; height: fullHeight
                    look: panel.look; link: panel.link; u: panel.u
                    onTouched: panel.touched()
                }
            }
            Section { id: secMix; ui: panel; name: "Mix"; icon: "layers"; width: body.width; Loader { width: parent.width; sourceComponent: mixTab } }
            Section { id: secVisual; ui: panel; name: "Visualiser"; icon: "music"; width: body.width; Loader { width: parent.width; sourceComponent: visualTab } }
            Section { id: secPointer; ui: panel; name: "Pointer"; icon: "pointer"; width: body.width; Loader { width: parent.width; sourceComponent: pointerTab } }
            Section { id: secMods; ui: panel; name: "Mods"; icon: "mods"; width: body.width; Loader { width: parent.width; sourceComponent: modsTab } }
            Section { id: secMusic; ui: panel; name: "Music"; icon: "songs"; width: body.width; Loader { width: parent.width; sourceComponent: musicTab } }
            Section { id: secSound; ui: panel; name: "Sound"; icon: "sound"; width: body.width; Loader { width: parent.width; sourceComponent: soundTab } }
            Section { id: secTaskbar; ui: panel; name: "Taskbar"; icon: "taskbar"; width: body.width; Loader { width: parent.width; sourceComponent: taskbarTab } }
            Section { id: secWindows; ui: panel; name: "Windows"; icon: "window"; width: body.width; Loader { width: parent.width; sourceComponent: windowsTab } }
            Section { id: secPopups; ui: panel; name: "Popups"; icon: "bell"; width: body.width; Loader { width: parent.width; sourceComponent: popupsTab } }
            Section { id: secDesktop; ui: panel; name: "Desktop"; icon: "desktop"; width: body.width; Loader { width: parent.width; sourceComponent: desktopTab } }
        }
        Rectangle {         // the scroll bar
            x: page.width - width - 8 * panel.u; y: page.contentY + page.visibleArea.yPosition * page.height
            width: 5 * panel.u; height: page.visibleArea.heightRatio * page.height; radius: width / 2
            color: panel.look.c.b2
        }
    }

    // ------------------------------------------------------------------ the icons down the side; point at them for names
    Rectangle {
        id: strip
        property bool open: false
        width: open ? 250 * panel.u : panel.side; height: parent.height
        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutExpo } }
        color: panel.look.c.b6
        clip: true
        Rectangle { anchors.left: parent.right; width: 18 * panel.u; height: parent.height; visible: strip.width > panel.side + 1; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#60000000" } GradientStop { position: 1; color: "transparent" } } }
        HoverHandler { id: stripHover }
        Timer { interval: 450; running: stripHover.hovered && !strip.open; onTriggered: strip.open = true }
        Connections { target: stripHover; function onHoveredChanged() { if (!stripHover.hovered) strip.open = false; } }
        Column {
            y: 28 * panel.u
            width: parent.width
            Repeater {
                model: panel.sections
                MouseArea {
                    id: sb
                    required property var modelData
                    required property int index
                    readonly property bool on: panel.tab === modelData[0]
                    width: strip.width; height: 76 * panel.u
                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    Accessible.name: modelData[2]
                    Accessible.role: Accessible.PageTab
                    Accessible.selected: on
                    onEntered: panel.link.sound("hover", index)
                    onClicked: { panel.link.sound("select", index % 4); panel.jump(index); panel.touched(); }
                    Rectangle { anchors.fill: parent; color: sb.containsMouse ? panel.look.c.b4 : "transparent" }
                    Rectangle {     // the lit section: a bar in the accent colour on the left
                        width: 5 * panel.u; height: sb.on ? parent.height * 0.6 : 0; radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: panel.look.c.accent
                        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                    }
                    Glyph {
                        x: (panel.side - width) / 2; anchors.verticalCenter: parent.verticalCenter
                        width: 30 * panel.u; name: sb.modelData[1]
                        ink: sb.on ? String(panel.look.c.accent) : "#ffffff"
                        opacity: sb.on || sb.containsMouse ? 1 : 0.55
                        scale: sb.containsMouse ? 1.12 : 1
                        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                    }
                    Text {
                        x: panel.side; anchors.verticalCenter: parent.verticalCenter
                        text: sb.modelData[2]
                        font { family: panel.look.font; weight: 700; pixelSize: 22 * panel.u }
                        color: sb.on ? panel.look.c.accent : "white"
                        opacity: strip.width > panel.side + 40 * panel.u ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }
                }
            }
        }
    }
    Rectangle {     // a short note at the bottom (an export finished)
        id: note
        function say(text, bad) { words.text = text; color = bad ? "#a03050" : panel.look.c.b3; up = true; hide.restart(); }
        property bool up: false
        Timer { id: hide; interval: 5000; onTriggered: note.up = false }
        x: panel.side + (parent.width - panel.side - width) / 2
        y: up ? parent.height - height - 22 * panel.u : parent.height + 10
        Behavior on y { NumberAnimation { duration: 400; easing.type: Easing.OutExpo } }
        width: Math.min(parent.width - panel.side - 60 * panel.u, words.implicitWidth + 50 * panel.u); height: 54 * panel.u; radius: 12 * panel.u
        color: panel.look.c.b3
        visible: y < parent.height
        Text { id: words; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 40 * panel.u); elide: Text.ElideMiddle; textFormat: Text.PlainText; font { family: panel.look.font; weight: 700; pixelSize: 19 * panel.u } color: "white" }
    }

    // ------------------------------------------------------------------ visualiser: the main screen's bars, and every other screen
    Component {
        id: visualTab
        Column {
            id: vc
            spacing: 8 * panel.u
            Title { ui: panel; icon: "disc"; text: "Round the circle"; hint: "The bars that dance round the main screen's circle while music plays." }
            Toggle { ui: panel; text: "Bars round the circle"; on: panel.cfg.vis_circle !== false; onFlip: v => panel.set("vis_circle", v) }
            Chips { ui: panel; text: "Colours"; value: panel.cfg.vis_colours || "combo"; options: [["combo", "The skin's combo"], ["accent", "Accent"], ["picture", "The song's picture"]]; onPick: v => panel.set("vis_colours", v) }
            Chips { ui: panel; text: "Strength"; value: panel.cfg.vis_strength || "normal"; options: [["calm", "Calm"], ["normal", "Normal"], ["wild", "Wild"]]; onPick: v => panel.set("vis_strength", v) }
            Repeater {
                model: panel.screenNos
                Column {
                    id: scr
                    required property int modelData
                    readonly property var info: panel.screens[modelData] || ({ no: modelData, name: "", role: "calm", conf: {} })
                    width: vc.width
                    spacing: 8 * panel.u
                    topPadding: 10 * panel.u
                    Title { ui: panel; icon: "desktop"; text: "Screen " + (scr.modelData + 1); hint: scr.info.name ? scr.info.name + ". Right-click that screen to change it there too." : "" }
                    ScreenOptions {
                        width: parent.width
                        ui: panel; conf: scr.info.conf || {}; roles: panel.roles; role: scr.info.role; skins: panel.picker.skins; movable: false
                        onPut: (key, value) => panel.link.send({ c: "screenset", no: scr.modelData, k: key, v: value })
                    }
                }
            }
            Text {
                width: parent.width
                visible: panel.screenNos.length === 0
                topPadding: 6 * panel.u
                text: "With more than one screen, every other screen shows a thing of its own: the song select, a visualiser in one of six styles, your results, a big clock or what is playing. Plug one in and set it up here."
                wrapMode: Text.Wrap
                font { family: panel.look.font; weight: 600; pixelSize: 17 * panel.u } color: panel.look.c.dim
            }
        }
    }

    // ------------------------------------------------------------------ mix
    Component {
        id: mixTab
        Column {
            id: mixCol
            property string open: ""            // the part whose skins are listed
            spacing: 6 * panel.u
            Title { ui: panel; icon: "layers"; text: "Mix skins"; hint: "Take each part from any skin. A pinned part stays when you change skin." }
            Repeater {
                model: ["colours", "background", "circle", "numbers", "pointer", "trail", "hits", "songlist", "leave", "sounds", "mods"]
                Column {
                    id: partRow
                    required property string modelData
                    required property int index
                    readonly property string from: panel.mix.parts ? panel.mix.parts[modelData] || "" : ""
                    width: mixCol.width
                    MouseArea {
                        width: parent.width; height: 54 * panel.u
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: panel.link.sound("hover", partRow.index % 6)
                        onClicked: { mixCol.open = mixCol.open === partRow.modelData ? "" : partRow.modelData; panel.link.sound("open"); panel.touched(); }
                        Rectangle { anchors.fill: parent; radius: 10 * panel.u; color: parent.containsMouse || mixCol.open === partRow.modelData ? panel.look.c.b3 : panel.look.c.b4 }
                        Text { x: 18 * panel.u; anchors.verticalCenter: parent.verticalCenter; text: panel.mix.names ? panel.mix.names[partRow.modelData] || partRow.modelData : partRow.modelData; font { family: panel.look.font; weight: 700; pixelSize: 20 * panel.u } color: "white" }
                        Row {
                            anchors { right: parent.right; rightMargin: 16 * panel.u; verticalCenter: parent.verticalCenter }
                            spacing: 10 * panel.u
                            Glyph { visible: partRow.from !== ""; anchors.verticalCenter: parent.verticalCenter; width: 16 * panel.u; name: "pin"; ink: String(panel.look.c.accent) }
                            Text {
                                width: Math.min(implicitWidth, 230 * panel.u); elide: Text.ElideRight; textFormat: Text.PlainText
                                text: partRow.from ? panel.skinName(partRow.from) : "the skin you wear"
                                font { family: panel.look.font; weight: 600; pixelSize: 18 * panel.u } color: partRow.from ? "white" : panel.look.c.dim
                            }
                        }
                    }
                    ListView {         // where this part can come from
                        visible: mixCol.open === partRow.modelData
                        width: parent.width; height: visible ? Math.min(300 * panel.u, count * 46 * panel.u) : 0
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: [{ id: "", name: "The skin you wear" }, { id: "default", name: "Plectrum's own" }].concat(panel.picker.skins.filter(s => s.id !== "default"))
                        delegate: MouseArea {
                            id: choice
                            required property var modelData
                            required property int index
                            readonly property bool on: partRow.from === modelData.id
                            width: ListView.view.width; height: 46 * panel.u
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: panel.link.sound("hover", index % 12)
                            onClicked: { panel.link.send({ c: "part", part: partRow.modelData, id: modelData.id }); panel.link.sound("select", 2); mixCol.open = ""; panel.touched(); }
                            Rectangle { anchors { fill: parent; leftMargin: 20 * panel.u } radius: 8 * panel.u; color: choice.on ? panel.look.deepen(panel.look.c.accent, 0.34) : choice.containsMouse ? panel.look.c.b3 : "transparent" }
                            Text { x: 38 * panel.u; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60 * panel.u; elide: Text.ElideRight; textFormat: Text.PlainText; text: choice.modelData.name; font { family: panel.look.font; weight: 600; pixelSize: 19 * panel.u } color: choice.index < 2 ? panel.look.c.dim : "white" }
                        }
                    }
                }
            }
            Row {
                spacing: 8 * panel.u
                topPadding: 6 * panel.u
                Pill { ui: panel; icon: "export"; text: "Save as .osk"; onClicked: panel.link.send({ c: "export", name: (panel.look.skin ? panel.look.skin.name : "Plectrum") + " mix" }) }
                Pill { ui: panel; icon: "undo"; text: "Unpin all"; tone: 1; onClicked: panel.link.send({ c: "mixreset" }) }
            }
            Title { ui: panel; icon: "save"; text: "Loadouts"; hint: "Save the skin you wear with your mix and your sounds, and put it all back on in one go." }
            Row {
                spacing: 8 * panel.u
                Rectangle {
                    width: mixCol.width - save.width - 8 * panel.u; height: 48 * panel.u; radius: 10 * panel.u
                    color: panel.look.c.b6
                    TextInput {
                        id: loName
                        anchors { fill: parent; leftMargin: 16 * panel.u; rightMargin: 16 * panel.u }
                        verticalAlignment: TextInput.AlignVCenter
                        font { family: panel.look.font; weight: 600; pixelSize: 19 * panel.u }
                        color: "white"; selectionColor: panel.look.c.accent; clip: true; maximumLength: 60
                        onAccepted: save.clicked()
                        Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "name this loadout"; font: parent.font; color: "#80ffffff" }
                    }
                }
                Pill { id: save; ui: panel; icon: "save"; text: "Save"; strong: true; enabled: loName.text.trim() !== ""; onClicked: { panel.link.send({ c: "loadout", "do": "save", name: loName.text.trim() }); loName.text = ""; } }
            }
            Repeater {
                model: panel.mix.loadouts || []
                Rectangle {
                    id: lo
                    required property string modelData
                    width: mixCol.width; height: 58 * panel.u; radius: 10 * panel.u
                    color: panel.look.c.b4
                    Text { x: 18 * panel.u; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 330 * panel.u; elide: Text.ElideRight; textFormat: Text.PlainText; text: lo.modelData; font { family: panel.look.font; weight: 700; pixelSize: 20 * panel.u } color: "white" }
                    Row {
                        anchors { right: parent.right; rightMargin: 6 * panel.u; verticalCenter: parent.verticalCenter }
                        spacing: 6 * panel.u
                        Pill { ui: panel; text: "Wear"; strong: true; height: 44 * panel.u; onClicked: panel.link.send({ c: "loadout", "do": "use", name: lo.modelData }) }
                        Pill { ui: panel; icon: "export"; text: ".osk"; height: 44 * panel.u; tone: 1; onClicked: panel.link.send({ c: "loadout", "do": "export", name: lo.modelData }) }
                        Pill { ui: panel; icon: "trash"; text: ""; height: 44 * panel.u; tone: 2; onClicked: panel.link.send({ c: "loadout", "do": "delete", name: lo.modelData }) }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ pointer
    Component {
        id: pointerTab
        Column {
            id: pc
            spacing: 8 * panel.u
            Title { ui: panel; icon: "pointer"; text: "Shape and size" }
            Toggle { ui: panel; text: "Pointer from the skin"; on: panel.cfg.skin_cursor !== false; onFlip: v => panel.set("skin_cursor", v) }
            Chips { ui: panel; text: "Size"; value: panel.cfg.cursor_size ?? 0; options: [[0, "As KDE has it"], [24, "Small"], [32, "Medium"], [48, "Large"], [64, "Huge"], [96, "Giant"]]; onPick: v => panel.set("cursor_size", String(v)) }
            Chips { ui: panel; text: "Turning"; value: panel.cfg.cursor_spin || "skin"; options: [["skin", "As the skin says"], ["spin", "Always"], ["still", "Never"]]; onPick: v => panel.set("cursor_spin", v) }
            Toggle { ui: panel; text: "The skin's middle dot"; hint: "cursormiddle, on top of the pointer, if the skin has one"; on: panel.cfg.cursor_middle !== false; onFlip: v => panel.set("cursor_middle", v) }
            Title { ui: panel; icon: "bolt"; text: "Trail and clicks"; hint: "On the desktop, behind your windows." }
            Chips {
                ui: panel; text: "Trail"; value: !panel.trail ? "off" : panel.cfg.trail === "puffs" && !panel.look.pic("smoke") ? "smoke" : panel.cfg.trail || "skin"
                options: [["skin", "The skin's"], ["smoke", "Smoke"]].concat(panel.look.pic("smoke") ? [["puffs", "The skin's smoke"]] : [], [["comet", "Comet"], ["combo", "Combo colours"], ["off", "Off"]])
                onPick: v => { panel.set("trail", v); panel.configure("trail", v !== "off"); }
            }
            Slide { ui: panel; text: "How long it lingers"; from: 1; to: 10; step: 1; value: panel.cfg.trail_length ?? 5; onDone: v => panel.set("trail_length", v) }
            Chips { ui: panel; text: "Clicks"; value: panel.cfg.clicks || "ring"; options: [["ring", "Ring"], ["hit", "300"], ["light", "Lighting"], ["off", "Off"]]; onPick: v => panel.set("clicks", v) }
            Rectangle {         // try it here
                width: pc.width; height: 190 * panel.u; radius: 14 * panel.u
                color: panel.look.c.b6
                clip: true
                Text { anchors.centerIn: parent; text: "move and click here to try it"; font { family: panel.look.font; weight: 600; pixelSize: 19 * panel.u } color: panel.look.c.dim }
                Trail { id: tryTrail; anchors.fill: parent; look: panel.look; u: panel.u; style: panel.trail ? panel.cfg.trail || "skin" : "off"; length: panel.cfg.trail_length ?? 5 }
                Clicks { id: tryClicks; anchors.fill: parent; look: panel.look; u: panel.u; style: panel.cfg.clicks || "ring" }
                MouseArea {
                    anchors.fill: parent; hoverEnabled: true
                    onPositionChanged: m => { tryTrail.add(m.x, m.y); panel.touched(); }
                    onExited: tryTrail.lose()
                    onPressed: m => { tryClicks.at(m.x, m.y); panel.link.sound("hit", 2); }
                }
            }
        }
    }

    // ------------------------------------------------------------------ mods
    Component {
        id: modsTab
        Column {
            id: mc
            readonly property var on: panel.cfg.mods || []
            function flip(m) {
                let next = on.filter(x => x !== m);
                if (next.length === on.length) next.push(m);
                panel.link.send({ c: "mods", on: next });
            }
            spacing: 8 * panel.u
            Text { width: parent.width; bottomPadding: 4 * panel.u; text: "osu!'s mods, for the desktop. Wear as many as you like; Easy and Hard Rock, and Nightcore and Daycore, cannot go together."; wrapMode: Text.Wrap; font { family: panel.look.font; weight: 600; pixelSize: 17 * panel.u } color: panel.look.c.dim }
            Grid {
                columns: 3
                spacing: 8 * panel.u
                Repeater {
                    model: [
                        ["EZ", "Easy", "Bigger text and pointer, slower animations"],
                        ["HR", "Hard Rock", "More contrast, no see-through windows"],
                        ["HD", "Hidden", "The panel hides until you touch its edge"],
                        ["FL", "Flashlight", "Only the window you use stays lit"],
                        ["DT", "Double Time", "Windows open and close twice as fast"],
                        ["NC", "Nightcore", "Plectrum's player at 1.5×, higher"],
                        ["DC", "Daycore", "Plectrum's player at 0.75×, lower"],
                        ["RX", "Relax", "No desktop sounds, calmer motion"],
                        ["AP", "Autopilot", "Changes your skin by itself"]
                    ]
                    MouseArea {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool lit: mc.on.indexOf(modelData[0]) >= 0
                        width: (mc.width - 16 * panel.u) / 3; height: 168 * panel.u
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        Accessible.name: modelData[1] + ": " + modelData[2]
                        Accessible.role: Accessible.CheckBox
                        Accessible.checked: lit
                        onEntered: panel.link.sound("hover", index % 6)
                        onClicked: { mc.flip(modelData[0]); panel.link.sound("select", lit ? 0 : 3); panel.touched(); }
                        scale: pressed ? 0.95 : 1
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                        Rectangle {
                            anchors.fill: parent; radius: 14 * panel.u
                            color: tile.lit ? panel.look.deepen(panel.look.c.accent, 0.3) : tile.containsMouse ? panel.look.c.b3 : panel.look.c.b4
                            border { width: tile.lit ? 3 * panel.u : 0; color: panel.look.c.accent }
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                        ModBadge {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 16 * panel.u
                            look: panel.look; mod: tile.modelData[0]; size: 50 * panel.u
                            rotation: tile.lit ? -6 : 0
                            scale: tile.lit ? 1.1 : 1
                            Behavior on rotation { NumberAnimation { duration: 400; easing.type: Easing.OutBack } }
                            Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutBack } }
                        }
                        Column {
                            anchors { left: parent.left; right: parent.right; margins: 10 * panel.u }
                            y: 80 * panel.u
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: tile.modelData[1]; font { family: panel.look.font; weight: 700; pixelSize: 19 * panel.u } color: "white" }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: tile.modelData[2]; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font { family: panel.look.font; weight: 600; pixelSize: 14 * panel.u } color: panel.look.c.dim }
                        }
                    }
                }
            }
            Text {
                width: parent.width
                visible: mc.on.indexOf("FL") >= 0
                text: "In osu! the flashlight follows the pointer. On a desktop that would hide what you work on, so here the light is the window you are using."
                wrapMode: Text.Wrap
                font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: panel.look.c.dim
            }
            Text {
                width: parent.width
                visible: mc.on.indexOf("NC") >= 0 || mc.on.indexOf("DC") >= 0
                text: "Nightcore and Daycore change Plectrum's own player only; Spotify and other players keep their speed."
                wrapMode: Text.Wrap
                font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: panel.look.c.dim
            }
            Column {
                visible: mc.on.indexOf("AP") >= 0
                width: parent.width
                spacing: 8 * panel.u
                Title { ui: panel; icon: "dice"; text: "Autopilot" }
                Chips { ui: panel; text: "A new skin"; value: panel.cfg.autopilot || "daily"; options: [["login", "Every login"], ["daily", "Every day"], ["daynight", "Day and night"]]; onPick: v => panel.set("autopilot", v) }
                Toggle { ui: panel; text: "Only my favourites"; hint: "Mark them with the heart under Skin, at the top"; visible: panel.cfg.autopilot !== "daynight"; on: !!panel.cfg.favourites_only; onFlip: v => panel.set("favourites_only", v) }
                Repeater {
                    model: panel.cfg.autopilot === "daynight" ? [["day_skin", "By day (7 to 19)"], ["night_skin", "By night"]] : []
                    Item {
                        id: dn
                        required property var modelData
                        width: parent.width; height: 54 * panel.u
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - wearNow.width - 10 * panel.u
                            Text { text: dn.modelData[1]; font { family: panel.look.font; weight: 600; pixelSize: 20 * panel.u } color: "white" }
                            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: panel.cfg[dn.modelData[0]] ? panel.skinName(panel.cfg[dn.modelData[0]]) : "not picked yet"; font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: panel.look.c.dim }
                        }
                        Pill { id: wearNow; anchors { right: parent.right; verticalCenter: parent.verticalCenter } ui: panel; text: "The one I wear"; onClicked: panel.set(dn.modelData[0], panel.look.skin ? panel.look.skin.id : "default") }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ music: the folders the music menu plays from
    Component {
        id: musicTab
        Column {
            id: muc
            property string asked: ""       // the folder the daemon is looking for now
            readonly property bool looking: asked !== "" && where.text.trim() === asked.trim()
            function ask(path) {
                if (!path || path === asked || !panel.link.online) return;
                asked = path;
                panel.link.send({ c: "folder", "do": "add", path: path });
            }
            spacing: 8 * panel.u
            Connections {
                target: panel.link
                function onMessage(m) {
                    if (m.t !== "folder") return;
                    if (m.error) note.say(m.error, true);
                    else if (where.text.trim() === m.path.trim()) where.text = "";
                    if (m.path === muc.asked) muc.asked = "";
                }
                function onOnlineChanged() { muc.asked = ""; }      // a daemon that went away does not answer any more
            }
            Title { ui: panel; icon: "folder"; text: "Folders with songs"; hint: "The music menu has every song in these folders, and in the folders inside them." }
            Repeater {
                model: panel.folders.length         // not the list itself: the rows stay while their songs are counted
                Rectangle {
                    id: fo
                    required property int index
                    readonly property var it: panel.folders[index] || { path: "", src: "Music", songs: 0, there: true, looking: false, own: false }
                    width: muc.width; height: 66 * panel.u; radius: 10 * panel.u
                    color: panel.look.c.b4
                    Column {
                        x: 18 * panel.u; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - (off.visible ? off.width + 18 * panel.u : x)
                        Text { width: parent.width; elide: Text.ElideMiddle; textFormat: Text.PlainText; text: fo.it.path; font { family: panel.look.font; weight: 700; pixelSize: 20 * panel.u } color: "white" }
                        Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: panel.songsIn(fo.it); font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: panel.look.c.dim }
                    }
                    Pill {
                        id: off
                        visible: fo.it.own
                        anchors { right: parent.right; rightMargin: 6 * panel.u; verticalCenter: parent.verticalCenter }
                        ui: panel; icon: "trash"; text: ""; height: 44 * panel.u; tone: 2
                        Accessible.name: "Take " + fo.it.path + " off the list"
                        onClicked: panel.link.send({ c: "folder", "do": "remove", path: fo.it.path })
                    }
                }
            }
            Row {
                spacing: 8 * panel.u
                Rectangle {
                    width: muc.width - more.width - pick.width - 16 * panel.u; height: 48 * panel.u; radius: 10 * panel.u
                    color: panel.look.c.b6
                    TextInput {
                        id: where
                        anchors { fill: parent; leftMargin: 16 * panel.u; rightMargin: 16 * panel.u }
                        verticalAlignment: TextInput.AlignVCenter
                        font { family: panel.look.font; weight: 600; pixelSize: 19 * panel.u }
                        color: "white"; selectionColor: panel.look.c.accent; clip: true
                        onTextEdited: panel.touched()
                        onAccepted: muc.ask(text.trim())
                        Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "a folder, like /mnt/music"; font: parent.font; color: "#80ffffff" }
                    }
                }
                Pill { id: more; ui: panel; icon: "plus"; text: muc.looking && !soon.running ? "Looking…" : "Add"; strong: true; enabled: panel.link.online && where.text.trim() !== "" && !muc.looking; onClicked: muc.ask(where.text.trim()) }
                Pill { id: pick; ui: panel; icon: "folder"; text: "Choose…"; tone: 1; onClicked: choose.open() }
            }
            FolderDialog {
                id: choose
                title: "Choose a folder with songs"
                onAccepted: { where.text = decodeURIComponent(String(selectedFolder).replace(/^file:\/\//, "")); muc.ask(where.text); }
            }
            Timer { id: soon; interval: 300; running: muc.asked !== "" }        // most folders answer at once: no need to say anything
            Timer { interval: 5000; repeat: true; running: choose.visible; onTriggered: panel.touched() }       // the settings stay open behind the dialog
        }
    }

    // ------------------------------------------------------------------ sound
    Component {
        id: soundTab
        Column {
            id: sc
            property string open: ""        // the event whose skin sounds are listed
            spacing: 6 * panel.u
            Title { ui: panel; icon: "sound"; text: "Volume" }
            Slide { ui: panel; text: "Desktop sounds"; from: 0; to: 100; step: 1; value: panel.cfg.volume ?? 55; onMoved: v => panel.set("volume", v) }
            Toggle { ui: panel; text: "Mute desktop sounds"; on: panel.link.muted; onFlip: v => panel.link.send({ c: "mute", on: v }) }
            Toggle { ui: panel; text: "Sounds for windows"; on: !!panel.cfg.window_sounds; onFlip: v => panel.set("window_sounds", v) }
            Toggle { ui: panel; text: "A hello when you log in"; on: panel.cfg.welcome !== false; onFlip: v => panel.set("welcome", v) }
            Toggle { ui: panel; text: "The volume climbs a scale"; on: panel.cfg.volume_scale !== false; onFlip: v => panel.set("volume_scale", v) }
            Title { ui: panel; icon: "music"; text: "Each sound"; hint: "What every event plays: what the skin gives it, Plectrum's own, silence, or any sound in the skin. The play button plays it." }
            Repeater {
                model: Object.keys(panel.mix.events || {})
                Column {
                    id: ev
                    required property string modelData
                    required property int index
                    readonly property var keys: panel.mix.events[modelData][1]
                    readonly property string pick: panel.mix.sounds ? panel.mix.sounds[keys[0]] || "" : ""
                    function play() {
                        const p = pick;
                        if (p === "silent") return;
                        panel.link.send({ c: "preview", what: p === "plectrum" ? "plectrum:" + keys[0] : p.indexOf("s:") === 0 ? p : keys[0] });
                    }
                    width: sc.width
                    Item {
                        width: parent.width; height: 46 * panel.u
                        Rectangle {
                            id: play
                            anchors.verticalCenter: parent.verticalCenter
                            width: 38 * panel.u; height: width; radius: width / 2
                            color: playArea.containsMouse ? panel.look.c.accent : panel.look.c.b3
                            Accessible.name: "Play " + panel.mix.events[ev.modelData][0]
                            Accessible.role: Accessible.Button
                            Glyph { anchors.centerIn: parent; width: 14 * panel.u; name: "play"; ink: playArea.containsMouse ? "#1a1420" : "white" }
                            MouseArea { id: playArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ev.play() }
                        }
                        Text { x: 52 * panel.u; anchors.verticalCenter: parent.verticalCenter; text: panel.mix.events[ev.modelData][0]; font { family: panel.look.font; weight: 700; pixelSize: 20 * panel.u } color: "white" }
                        Text {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            visible: ev.pick.indexOf("s:") === 0
                            text: ev.pick.slice(2)
                            font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: panel.look.c.dim
                        }
                    }
                    Chips {
                        ui: panel
                        x: 52 * panel.u; width: parent.width - x
                        value: ev.pick.indexOf("s:") === 0 ? "pick" : ev.pick
                        options: [["", "Skin's"], ["plectrum", "Plectrum"], ["silent", "Silent"], ["pick", "Pick one…"]]
                        onPick: v => {
                            if (v === "pick") { sc.open = sc.open === ev.modelData ? "" : ev.modelData; panel.link.send({ c: "samples" }); return; }
                            panel.link.send({ c: "eventsound", event: ev.modelData, pick: v });
                        }
                    }
                    Flow {          // every sound in the skin
                        visible: sc.open === ev.modelData
                        x: 52 * panel.u; width: parent.width - x
                        spacing: 6 * panel.u
                        bottomPadding: 8 * panel.u
                        Text { visible: panel.samples.length === 0; text: "This skin has no sounds of its own."; font { family: panel.look.font; weight: 600; pixelSize: 17 * panel.u } color: panel.look.c.dim }
                        Repeater {
                            model: sc.open === ev.modelData ? panel.samples : []
                            Rectangle {
                                id: smp
                                required property string modelData
                                readonly property bool on: ev.pick === "s:" + modelData
                                width: smpText.implicitWidth + 28 * panel.u; height: 36 * panel.u; radius: height / 2
                                color: on ? panel.look.c.accent : smpArea.containsMouse ? panel.look.c.b2 : panel.look.c.b3
                                Text { id: smpText; anchors.centerIn: parent; text: smp.modelData; font { family: panel.look.font; weight: 600; pixelSize: 16 * panel.u } color: smp.on ? "#1a1420" : "white" }
                                MouseArea {
                                    id: smpArea
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: panel.link.send({ c: "preview", what: "s:" + smp.modelData })
                                    onClicked: { panel.link.send({ c: "eventsound", event: ev.modelData, pick: "s:" + smp.modelData }); sc.open = ""; }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ taskbar
    Component {
        id: taskbarTab
        Column {
            id: tc
            readonly property string style: panel.cfg.task_style || "circles"
            readonly property string titles: panel.cfg.task_titles || "auto"
            spacing: 8 * panel.u
            Rectangle {     // KDE's is still there, and nothing on this page does anything to it
                visible: !panel.ownBar
                width: parent.width; height: Math.max(why.height, use.height) + 32 * panel.u; radius: 12 * panel.u
                color: panel.look.c.b4
                border { width: 2 * panel.u; color: panel.look.c.accent }
                Column {
                    id: why
                    anchors { left: parent.left; leftMargin: 24 * panel.u; right: use.left; rightMargin: 16 * panel.u; verticalCenter: parent.verticalCenter }
                    spacing: 3 * panel.u
                    Text { width: parent.width; wrapMode: Text.Wrap; text: "Your panel has another taskbar"; font { family: panel.look.font; weight: 700; pixelSize: 22 * panel.u } color: "white" }
                    Text { width: parent.width; wrapMode: Text.Wrap; text: "This page is about Plectrum's. It can take the place of KDE's and keep your pins. The desktop is gone for a few seconds."; font { family: panel.look.font; weight: 600; pixelSize: 17 * panel.u } color: panel.look.c.dim }
                }
                Pill { id: use; ui: panel; strong: true; enabled: !panel.taking; text: panel.taking ? "One moment…" : "Use Plectrum's"; anchors { right: parent.right; rightMargin: 18 * panel.u; verticalCenter: parent.verticalCenter } onClicked: { panel.taking = true; panel.link.send({ c: "bar", "do": "take" }); } }
            }
            Title { ui: panel; icon: "palette"; text: "Style"; hint: "Every change shows on your taskbar at once. For another panel: right-click it, Add Widgets, Plectrum Taskbar." }
            BarStyles {
                width: parent.width
                ui: panel; value: tc.style; own: (panel.cfg.task_colours || "combo") !== "accent"
                moving: panel.shown && panel.tab === "taskbar"
                onPicked: v => panel.set("task_style", v)
            }
            Item { width: 1; height: 4 * panel.u }
            Chips { ui: panel; text: "Colours"; value: panel.cfg.task_colours || "combo"; options: [["combo", "The skin's combo"], ["accent", "Accent"], ["app", "Each app's own"]]; onPick: v => panel.set("task_colours", v) }
            Chips { ui: panel; text: "Size"; value: panel.cfg.task_size || "normal"; options: [["small", "Small"], ["normal", "Normal"], ["large", "Large"]]; onPick: v => panel.set("task_size", v) }
            Chips { ui: panel; text: "Window titles"; value: tc.titles !== "auto" ? tc.titles : tc.style === "plates" ? "all" : "off"; options: [["off", "None"], ["active", "The window in front"], ["all", "Every window"]]; onPick: v => panel.set("task_titles", v) }
            Chips { ui: panel; text: "Place"; value: panel.cfg.task_align || "start"; options: [["start", "At the start"], ["centre", "In the middle"]]; onPick: v => panel.set("task_align", v) }
            Chips { ui: panel; text: "The bar itself"; value: panel.cfg.panel || "slim"; options: [["slim", "Slim"], ["floating", "Floating"], ["toolbar", "Toolbar"]]; onPick: v => panel.set("panel", v) }
            Toggle { ui: panel; text: "Bounce to the beat"; hint: "The window in front moves with your music"; on: panel.cfg.task_beat !== false; onFlip: v => panel.set("task_beat", v) }
            Toggle { ui: panel; text: "Numbers"; hint: "Shows which app Meta+1 to Meta+9 opens"; on: panel.cfg.task_numbers === true; onFlip: v => panel.set("task_numbers", v) }
            Title { ui: panel; icon: "link"; text: "Windows"; hint: "Drag an app to move it. Right-click one to pin it, or for what it can do." }
            Chips { ui: panel; text: "When you point at an app"; value: panel.cfg.task_preview || "pictures"; options: [["pictures", "Live pictures"], ["names", "Names"], ["off", "Nothing"]]; onPick: v => panel.set("task_preview", v) }
            Chips { ui: panel; text: "Middle click"; value: panel.cfg.task_middle || "new"; options: [["new", "Opens another window"], ["close", "Closes it"], ["off", "Nothing"]]; onPick: v => panel.set("task_middle", v) }
            Toggle { ui: panel; text: "One tile for each app"; hint: "An app with several windows counts them like a combo: 2x, 3x"; on: panel.cfg.task_group !== false; onFlip: v => panel.set("task_group", v) }
            Toggle { ui: panel; text: "Only this virtual desktop"; on: panel.cfg.task_desktop !== false; onFlip: v => panel.set("task_desktop", v) }
            Toggle { ui: panel; text: "The wheel goes through the windows"; on: panel.cfg.task_wheel !== false; onFlip: v => panel.set("task_wheel", v) }
            Toggle { ui: panel; text: "Peek at a window"; hint: "Point at a picture and the other windows turn to glass"; on: panel.cfg.task_peek !== false; onFlip: v => panel.set("task_peek", v) }
        }
    }

    // ------------------------------------------------------------------ windows
    Component {
        id: windowsTab
        Column {
            spacing: 8 * panel.u
            Title { ui: panel; icon: "bolt"; text: "Motion"; hint: "Switch one off and that part moves the way KDE does it." }
            Toggle { ui: panel; text: "Fly into the hit circle"; hint: "A window you minimise drops into its circle on the taskbar, and comes out of it again"; on: panel.cfg.fly !== false; onFlip: v => panel.set("fly", v) }
            Toggle { ui: panel; text: "Popups grow from what you clicked"; hint: "Menus, the panel's popups and tooltips"; on: panel.cfg.grow !== false; onFlip: v => panel.set("grow", v) }
            Toggle { ui: panel; text: "Virtual desktops glide"; hint: "The windows slide past one after another, and a pill shows which desktop you are on"; on: panel.cfg.glide !== false; onFlip: v => panel.set("glide", v) }
            Toggle { ui: panel; text: "A new skin comes as a wave"; hint: "It runs over the desktop from the point where you picked it"; on: panel.cfg.wave !== false; onFlip: v => panel.set("wave", v) }
            Toggle { ui: panel; text: "Snap zones"; hint: "Drag a window to an edge and a zone shows where it will land. This one changes at your next login."; on: panel.cfg.snap_zone !== false; onFlip: v => panel.set("snap_zone", v) }
            Title { ui: panel; icon: "layers"; text: "Finding a window" }
            Toggle { ui: panel; text: "Alt+Tab as a song select"; hint: "Off gives you KDE's own switcher"; on: panel.cfg.switcher !== false; onFlip: v => panel.set("switcher", v) }
            Toggle { ui: panel; text: "The overview as beatmap cards"; hint: "Meta+W shows every window. Off gives you KDE's own overview"; on: panel.cfg.overview !== false; onFlip: v => panel.set("overview", v) }
            Title { ui: panel; icon: "palette"; text: "KDE's apps" }
            Toggle {
                ui: panel; text: "Buttons and switches like osu!lazer's"
                hint: panel.cfg.union ? "In Dolphin, System Settings and KDE's other apps, in your skin's colours. Union, KDE's new style engine, draws them, and it is still young: an app may have a rough spot."
                    : "This needs Union, KDE's new style engine. It comes with Plasma 6.7 and later, and some systems have it as a package called union."
                enabled: !!panel.cfg.union || panel.cfg.app_style === true
                on: panel.cfg.app_style === true; onFlip: v => panel.set("app_style", v)
            }
        }
    }

    // ------------------------------------------------------------------ popups, breaks, and what comes up when you leave
    Component {
        id: popupsTab
        Column {
            spacing: 8 * panel.u
            Toggle { ui: panel; text: "Notifications like osu!'s"; hint: "They slide in at the side, and a file being copied fills a ring. KDE keeps its list of them as before."; on: panel.cfg.toasts !== false; onFlip: v => panel.set("toasts", v) }
            Toggle { ui: panel; text: "Volume, brightness and keys"; hint: "A ring over every window, in place of KDE's bar. On a Plasma before 6.8 this changes at your next login."; on: panel.cfg.osd !== false; onFlip: v => panel.set("osd", v) }
            Title { ui: panel; icon: "mug"; text: "Break time"; hint: "osu! gives you a break in a long song. This does it for a long stretch of work: a countdown over the screen, and you can skip it." }
            Toggle { ui: panel; text: "Remind me to take breaks"; on: panel.cfg.break_time === true; onFlip: v => panel.set("break_time", v) }
            Chips { ui: panel; visible: panel.cfg.break_time === true; text: "After"; value: panel.cfg.break_after || "60"; options: [["30", "30 min"], ["45", "45 min"], ["60", "1 hour"], ["90", "1½ hours"], ["120", "2 hours"]]; onPick: v => panel.set("break_after", v) }
            Chips { ui: panel; visible: panel.cfg.break_time === true; text: "For"; value: panel.cfg.break_length || "5"; options: [["1", "1 min"], ["3", "3 min"], ["5", "5 min"], ["10", "10 min"]]; onPick: v => panel.set("break_length", v) }
            Pill { ui: panel; icon: "play"; text: "Show me one"; tone: 1; onClicked: panel.link.send({ c: "break", do: "try" }) }
            Title { ui: panel; icon: "logout"; text: "Leaving" }
            Toggle { ui: panel; text: "Results when you leave"; hint: "Your day as a results screen when you log out, restart or shut down. Off gives you KDE's own question."; on: panel.cfg.results !== false; onFlip: v => panel.set("results", v) }
            Toggle { ui: panel; text: "Lock screen with the circle"; hint: "KDE still asks for your password and checks it. Switching this on counts from your next login."; on: panel.cfg.lock !== false; onFlip: v => panel.set("lock", v) }
        }
    }

    // ------------------------------------------------------------------ desktop
    Component {
        id: desktopTab
        Column {
            id: dc
            spacing: 8 * panel.u
            Title { ui: panel; icon: "droplet"; text: "Accent colour"; hint: "The skin's own, or one you like better. Menus, buttons and the window frames follow it." }
            Flow {
                width: parent.width
                spacing: 8 * panel.u
                Repeater {
                    model: [""].concat(panel.look.c.combo.slice(0, 4), ["#ff66ab", "#66ccff", "#b3ff66", "#ffcc22", "#ff6666", "#8c66ff", "#66ffcc", "#ffffff"]).map(c => c.toLowerCase()).filter((c, i, all) => all.indexOf(c) === i)
                    Rectangle {
                        id: sw
                        required property string modelData
                        readonly property bool on: (panel.cfg.accent || "") === modelData.toLowerCase()
                        width: modelData ? 46 * panel.u : ownText.implicitWidth + 30 * panel.u; height: 46 * panel.u; radius: height / 2
                        color: modelData || panel.look.c.b3
                        border { width: on ? 4 * panel.u : swArea.containsMouse ? 2 * panel.u : 0; color: "white" }
                        scale: swArea.containsMouse ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                        Accessible.name: modelData ? "Accent " + modelData : "The skin's own accent"
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: on
                        Text { id: ownText; visible: !sw.modelData; anchors.centerIn: parent; text: "the skin's"; font { family: panel.look.font; weight: 700; pixelSize: 17 * panel.u } color: "white" }
                        MouseArea { id: swArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: panel.link.sound("hover", 3); onClicked: { if (!sw.on) { panel.set("accent", sw.modelData.toLowerCase()); panel.link.sound("select", 2); } } }
                    }
                }
                Rectangle {
                    width: 140 * panel.u; height: 46 * panel.u; radius: height / 2
                    color: panel.look.c.b6
                    TextInput {
                        id: hex
                        anchors { fill: parent; leftMargin: 18 * panel.u; rightMargin: 18 * panel.u }
                        verticalAlignment: TextInput.AlignVCenter
                        font { family: panel.look.font; weight: 600; pixelSize: 18 * panel.u }
                        color: "white"; selectionColor: panel.look.c.accent; maximumLength: 7
                        validator: RegularExpressionValidator { regularExpression: /#?[0-9a-fA-F]{0,6}/ }
                        onAccepted: { const v = (text[0] === "#" ? text : "#" + text).toLowerCase(); if (/^#[0-9a-f]{6}$/.test(v)) panel.set("accent", v); }
                        Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "#rrggbb"; font: parent.font; color: "#80ffffff" }
                    }
                }
            }
            Title { ui: panel; icon: "image"; text: "Wallpaper and clock" }
            Toggle { ui: panel; text: "Show my own wallpaper"; on: panel.ownWallpaper; onFlip: v => panel.configure("ownWallpaper", v) }
            Toggle { ui: panel; text: "12-hour clock"; on: panel.hour12; onFlip: v => panel.configure("hour12", v) }
            Toggle { ui: panel; text: "Offer new skins"; hint: "When an .osk lands in Downloads or osu!lazer exports one, ask whether to wear it"; on: panel.cfg.watch_downloads !== false; onFlip: v => panel.set("watch_downloads", v) }
            Title {
                ui: panel; icon: "download"; text: "Updates"
                hint: {
                    const up = panel.update, mine = up.have ? "You have version " + up.have + ". " : "";
                    return up.busy ? mine + "Asking GitHub…" : up.state === "new" ? mine + "There is a newer one." : up.state === "current" ? mine + "That is the newest."
                        : up.state === "offline" ? mine + "GitHub did not answer." : up.state === "unsure" ? "Nobody noted which version this is. Update once and it shows here." : mine;
                }
            }
            Row {
                spacing: 10 * panel.u
                Pill { ui: panel; visible: panel.update.state === "new" || panel.update.state === "unsure"; strong: true; icon: "download"; text: "Update"; onClicked: panel.link.send({ c: "update", do: "get" }) }
                Pill { ui: panel; enabled: !panel.update.busy; icon: "restart"; text: "Look now"; onClicked: panel.link.send({ c: "update", do: "look" }) }
            }
            Toggle { ui: panel; text: "Look for updates at login"; hint: "Asks GitHub, and shows a button at the top of the settings when there is a newer Plectrum. Nothing is installed by itself."; on: panel.cfg.update_check !== false; onFlip: v => panel.set("update_check", v) }
            Item { width: 1; height: 6 * panel.u }
            Rectangle {
                width: parent.width; height: 58 * panel.u; radius: 12 * panel.u
                color: sys.containsMouse ? panel.look.c.b2 : panel.look.c.b3
                Text { anchors.centerIn: parent; text: "KDE System Settings"; font { family: panel.look.font; weight: 700; pixelSize: 22 * panel.u } color: "white" }
                MouseArea { id: sys; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: panel.link.sound("hover", 1); onClicked: { panel.link.sound("launch"); panel.system(); } }
            }
        }
    }
}
