// A name typed with xochitl's keyboard, above it: a deck, an opponent.
import QtQuick

Rectangle {
    id: panel
    color: "white"
    border.width: 3
    visible: false
    height: 230

    property string kind: ""
    property string label: ""
    signal apply(string kind, string text)

    function open(kind, label, current) {
        panel.kind = kind
        panel.label = label
        input.text = current
        visible = true
        input.forceActiveFocus()
        Qt.inputMethod.show()
    }

    function close() {
        Qt.inputMethod.hide()
        visible = false
    }

    MouseArea { anchors.fill: parent }

    Column {
        anchors { fill: parent; margins: 24 }
        spacing: 16
        Text { text: panel.label; font.pixelSize: 28 }
        Rectangle {
            width: parent.width
            height: 72
            border.width: 2
            radius: 8
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                font.pixelSize: 32
                clip: true
                onAccepted: { panel.apply(panel.kind, text.trim()); panel.close() }
            }
        }
        Row {
            height: 64
            spacing: 12
            Button { width: 160; text: "Cancel"; onClicked: panel.close() }
            Button { width: 160; text: "OK"; enabled: !!input.text.trim(); onClicked: { panel.apply(panel.kind, input.text.trim()); panel.close() } }
        }
    }
}
