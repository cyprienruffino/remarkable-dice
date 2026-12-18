// A best-of-three match: life totals (1 against 1, from 20) on top, notes
// written with the pen below, a game at a time. Its deck, opponent, toss,
// who's on the play and the score are buttons in the top bar.
//
// The match is saved by the app (see main.qml) as decks/<deck>/<name>.json,
// and each game's notes as an image beside it, <name> - game N.svg.
import QtQuick

Rectangle {
    id: tracker
    color: "white"
    visible: false

    // The match, as saved: {format, deck, opponent, started, finished, toss,
    // score: {me, opponent, draws}, result, games: [{onThePlay, mulligans:
    // {me, opponent}, winner, life: [{me, opponent}]}]}
    property var match: null
    property string file: ""    // decks/<deck>/<name>.json
    property var notes: []      // per game: strokes, each a flat list of x, y
    property int shown: 0       // the game shown
    property var decks: []      // deck names, for changing the deck

    signal save()               // the match or its notes changed
    signal back()               // to the list of matches
    signal changeDeck(string deck)
    signal rematch()            // a new match, same deck and opponent

    readonly property var game: match && match.games[shown] ? match.games[shown] : null
    readonly property var life: game ? game.life[game.life.length - 1] : ({ me: 20, opponent: 20 })
    readonly property bool playing: !!game && !game.winner && !match.finished
    readonly property int current: match ? match.games.length - 1 : 0

    function open(match, file, notes) {
        tracker.match = match
        tracker.file = file
        tracker.notes = notes
        shown = match.games.length - 1
        notesInk.strokes = notes[shown] || []
        visible = true
    }

    function changed() {
        match = Object.assign({}, match) // so bindings see it
        save()
    }

    // Life changes in quick succession make a single history entry
    property string lastSide: ""
    function changeLife(side, delta) {
        if (!playing) {
            return
        }
        const games = match.games.slice()
        const g = Object.assign({}, games[shown])
        const history = g.life.slice()
        const now = Object.assign({}, history[history.length - 1])
        now[side] += delta
        if (mergeTimer.running && lastSide === side && history.length > 1) {
            history[history.length - 1] = now
        } else {
            history.push(now)
        }
        // Changes that cancel out leave no trace
        const before = history[history.length - 2]
        if (history.length > 1 && before.me === now.me && before.opponent === now.opponent) {
            history.pop()
        }
        g.life = history
        games[shown] = g
        match.games = games
        lastSide = side
        mergeTimer.restart()
        changed()
    }

    function setGame(fields) {
        const games = match.games.slice()
        games[shown] = Object.assign({}, games[shown], fields)
        match.games = games
        changed()
    }

    // The game's winner ("me", "opponent" or "draw"); the next game starts,
    // its loser on the play, until a player has won two
    function finishGame(winner) {
        setGame({ winner: winner })
        const score = { me: 0, opponent: 0, draws: 0 }
        for (const g of match.games) {
            if (g.winner === "draw") {
                score.draws++
            } else if (g.winner) {
                score[g.winner]++
            }
        }
        match.score = score
        if (score.me >= 2 || score.opponent >= 2 || match.games.length >= 5) {
            finishMatch()
            return
        }
        const loser = winner === "me" ? "opponent" : winner === "opponent" ? "me" : match.games[shown].onThePlay
        match.games = match.games.concat([{ onThePlay: loser, mulligans: { me: 0, opponent: 0 }, winner: null,
            life: [{ me: 20, opponent: 20 }] }])
        notes = notes.concat([[]])
        shown = match.games.length - 1
        notesInk.strokes = []
        changed()
    }

    function finishMatch() {
        match.result = match.score.me > match.score.opponent ? "won" : match.score.me < match.score.opponent ? "lost" : "draw"
        match.finished = new Date().toISOString()
        changed()
    }

    // A game's notes, read from their image
    function setNotes(index, strokes) {
        const all = notes.slice()
        all[index] = strokes
        notes = all
        if (index === shown) {
            notesInk.strokes = strokes
        }
    }

    function show(index) {
        shown = index
        notesInk.strokes = notes[index] || []
    }

    Timer { id: mergeTimer; interval: 2500 }

    // Nothing behind reacts
    MouseArea { anchors { fill: parent; topMargin: 12 } }

    // The top bar: back, the games, the match's details
    Column {
        id: bar
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16 }
        spacing: 12

        Row {
            width: parent.width
            height: 76
            spacing: 12
            Button { width: 130; text: "Back"; fontSize: 30; onClicked: tracker.back() }
            Repeater {
                model: tracker.match ? tracker.match.games : []
                delegate: Button {
                    width: 96
                    text: "G" + (index + 1) + (modelData.winner === "me" ? " W" : modelData.winner === "opponent" ? " L"
                        : modelData.winner === "draw" ? " D" : "")
                    fontSize: 26
                    checked: tracker.shown === index
                    onClicked: tracker.show(index)
                }
            }
            Text {
                width: parent.width - x
                height: parent.height
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                text: !tracker.match ? "" : tracker.match.finished
                    ? (tracker.match.result === "won" ? "Won " : tracker.match.result === "lost" ? "Lost " : "Drew ")
                        + tracker.match.score.me + "–" + tracker.match.score.opponent
                    : "Score " + tracker.match.score.me + "–" + tracker.match.score.opponent
                font.pixelSize: 30
                font.bold: true
            }
        }

        // The match's details: a tap changes them
        Flow {
            width: parent.width
            spacing: 10
            Button {
                width: Math.min(360, implicitWidth)
                height: 64
                text: tracker.match ? "Deck: " + tracker.match.deck : ""
                fontSize: 24
                onClicked: deckPicker.visible = true
            }
            Button {
                width: Math.min(360, implicitWidth)
                height: 64
                text: tracker.match ? "vs " + tracker.match.opponent : ""
                fontSize: 24
                onClicked: textPanel.open("opponent", "Who you're playing against", tracker.match.opponent)
            }
            Button {
                width: implicitWidth
                height: 64
                text: tracker.match ? "Toss: " + (tracker.match.toss === "me" ? "me" : "them") : ""
                fontSize: 24
                onClicked: {
                    tracker.match.toss = tracker.match.toss === "me" ? "opponent" : "me"
                    tracker.changed()
                }
            }
            Button {
                width: implicitWidth
                height: 64
                text: tracker.game ? "On the play: " + (tracker.game.onThePlay === "me" ? "me" : "them") : ""
                fontSize: 24
                onClicked: tracker.setGame({ onThePlay: tracker.game.onThePlay === "me" ? "opponent" : "me" })
            }
            Button {
                id: endButton
                width: implicitWidth
                height: 64
                visible: !!tracker.match && !tracker.match.finished
                property bool confirming: false
                text: confirming ? "Sure?" : "End match"
                fontSize: 24
                checked: confirming
                onClicked: {
                    if (!confirming) {
                        confirming = true
                        endTimer.restart()
                        return
                    }
                    confirming = false
                    tracker.finishMatch()
                }
                Timer { id: endTimer; interval: 3000; onTriggered: endButton.confirming = false }
            }
            Button {
                width: implicitWidth
                height: 64
                visible: !!tracker.match && !!tracker.match.finished
                text: "Rematch"
                fontSize: 24
                onClicked: tracker.rematch()
            }
        }
        Rectangle { width: parent.width; height: 3; color: "black" }
    }

    // Life: the two players side by side, then the game's result
    Item {
        id: lifeArea
        anchors { top: bar.bottom; topMargin: 12; left: parent.left; right: parent.right; margins: 16 }
        height: (tracker.height - bar.height - 16) / 2

        Row {
            id: panels
            width: parent.width
            height: parent.height - resultRow.height - 12
            spacing: 16
            Repeater {
                model: ["me", "opponent"]
                delegate: Rectangle {
                    id: panel
                    required property string modelData
                    readonly property string side: modelData
                    width: (panels.width - panels.spacing) / 2
                    height: panels.height
                    border.width: 4
                    radius: 16
                    // Its totals, each change once (the other player's changes in between aside)
                    readonly property var history: tracker.game
                        ? tracker.game.life.map(entry => entry[side]).filter((total, i, all) => i === 0 || total !== all[i - 1]) : []

                    Text {
                        anchors { top: parent.top; topMargin: 10; left: parent.left; leftMargin: 64; right: parent.right; rightMargin: 12 }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tracker.match ? (panel.side === "me" ? "Me · " + tracker.match.deck : tracker.match.opponent) : ""
                        font.pixelSize: 24
                    }
                    // Tap the left half to lose life, the right half to gain it
                    Text {
                        anchors { left: parent.left; leftMargin: 70; verticalCenter: parent.verticalCenter; verticalCenterOffset: -parent.height * 0.12 }
                        text: "−"
                        font.pixelSize: 60
                        color: "#808080"
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter; verticalCenterOffset: -parent.height * 0.12 }
                        text: "+"
                        font.pixelSize: 60
                        color: "#808080"
                    }
                    Text {
                        anchors { centerIn: parent; verticalCenterOffset: -parent.height * 0.12; horizontalCenterOffset: 26 }
                        text: tracker.life[panel.side]
                        font.pixelSize: Math.min(parent.width * 0.34, parent.height * 0.4)
                        font.bold: true
                    }
                    TapHandler {
                        enabled: tracker.playing
                        onTapped: point => tracker.changeLife(panel.side, point.position.x < panel.width / 2 ? -1 : 1)
                    }

                    // Its life totals, newest at the bottom
                    Item {
                        anchors { top: parent.top; topMargin: 44; bottom: buttons.top; bottomMargin: 8; left: parent.left; leftMargin: 12 }
                        width: 48
                        clip: true
                        Column {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            Repeater {
                                model: panel.history
                                delegate: Text { text: modelData; font.pixelSize: 20; color: "#505050" }
                            }
                        }
                    }

                    // −5 and +5, then the mulligans
                    Column {
                        id: buttons
                        anchors { bottom: parent.bottom; bottomMargin: 12; horizontalCenter: parent.horizontalCenter }
                        spacing: 10
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 60
                            spacing: 12
                            Button { width: 90; text: "−5"; enabled: tracker.playing; onClicked: tracker.changeLife(panel.side, -5) }
                            Button { width: 90; text: "+5"; enabled: tracker.playing; onClicked: tracker.changeLife(panel.side, 5) }
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 52
                            spacing: 10
                            readonly property int mulligans: tracker.game ? tracker.game.mulligans[panel.side] : 0
                            Text {
                                height: parent.height
                                verticalAlignment: Text.AlignVCenter
                                text: "Mulligans " + parent.mulligans
                                font.pixelSize: 24
                            }
                            Button {
                                width: 52; text: "−"; enabled: !!tracker.game && parent.mulligans > 0
                                onClicked: {
                                    const mulligans = Object.assign({}, tracker.game.mulligans)
                                    mulligans[panel.side]--
                                    tracker.setGame({ mulligans: mulligans })
                                }
                            }
                            Button {
                                width: 52; text: "+"; enabled: !!tracker.game
                                onClicked: {
                                    const mulligans = Object.assign({}, tracker.game.mulligans)
                                    mulligans[panel.side]++
                                    tracker.setGame({ mulligans: mulligans })
                                }
                            }
                        }
                    }
                }
            }
        }

        // The game's result: who won it
        Row {
            id: resultRow
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            height: 68
            spacing: 14
            visible: tracker.playing
            Button { width: 220; text: "I won"; fontSize: 30; onClicked: tracker.finishGame("me") }
            Button { width: 160; text: "Draw"; fontSize: 30; onClicked: tracker.finishGame("draw") }
            Button { width: 220; text: "They won"; fontSize: 30; onClicked: tracker.finishGame("opponent") }
        }
        Text {
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            height: 68
            verticalAlignment: Text.AlignVCenter
            visible: !tracker.playing && !!tracker.game
            text: !tracker.game ? "" : (tracker.game.winner === "me" ? "Game " + (tracker.shown + 1) + " won"
                : tracker.game.winner === "opponent" ? "Game " + (tracker.shown + 1) + " lost"
                : tracker.game.winner === "draw" ? "Game " + (tracker.shown + 1) + " drawn" : "Match ended")
                + (tracker.match && tracker.match.finished && tracker.shown === tracker.current ? " · match over" : "")
            font.pixelSize: 28
        }
    }

    // Notes, written with the pen, for the game shown
    Rectangle {
        anchors { top: lifeArea.bottom; topMargin: 12; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
        border.width: 3
        radius: 12
        Text {
            anchors { top: parent.top; left: parent.left; margins: 12 }
            visible: notesInk.strokes.length === 0
            text: "Notes for game " + (tracker.shown + 1)
            font.pixelSize: 24
            color: "#909090"
        }
        NativeInk {
            id: notesInk
            anchors { fill: parent; margins: 4 }
            visible: tracker.visible && !deckPicker.visible && !textPanel.visible
            lineWidth: 3
            onStrokesEdited: {
                const all = tracker.notes.slice()
                all[tracker.shown] = strokes
                tracker.notes = all
                tracker.save()
            }
        }
    }
    function penStroke(stroke) {
        if (notesInk.visible) {
            notesInk.addScreenStroke(stroke.points, stroke.eraser)
        }
    }
    readonly property real notesWidth: notesInk.width
    readonly property real notesHeight: notesInk.height

    // Picking the deck: one of them, or a new one
    Rectangle {
        id: deckPicker
        anchors.fill: parent
        visible: false
        z: 10
        MouseArea { anchors { fill: parent; topMargin: 12 } }
        Column {
            anchors { fill: parent; margins: 32 }
            spacing: 16
            Row {
                width: parent.width
                height: 76
                Text { width: parent.width - 150; height: parent.height; verticalAlignment: Text.AlignVCenter; text: "Deck"; font.pixelSize: 40; font.bold: true }
                Button { width: 150; text: "Cancel"; onClicked: deckPicker.visible = false }
            }
            Flow {
                width: parent.width
                spacing: 12
                Repeater {
                    model: tracker.decks
                    delegate: Button {
                        width: Math.max(160, deckName.implicitWidth + 40)
                        height: 72
                        text: modelData
                        checked: !!tracker.match && tracker.match.deck === modelData
                        onClicked: { deckPicker.visible = false; tracker.changeDeck(modelData) }
                        Text { id: deckName; visible: false; text: modelData; font.pixelSize: 28 }
                    }
                }
                Button {
                    width: 160
                    height: 72
                    text: "New…"
                    onClicked: { deckPicker.visible = false; textPanel.open("deck", "The new deck's name", "") }
                }
            }
        }
    }

    // Typing a name, with the keyboard
    TextPanel {
        id: textPanel
        z: 11
        anchors { left: parent.left; right: parent.right }
        y: tracker.height - Math.max(Qt.inputMethod.keyboardRectangle.height, 450) - height
        onApply: (kind, text) => {
            if (!text) {
                return
            }
            if (kind === "deck") {
                tracker.changeDeck(text)
            } else {
                tracker.match.opponent = text
                tracker.changed()
            }
        }
    }
}
