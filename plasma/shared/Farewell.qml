import QtQuick
import org.kde.kirigami as Kirigami

// "See you next time!": the day in numbers before you go, as osu!'s results screen. The numbers count up one after
// another, the ring runs to the terminal's accuracy and the grade lands on it. Enter or a click is always quicker.
Item {
    id: bye
    property var look
    property var link
    property real u: 1
    property bool shown: false
    property bool calm: false
    property bool hour12: false
    property var acts: []               // the buttons, the first one is what Enter does: { id, text, icon }
    property string note: ""            // under the buttons
    signal picked(string id)
    signal stay

    readonly property var st: link.stats || ({})
    readonly property var day: st.today || ({ minutes: 0, plays: 0, best: 0 })
    readonly property bool graded: !!st.grade
    property var apps: []
    readonly property var rows: [{ name: "Time here", to: day.minutes, f: hm }, { name: "Songs", to: day.plays, f: v => String(Math.round(v)) }]
        .concat(graded ? [{ name: "Best combo", to: day.best, f: v => Math.round(v) + "x" }, { name: "Commands right", to: st.accuracy, f: v => v.toFixed(1) + "%" }] : [])
    function hm(m) { m = Math.round(m); const h = Math.floor(m / 60); return h ? h + "h " + String(m % 60).padStart(2, "0") + "m" : m + "m"; }

    // everything is a function of the time since it opened, so a click can jump to the end
    readonly property int whole: 3400
    readonly property int stamp: 2250           // the grade lands
    property real t: 0
    function part(from, len) { return Math.max(0, Math.min(1, (t - from) / len)); }
    function out(p) { return 1 - Math.pow(1 - p, 3); }
    function spring(p) { return 1 + 1.6 * Math.pow(p - 1, 3) + 0.6 * Math.pow(p - 1, 2); }
    NumberAnimation { id: run; target: bye; property: "t"; from: 0; to: bye.whole; duration: bye.whole }
    property int ticked: 0
    onTChanged: {
        while (run.running && ticked < rows.length && t > 350 + ticked * 260) link.sound("rowhover", ticked++);
        if (ticked < 100 && t >= stamp && shown) { ticked = 100; link.sound(graded ? "hit" : "select", 4); }
    }
    onShownChanged: {
        run.stop();
        if (!shown) return;
        t = 0; ticked = 0;
        link.send({ c: "board" });
        run.start();
    }
    function skip() { if (t < stamp) { run.stop(); t = whole; } }
    function enter() { if (acts.length) picked(acts[0].id); }
    Connections {
        target: bye.link
        function onMessage(m) { if (m.t === "board") bye.apps = (m.rows || []).filter(r => r.today >= 60).slice(0, 3); }
    }

    opacity: shown ? 1 : 0
    visible: opacity > 0
    enabled: shown
    Behavior on opacity { NumberAnimation { duration: 260 } }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#f2100d18" }
            GradientStop { position: 0.4; color: "#f2100d18" }
            GradientStop { position: 1; color: "#b0100d18" }
        }
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: bye.skip() }

    Item {
        id: page
        anchors.centerIn: parent
        width: 1920 * bye.u; height: 1080 * bye.u
        Text {
            x: 131 * bye.u; y: 74 * bye.u
            text: "See you next time!"
            font { family: bye.look.round; weight: 600; pixelSize: 82 * bye.u }
            color: "white"
        }
        Text {
            x: 134 * bye.u; y: 186 * bye.u
            text: new Date().toLocaleDateString(bye.look.words, "dddd d MMMM")
            font { family: bye.look.font; weight: 600; pixelSize: 41 * bye.u }
            color: "white"; opacity: 0.7
        }
        Grid {
            id: numbers
            x: 131 * bye.u; y: 320 * bye.u
            columns: 2; columnSpacing: 55 * bye.u; rowSpacing: 36 * bye.u
            Repeater {
                model: bye.rows
                Column {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property real p: bye.part(350 + index * 260, 500)
                    width: 343 * bye.u
                    opacity: Math.min(1, p * 1.7)
                    transform: Translate { x: -47 * bye.u * (1 - bye.spring(cell.p)) }
                    Text { text: cell.modelData.name; font { family: bye.look.font; weight: 600; pixelSize: 33 * bye.u } color: "white"; opacity: 0.7 }
                    Text {
                        text: cell.modelData.f((cell.modelData.to || 0) * bye.out(bye.part(350 + cell.index * 260, 900)))
                        font { family: bye.look.round; weight: 600; pixelSize: 70 * bye.u; features: ({ "tnum": 1 }) }
                        color: "white"
                    }
                }
            }
        }
        Column {        // the apps you were in most
            x: 131 * bye.u; y: numbers.y + numbers.height + 62 * bye.u
            spacing: 18 * bye.u
            Repeater {
                model: bye.apps
                Item {
                    id: app
                    required property var modelData
                    required property int index
                    readonly property real p: bye.out(bye.part(1390 + index * 140, 900))
                    width: 741 * bye.u; height: 70 * bye.u
                    opacity: bye.part(1390 + index * 140, 250)
                    Kirigami.Icon { width: 70 * bye.u; height: width; source: app.modelData.icon || "application-x-executable" }
                    Rectangle {
                        id: bar
                        x: 97 * bye.u; anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(height, 480 * bye.u * app.modelData.today / Math.max(1, bye.apps[0].today)) * app.p
                        height: 29 * bye.u; radius: height / 2
                        color: bye.look.combo(app.index)
                    }
                    Text {
                        anchors { left: bar.right; leftMargin: 26 * bye.u; verticalCenter: parent.verticalCenter }
                        text: bye.hm(app.modelData.today / 60)
                        font { family: bye.look.font; weight: 600; pixelSize: 33 * bye.u }
                        color: "white"; opacity: 0.85
                    }
                }
            }
        }
        Item {          // the grade
            id: medallion
            x: parent.width - width - 156 * bye.u; y: 109 * bye.u
            width: 702 * bye.u; height: width
            Arc {
                anchors.fill: parent
                thick: 46 * bye.u; rest: "#22ffffff"; ink: bye.look.c.accent
                value: (bye.graded ? (bye.st.accuracy || 0) / 100 : 1) * bye.out(bye.part(350, 1900))
            }
            Rectangle {
                readonly property real p: bye.part(bye.stamp + 110, 600)
                visible: !bye.calm && p > 0 && p < 1
                anchors.centerIn: parent
                width: parent.width * 0.52 * (1 + bye.out(p)); height: width; radius: width / 2
                color: "transparent"
                border { width: 18 * bye.u * (1 - p); color: grade.tone }
                opacity: 1 - p
            }
            Grade {
                id: grade
                readonly property real p: bye.part(bye.stamp - 140, 450)
                anchors.centerIn: parent
                look: bye.look; u: bye.u; size: 360 * bye.u
                grade: bye.st.grade || ""
                opacity: Math.min(1, p * 2.5)
                scale: 1 + (bye.calm ? 0.3 : 1.4) * (1 - bye.spring(p))
            }
            Circle {    // no terminal, no grade: the desktop's own circle
                visible: !bye.graded
                anchors.centerIn: parent
                width: 470 * bye.u
                look: bye.look; time: bye.t / 1000
                label: Qt.formatTime(new Date(), bye.hour12 ? "h:mm ap" : "hh:mm").replace(/ ?[ap]\.?m\.?$/i, "")
                scale: bye.spring(bye.part(500, 600)) * 0.3 + 0.7
                opacity: bye.part(500, 200)
            }
        }
        Row {
            id: ways
            readonly property real p: bye.part(900, 420)
            anchors.horizontalCenter: medallion.horizontalCenter
            y: 895 * bye.u + 39 * bye.u * (1 - bye.out(p))
            spacing: 35 * bye.u
            opacity: p
            // KDE's logout screen can offer five: then they do not all fit under the ring
            transform: Translate { x: Math.min(0, page.width - 100 * bye.u - (ways.x + ways.width)) }
            Repeater {
                model: bye.acts.concat([{ id: "", text: "Stay" }])
                Way { required property var modelData; required property int index; text: modelData.text; icon: modelData.icon || ""; strong: index === 0; no: index; onClicked: modelData.id ? bye.picked(modelData.id) : bye.stay() }
            }
        }
        Text {
            anchors { horizontalCenter: medallion.horizontalCenter; top: ways.bottom; topMargin: 22 * bye.u }
            width: Math.min(implicitWidth, 900 * bye.u); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
            text: bye.note
            font { family: bye.look.font; weight: 600; pixelSize: 25 * bye.u }
            color: "white"; opacity: 0.75 * ways.p
        }
    }

    component Way: MouseArea {
        id: way
        property string text
        property string icon
        property bool strong: false
        property int no: 0
        width: name.width + 2 * 62 * bye.u; height: 90 * bye.u
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        Accessible.name: text; Accessible.role: Accessible.Button
        scale: pressed ? 0.95 : containsMouse ? 1.05 : 1
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
        onEntered: bye.link.sound("hover", no)
        Slant {
            anchors.fill: parent
            radius: 22 * bye.u
            color: way.strong ? bye.look.c.accent : way.containsMouse ? "#4dffffff" : "#33ffffff"
        }
        Row {
            id: name
            anchors.centerIn: parent
            spacing: 16 * bye.u
            Glyph { visible: way.icon !== ""; anchors.verticalCenter: parent.verticalCenter; width: 34 * bye.u; name: way.icon || "play"; ink: way.strong ? "#1a1420" : "#ffffff" }
            Text { text: way.text; font { family: bye.look.round; weight: 600; pixelSize: 43 * bye.u } color: way.strong ? "#1a1420" : "white" }
        }
    }
}
