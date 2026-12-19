// Freehand notes in a drawer on the right edge, folded by default: a tab
// with an arrow and a pen opens a white page to write on, and folds it again.
// No sliding animation: on e-ink it would only ghost.
import QtQuick

Item {
    id: drawer
    property bool open: false
    property alias strokes: ink.strokes
    readonly property real inkWidth: ink.width
    readonly property real inkHeight: ink.height
    signal edited()

    // A stroke from the backend, in screen pixels
    function penStroke(stroke) {
        if (ink.visible) {
            ink.addScreenStroke(stroke.points, stroke.eraser)
        }
    }

    readonly property int tabWidth: 76

    // The page, from the tab's right to the screen's edge
    Rectangle {
        id: page
        visible: drawer.open
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right; left: parent.left; leftMargin: drawer.tabWidth }
        color: "white"
        border.width: 3

        // Takes the touches the page doesn't use, so they don't reach the
        // counters beneath it
        MouseArea { anchors.fill: parent }

        Text {
            id: title
            anchors { top: parent.top; topMargin: 28; left: parent.left; leftMargin: 32 }
            text: "Notes"
            font.pixelSize: 40
            font.bold: true
        }
        Button {
            id: clearButton
            anchors { verticalCenter: title.verticalCenter; right: parent.right; rightMargin: 24 }
            width: 160
            height: 72
            enabled: ink.strokes.length > 0
            // Clearing can't be undone: ask again
            property bool confirming: false
            text: confirming ? "Sure?" : "Clear"
            fontSize: 30
            checked: confirming
            onClicked: {
                if (!confirming) {
                    confirming = true
                    clearTimer.restart()
                    return
                }
                confirming = false
                ink.clear()
                drawer.edited()
            }
            Timer {
                id: clearTimer
                interval: 3000
                onTriggered: clearButton.confirming = false
            }
        }

        Rectangle {
            anchors { top: title.bottom; topMargin: 28; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24 }
            border.width: 3
            radius: 12
            Text {
                anchors { top: parent.top; left: parent.left; margins: 12 }
                visible: ink.strokes.length === 0
                text: "Write here with the pen"
                font.pixelSize: 24
                color: "#909090"
            }
            NativeInk {
                id: ink
                anchors { fill: parent; margins: 4 }
                visible: drawer.visible && drawer.open
                lineWidth: 3
                onStrokesEdited: drawer.edited()
            }
        }
    }

    // The tab: on the screen's edge when folded, on the page's when open
    Rectangle {
        id: tab
        width: drawer.tabWidth + radius
        height: 220
        radius: 14
        x: drawer.open ? 0 : drawer.width - drawer.tabWidth
        anchors.verticalCenter: parent.verticalCenter
        color: "white"
        border.width: 3

        Column {
            x: (drawer.tabWidth - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: drawer.open ? "›" : "‹"
                font.pixelSize: 64
                font.bold: true
            }
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "icons/pen.png"
                width: 48
                height: 48
                smooth: true
            }
        }
        TapHandler {
            gesturePolicy: TapHandler.WithinBounds
            onTapped: drawer.open = !drawer.open
        }
    }
}
