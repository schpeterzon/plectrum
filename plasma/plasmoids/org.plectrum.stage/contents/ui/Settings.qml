import QtQuick
import "shared"

// Slides in from the left, like osu!'s. Six tabs: skin, mix, pointer, mods, sound, desktop.
Item {
    id: panel
    property var look
    property var link
    property real u: 1
    property bool shown: false
    property bool ownWallpaper: false
    property bool hour12: false
    property bool trail: true
    property string tab: "skin"
    readonly property alias picker: picker
    readonly property var cfg: link.config
    property var mix: ({ parts: {}, sounds: {}, names: {}, loadouts: [], favourites: [], events: {} })
    property var samples: []
    signal touched
    signal configure(string key, bool value)
    signal system

    function set(key, value) { link.send({ c: "set", k: key, v: value }); }
    function skinName(id) {
        if (id === "default") return "Plectrum";
        const s = picker.skins.find(x => x.id === id);
        return s ? s.name : "a skin that is gone";
    }
    Connections {
        target: panel.link
        function onMessage(m) {
            if (m.t === "mix") panel.mix = m;
            else if (m.t === "samples") panel.samples = m.list || [];
            else if (m.t === "exported") note.say(m.error ? m.error : "Saved " + m.file + " in your Downloads", !!m.error);
        }
    }

    width: 620 * u
    visible: x > -width
    enabled: shown
    Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutExpo } }

    Rectangle { anchors.fill: parent; color: panel.look.c.b5 }
    Rectangle { anchors.left: parent.right; width: 26 * panel.u; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#70000000" } GradientStop { position: 1; color: "transparent" } } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: panel.touched(); onWheel: w => panel.touched() }

    Column {
        id: head
        x: 36 * panel.u; y: 28 * panel.u; width: parent.width - 72 * panel.u
        spacing: 14 * panel.u
        Text { text: "settings"; font { family: panel.look.font; weight: 700; pixelSize: 46 * panel.u } color: "white" }
        Row {
            id: tabs
            spacing: 6 * panel.u
            Repeater {
                model: [["skin", "palette", "Skin"], ["mix", "layers", "Mix"], ["pointer", "pointer", "Pointer"], ["mods", "mods", "Mods"], ["sound", "sound", "Sound"], ["desktop", "desktop", "Desktop"]]
                Rectangle {
                    id: tb
                    required property var modelData
                    required property int index
                    readonly property bool on: panel.tab === modelData[0]
                    width: (head.width - 30 * panel.u) / 6; height: 70 * panel.u; radius: 12 * panel.u
                    color: on ? panel.look.c.accent : tArea.containsMouse ? panel.look.c.b2 : panel.look.c.b3
                    Behavior on color { ColorAnimation { duration: 130 } }
                    Accessible.name: modelData[2]
                    Accessible.role: Accessible.PageTab
                    Accessible.selected: on
                    Column {
                        anchors.centerIn: parent
                        spacing: 4 * panel.u
                        Glyph { anchors.horizontalCenter: parent.horizontalCenter; width: 24 * panel.u; name: tb.modelData[1]; ink: tb.on ? "#1a1420" : String(panel.look.c.accent) }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: tb.modelData[2]; font { family: panel.look.font; weight: 700; pixelSize: 15 * panel.u } color: tb.on ? "#1a1420" : "white" }
                    }
                    MouseArea {
                        id: tArea
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: panel.link.sound("hover", tb.index)
                        onClicked: {
                            if (tb.on) return;
                            panel.link.sound("select", tb.index % 4);
                            panel.tab = tb.modelData[0];
                            if (panel.tab === "sound") panel.link.send({ c: "samples" });
                            panel.touched();
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ skin
    SkinList {
        id: picker
        visible: panel.tab === "skin"
        anchors { top: head.bottom; topMargin: 18 * panel.u; left: head.left; right: head.right; bottom: parent.bottom; bottomMargin: 26 * panel.u }
        look: panel.look; link: panel.link; u: panel.u
        onTouched: panel.touched()
    }

    // ------------------------------------------------------------------ the other tabs scroll
    Flickable {
        id: page
        visible: panel.tab !== "skin"
        anchors { top: head.bottom; topMargin: 12 * panel.u; left: head.left; right: head.right; bottom: parent.bottom; bottomMargin: 20 * panel.u }
        clip: true
        contentHeight: body.item ? body.item.height + 20 * panel.u : 0
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: panel.touched()
        Loader {
            id: body
            width: page.width - 18 * panel.u
            sourceComponent: ({ mix: mixTab, pointer: pointerTab, mods: modsTab, sound: soundTab, desktop: desktopTab })[panel.tab] || null
            onSourceComponentChanged: page.contentY = 0
        }
        Rectangle {         // a scroll bar, when there is more
            visible: page.contentHeight > page.height
            x: page.width - width; y: page.contentY + page.visibleArea.yPosition * page.height
            width: 5 * panel.u; height: page.visibleArea.heightRatio * page.height; radius: width / 2
            color: panel.look.c.b2
        }
    }
    Rectangle {     // a short note at the bottom (an export finished)
        id: note
        function say(text, bad) { words.text = text; color = bad ? "#a03050" : panel.look.c.b3; up = true; hide.restart(); }
        property bool up: false
        Timer { id: hide; interval: 5000; onTriggered: note.up = false }
        anchors.horizontalCenter: parent.horizontalCenter
        y: up ? parent.height - height - 22 * panel.u : parent.height + 10
        Behavior on y { NumberAnimation { duration: 400; easing.type: Easing.OutExpo } }
        width: Math.min(parent.width - 60 * panel.u, words.implicitWidth + 50 * panel.u); height: 54 * panel.u; radius: 12 * panel.u
        color: panel.look.c.b3
        visible: y < parent.height
        Text { id: words; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 40 * panel.u); elide: Text.ElideMiddle; textFormat: Text.PlainText; font { family: panel.look.font; weight: 700; pixelSize: 19 * panel.u } color: "white" }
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
            Title { ui: panel; icon: "pointer"; text: "Pointer" }
            Toggle { ui: panel; text: "Pointer from the skin"; on: panel.cfg.skin_cursor !== false; onFlip: v => panel.set("skin_cursor", v) }
            Chips { ui: panel; text: "Size"; value: panel.cfg.cursor_size ?? 0; options: [[0, "As KDE has it"], [24, "Small"], [32, "Medium"], [48, "Large"], [64, "Huge"], [96, "Giant"]]; onPick: v => panel.set("cursor_size", String(v)) }
            Chips { ui: panel; text: "Turning"; value: panel.cfg.cursor_spin || "skin"; options: [["skin", "As the skin says"], ["spin", "Always"], ["still", "Never"]]; onPick: v => panel.set("cursor_spin", v) }
            Toggle { ui: panel; text: "The skin's middle dot"; hint: "cursormiddle, on top of the pointer, if the skin has one"; on: panel.cfg.cursor_middle !== false; onFlip: v => panel.set("cursor_middle", v) }
            Title { ui: panel; icon: "bolt"; text: "Trail and clicks"; hint: "On the desktop, behind your windows." }
            Chips {
                ui: panel; text: "Trail"; value: panel.trail ? panel.cfg.trail || "skin" : "off"
                options: [["skin", "The skin's"], ["smoke", "Smoke"], ["comet", "Comet"], ["combo", "Combo colours"], ["off", "Off"]]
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
            Title { ui: panel; icon: "mods"; text: "Mods"; hint: "osu!'s mods, for the desktop. Wear as many as you like; Easy and Hard Rock, and Nightcore and Daycore, cannot go together." }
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
                Toggle { ui: panel; text: "Only my favourites"; hint: "Mark them with the heart in the Skin tab"; visible: panel.cfg.autopilot !== "daynight"; on: !!panel.cfg.favourites_only; onFlip: v => panel.set("favourites_only", v) }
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

    // ------------------------------------------------------------------ sound
    Component {
        id: soundTab
        Column {
            id: sc
            property string open: ""        // the event whose skin sounds are listed
            spacing: 6 * panel.u
            Title { ui: panel; icon: "sound"; text: "Sound" }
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
            Chips { ui: panel; text: "Panel"; value: panel.cfg.panel || "slim"; options: [["slim", "Slim"], ["floating", "Floating"], ["toolbar", "Toolbar"]]; onPick: v => panel.set("panel", v) }
            Title { ui: panel; icon: "desktop"; text: "Desktop" }
            Toggle { ui: panel; text: "Show my own wallpaper"; on: panel.ownWallpaper; onFlip: v => panel.configure("ownWallpaper", v) }
            Toggle { ui: panel; text: "12-hour clock"; on: panel.hour12; onFlip: v => panel.configure("hour12", v) }
            Toggle { ui: panel; text: "Offer new skins"; hint: "When an .osk lands in Downloads or osu!lazer exports one, ask whether to wear it"; on: panel.cfg.watch_downloads !== false; onFlip: v => panel.set("watch_downloads", v) }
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
