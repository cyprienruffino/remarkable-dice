// A button with a text label; inverted when checked.
import QtQuick

Rectangle {
    id: button
    property string text
    property bool checked: false
    property int fontSize: 28
    signal clicked()

    height: parent ? parent.height : 64
    implicitWidth: label.implicitWidth + 40
    radius: 8
    border.width: 3
    color: checked ? "black" : "white"
    opacity: enabled ? 1 : 0.35

    Text {
        id: label
        anchors.centerIn: parent
        width: parent.width - 12
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: button.text
        font.pixelSize: button.fontSize
        color: button.checked ? "white" : "black"
    }
    TapHandler {
        // Takes the tap for itself, so the player panel around a button doesn't also count it
        gesturePolicy: TapHandler.WithinBounds
        enabled: button.enabled
        onTapped: button.clicked()
    }
}
