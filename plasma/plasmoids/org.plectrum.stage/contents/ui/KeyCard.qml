import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

// The keys that switch something: osu!'s card at the bottom, what it is, what it is now, and a dot for on and one for off.
Item {
    id: card
    property var look
    property real u: 1
    property bool up: false
    property string title: ""
    property string text: ""
    property string icon: ""
    property bool dots: false
    property bool on: false

    Rectangle {
        id: box
        width: Math.min(parent.width - 40 * card.u, Math.max(420 * card.u, rows.implicitWidth + 90 * card.u)); height: rows.implicitHeight + 48 * card.u
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - 90 * card.u + (card.up ? 0 : 46 * card.u)
        scale: card.up ? 1 : 0.9
        opacity: card.up ? 1 : 0
        radius: 22 * card.u
        color: Qt.alpha(card.look.c.b6, 0.97)
        border { width: 1; color: "#30ffffff" }
        Behavior on y { NumberAnimation { duration: card.up ? 380 : 250; easing.type: card.up ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.3 } }
        Behavior on scale { NumberAnimation { duration: card.up ? 380 : 250; easing.type: card.up ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.3 } }
        Behavior on opacity { NumberAnimation { duration: card.up ? 140 : 250 } }
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 1; shadowColor: "#b0000000"; shadowVerticalOffset: 8 * card.u }

        Column {
            id: rows
            anchors.centerIn: parent
            spacing: 6 * card.u
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: text !== ""
                text: card.title
                font { family: card.look.font; weight: 600; pixelSize: Math.max(1, 21 * card.u) }
                color: "white"; opacity: 0.75
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 16 * card.u
                Kirigami.Icon { visible: card.icon !== ""; source: card.icon; width: 40 * card.u; height: width; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    width: Math.min(implicitWidth, card.width - 180 * card.u)
                    text: card.text
                    maximumLineCount: 3; wrapMode: Text.Wrap; elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    font { family: card.look.round; weight: 600; pixelSize: Math.max(1, (card.text.length > 24 ? 27 : 38) * card.u) }
                    color: "white"
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: card.dots
                topPadding: 6 * card.u
                spacing: 10 * card.u
                Repeater {
                    model: 2
                    Rectangle {
                        required property int index
                        readonly property bool lit: (index === 1) === card.on
                        width: 36 * card.u; height: 8 * card.u; radius: height / 2
                        color: lit ? card.look.c.accent : "#38ffffff"
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }
                }
            }
        }
    }
}
