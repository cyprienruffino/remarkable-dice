// The match tracker's files: the decks, each with its record, and a deck's
// matches, newest first; a new match starts here.
import QtQuick

Rectangle {
    id: matches
    color: "white"
    visible: false

    // From the backend: [{name, matches: [{file, match}]}]
    property var decks: []
    property string deck: ""          // the deck open, or "" for the decks
    property var unfinished: null     // {file, match}: the match being played, if any

    signal close()
    signal openMatch(string file, var match)
    signal newMatch(string deck, string opponent, string toss)
    signal removeMatch(string file)
    // Sharing the matches over Wi-Fi: a page to browse and download them
    property bool sharing: false
    property string shareUrl: ""
    signal share(bool on)

    readonly property var deckMatches: {
        const found = decks.find(d => d.name === deck)
        return found ? found.matches.slice().reverse() : []
    }

    // A new match against the same opponent with the same deck: the form,
    // filled in, for the toss
    function rematch(deck, opponent) {
        form.open(deck, opponent)
    }

    function record(list) {
        let won = 0, lost = 0, drawn = 0
        for (const entry of list) {
            if (entry.match.result === "won") won++
            else if (entry.match.result === "lost") lost++
            else if (entry.match.result === "draw") drawn++
        }
        return won + "–" + lost + (drawn ? "–" + drawn : "")
    }

    // A moment, in the tablet's time
    function day(iso) {
        if (!iso) {
            return ""
        }
        const d = new Date(iso)
        const pad = n => String(n).padStart(2, "0")
        return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) + " " + pad(d.getHours()) + ":" + pad(d.getMinutes())
    }

    // Nothing behind reacts
    MouseArea { anchors { fill: parent; topMargin: 12 } }

    Column {
        anchors { fill: parent; margins: 32 }
        spacing: 18

        Row {
            width: parent.width
            height: 80
            spacing: 12
            Button {
                width: 130
                text: matches.deck ? "Back" : "Close"
                fontSize: 30
                onClicked: matches.deck ? matches.deck = "" : matches.close()
            }
            Text {
                width: parent.width - 130 - newButton.width - 24
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: matches.deck || "Games"
                font.pixelSize: 44
                font.bold: true
            }
            Button {
                id: newButton
                width: 220
                text: "New match"
                fontSize: 30
                onClicked: form.open(matches.deck)
            }
        }

        // Over Wi-Fi: browsers on the same network see the matches
        Row {
            width: parent.width
            spacing: 16
            Button {
                id: shareButton
                width: implicitWidth
                height: 72
                text: matches.sharing ? "Stop sharing" : "Share over Wi-Fi"
                fontSize: 28
                checked: matches.sharing
                onClicked: matches.share(!matches.sharing)
            }
            Column {
                visible: matches.sharing
                width: parent.width - shareButton.width - 16
                spacing: 2
                Text { text: "In a browser on the same Wi-Fi, open"; font.pixelSize: 22 }
                Text { width: parent.width; elide: Text.ElideRight; text: matches.shareUrl; font.pixelSize: 28; font.bold: true }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Type the http:// too: without it, browsers try https://, and the page won't load."
                    font.pixelSize: 18
                    color: "#444"
                }
            }
        }

        // The match being played
        Button {
            width: parent.width
            height: 84
            visible: !!matches.unfinished
            text: matches.unfinished ? "Continue: " + matches.unfinished.match.deck + " vs " + matches.unfinished.match.opponent
                + " (" + matches.unfinished.match.score.me + "–" + matches.unfinished.match.score.opponent + ")" : ""
            fontSize: 30
            checked: true
            onClicked: matches.openMatch(matches.unfinished.file, matches.unfinished.match)
        }

        // The decks, with their records
        Column {
            width: parent.width
            visible: !matches.deck
            Repeater {
                model: matches.decks
                delegate: Rectangle {
                    width: parent.width
                    height: 92
                    color: deckTap.pressed ? "black" : "white"
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: "black" }
                    Text {
                        anchors { left: parent.left; leftMargin: 8; right: deckRecord.left; verticalCenter: parent.verticalCenter }
                        text: "▸  " + modelData.name
                        elide: Text.ElideRight
                        font.pixelSize: 36
                        font.bold: true
                        color: deckTap.pressed ? "white" : "black"
                    }
                    Text {
                        id: deckRecord
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: modelData.matches.length + (modelData.matches.length === 1 ? " match · " : " matches · ")
                            + matches.record(modelData.matches)
                        font.pixelSize: 26
                        color: deckTap.pressed ? "white" : "#505050"
                    }
                    MouseArea { id: deckTap; anchors.fill: parent; onClicked: matches.deck = modelData.name }
                }
            }
            Text {
                visible: matches.decks.length === 0
                width: parent.width
                wrapMode: Text.Wrap
                text: "No games yet. New match starts one: pick your deck (or make one), type who you're playing against."
                font.pixelSize: 28
            }
        }

        // A deck's matches, newest first
        Text {
            visible: !!matches.deck
            text: matches.deckMatches.length + (matches.deckMatches.length === 1 ? " match · " : " matches · ")
                + matches.record(matches.deckMatches)
            font.pixelSize: 28
            color: "#505050"
        }
        ListView {
            id: list
            width: parent.width
            height: matches.height - y - 64
            visible: !!matches.deck
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: matches.deckMatches
            delegate: Rectangle {
                required property var modelData
                width: list.width
                height: 96
                color: matchTap.pressed ? "black" : "white"
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: "black" }
                Column {
                    anchors { left: parent.left; leftMargin: 8; right: score.left; verticalCenter: parent.verticalCenter }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: "vs " + modelData.match.opponent
                        font.pixelSize: 34
                        color: matchTap.pressed ? "white" : "black"
                    }
                    Text {
                        text: matches.day(modelData.match.started) + " · toss " + (modelData.match.toss === "me" ? "won" : "lost")
                        font.pixelSize: 22
                        color: matchTap.pressed ? "white" : "#505050"
                    }
                }
                Text {
                    id: score
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: (modelData.match.result === "won" ? "Won " : modelData.match.result === "lost" ? "Lost "
                        : modelData.match.result === "draw" ? "Drew " : "Playing ")
                        + modelData.match.score.me + "–" + modelData.match.score.opponent
                    font.pixelSize: 30
                    font.bold: true
                    color: matchTap.pressed ? "white" : "black"
                }
                MouseArea { id: matchTap; anchors.fill: parent; onClicked: matches.openMatch(modelData.file, modelData.match) }
            }
        }
    }

    // A new match: the deck (one of them, or a new one), the opponent, the toss
    Rectangle {
        id: form
        anchors.fill: parent
        visible: false
        z: 10
        property string deck: ""
        property string opponent: ""
        property string toss: "me"
        property bool rematch: false  // opened from a match, filled in

        function open(deck, opponent) {
            form.deck = deck || (matches.decks.length ? matches.decks[matches.decks.length - 1].name : "")
            form.opponent = opponent || ""
            form.rematch = !!opponent
            form.toss = "me"
            visible = true
        }

        MouseArea { anchors { fill: parent; topMargin: 12 } }
        Column {
            anchors { fill: parent; margins: 32 }
            spacing: 18
            Row {
                width: parent.width
                height: 80
                Text { width: parent.width - 150; height: parent.height; verticalAlignment: Text.AlignVCenter; text: form.rematch ? "Rematch" : "New match"; font.pixelSize: 44; font.bold: true }
                Button { width: 150; text: "Cancel"; fontSize: 30; onClicked: form.visible = false }
            }

            Text { text: "My deck"; font.pixelSize: 30 }
            Flow {
                width: parent.width
                spacing: 12
                Repeater {
                    model: matches.decks.map(d => d.name).concat(form.deck && !matches.decks.some(d => d.name === form.deck) ? [form.deck] : [])
                    delegate: Button {
                        width: Math.max(160, label.implicitWidth + 40)
                        height: 72
                        text: modelData
                        checked: form.deck === modelData
                        onClicked: form.deck = modelData
                        Text { id: label; visible: false; text: modelData; font.pixelSize: 28 }
                    }
                }
                Button { width: 160; height: 72; text: "New…"; onClicked: names.open("deck", "The new deck's name", "") }
            }

            Text { text: "Against"; font.pixelSize: 30 }
            Button {
                width: parent.width
                height: 76
                text: form.opponent || "Tap to type who you're playing against"
                onClicked: names.open("opponent", "Who you're playing against (their deck, or their name)", form.opponent)
            }

            Text { text: "Who won the toss"; font.pixelSize: 30 }
            Row {
                height: 72
                spacing: 12
                Button { width: 200; text: "Me"; checked: form.toss === "me"; onClicked: form.toss = "me" }
                Button { width: 200; text: "Them"; checked: form.toss === "opponent"; onClicked: form.toss = "opponent" }
            }

            Button {
                width: 300
                height: 90
                text: "Start"
                fontSize: 34
                enabled: !!form.deck && !!form.opponent
                onClicked: {
                    form.visible = false
                    matches.newMatch(form.deck, form.opponent, form.toss)
                }
            }
        }
        TextPanel {
            id: names
            z: 11
            anchors { left: parent.left; right: parent.right }
            y: matches.height - Math.max(Qt.inputMethod.keyboardRectangle.height, 450) - height
            onApply: (kind, text) => kind === "deck" ? form.deck = text : form.opponent = text
        }
    }
}
