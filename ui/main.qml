import QtQuick
import net.asivery.AppLoad 1.0

Rectangle {
    id: root

    // Whether xochitl's native ink works here: it needs the xochitl-helpers
    // xovi extension. Without it NativeInk lets the pen draw as a mouse, and
    // the backend's strokes would be drawn a second time, so they're dropped.
    readonly property bool nativeInk: {
        try {
            Qt.createQmlObject("import XochitlHelpers; import QtQml; QtObject {}", root).destroy()
            return true
        } catch (error) {
            return false
        }
    }
    anchors.fill: parent
    color: "white"

    // Must match backend/main.cpp
    readonly property int msgSave: 1
    readonly property int msgState: 100
    readonly property int msgStroke: 101   // a pen stroke: {"eraser", "points": [x, y, ...]} in screen pixels
    // The match tracker's files, by path in the data folder
    readonly property int msgLibrary: 2    // every deck and its matches, please
    readonly property int msgWrite: 3      // "path\ncontents"
    readonly property int msgRead: 4       // "path"
    readonly property int msgMove: 5       // "from\nto"
    readonly property int msgDecks: 102    // {decks: [{name, matches: [{file, match}]}]}
    readonly property int msgFile: 103     // "path\ncontents"
    readonly property int msgShare: 8      // "on" or "off": the matches over Wi-Fi
    readonly property int msgSharing: 104  // {on, url}

    property string tab: "life"

    // Life counters
    property int playerCount: 2
    property int startingLife: 20
    // 100 for games with life in the thousands, like Yu-Gi-Oh: taps then count by 100
    property int lifeScale: 1
    readonly property var startingLives: lifeScale === 1 ? [20, 25, 30, 40] : [4000, 8000, 10000, 16000]
    readonly property bool gameInProgress: lives.some(life => life !== startingLife)
        || counters.some(playerCounters => playerCounters.some(value => value !== 0))
    property var lives: [20, 20]
    property var counters: [[0, 0, 0, 0], [0, 0, 0, 0]] // 4 small counters per player
    property var lifeHistory: [[20], [20]]                // life totals per player, oldest first

    // Dice
    readonly property var dice: [
        { name: "Coin", sides: 2 }, { name: "d4", sides: 4 }, { name: "d6", sides: 6 }, { name: "d8", sides: 8 },
        { name: "d10", sides: 10 }, { name: "d12", sides: 12 }, { name: "d20", sides: 20 }, { name: "d100", sides: 100 }
    ]
    property int diceCount: 1
    property var lastRoll: null     // { name, values, text }
    property var history: []        // descriptions of previous rolls, newest first
    property int rollNumber: 0      // shown with each roll, so rolling the same result again visibly changes the screen

    // The match tracker: the match being played (its file), the decks
    property string currentMatch: ""
    property var decks: []          // [{name, matches: [{file, match}]}]

    // Called by AppLoad when the app is closed; stops the backend
    function unloading() {
        if (notesTimer.running) {
            notesTimer.stop()
            notesTimer.triggered()
        }
        backend.terminate()
    }

    function resetLives() {
        const reset = []
        for (let i = 0; i < playerCount; i++) {
            reset.push(startingLife)
        }
        lives = reset
        counters = reset.map(() => [0, 0, 0, 0])
        lifeHistory = reset.map(life => [life])
        save()
    }

    function changeCounter(player, counter, delta) {
        const updated = counters.map(playerCounters => playerCounters.slice())
        updated[player][counter] += delta
        counters = updated
        save()
    }

    // Changes made in quick succession make a single history entry: with merge,
    // the last entry is updated instead of adding one. Returns whether the
    // change left an entry to merge into.
    function changeLife(player, delta, merge) {
        const updated = lives.slice()
        updated[player] += delta
        lives = updated

        const history = lifeHistory.map(totals => totals.slice())
        const totals = history[player]
        if (merge && totals.length > 1) {
            totals[totals.length - 1] = updated[player]
        } else {
            totals.push(updated[player])
        }
        // Changes that cancel out leave no trace
        let hasEntry = true
        if (totals.length > 1 && totals[totals.length - 1] === totals[totals.length - 2]) {
            totals.pop()
            hasEntry = false
        }
        history[player] = totals.slice(-200)
        lifeHistory = history
        save()
        return hasEntry
    }

    function roll(die) {
        const values = []
        for (let i = 0; i < diceCount; i++) {
            values.push(Math.floor(Math.random() * die.sides) + 1)
        }
        let text
        if (die.sides === 2) {
            const faces = values.map(value => value === 1 ? "Heads" : "Tails")
            text = faces.join(", ")
        } else if (values.length > 1) {
            text = values.join(" + ") + " = " + values.reduce((a, b) => a + b, 0)
        } else {
            text = String(values[0])
        }
        if (lastRoll !== null) {
            history = [lastRoll.label + ": " + lastRoll.text].concat(history).slice(0, 12)
        }
        rollNumber++
        lastRoll = {
            label: (values.length > 1 ? values.length + " × " : "") + die.name,
            values: values,
            coin: die.sides === 2,
            text: text
        }
        save()
    }

    // Saves a moment after the last change, not on every tap
    function save() {
        saveTimer.restart()
    }

    Timer {
        id: saveTimer
        interval: 500
        onTriggered: backend.sendMessage(root.msgSave, JSON.stringify({
            tab: root.tab,
            playerCount: root.playerCount,
            startingLife: root.startingLife,
            lifeScale: root.lifeScale,
            lives: root.lives,
            counters: root.counters,
            lifeHistory: root.lifeHistory,
            diceCount: root.diceCount,
            lastRoll: root.lastRoll,
            history: root.history,
            rollNumber: root.rollNumber,
            currentMatch: root.currentMatch
        }))
    }

    // Matches: decks/<deck>/<date> vs <opponent>.json, each game's notes
    // beside it as an image, <…> - game N.svg; matches.csv lists them all
    function fileName(text) {
        return text.replace(/[\/\\:*?"<>|]/g, "-").trim() || "Untitled"
    }

    function notesFile(file, game) {
        return file.replace(/\.json$/, "") + " - game " + (game + 1) + ".svg"
    }

    function refreshLibrary() {
        backend.sendMessage(root.msgLibrary, "")
    }

    function newMatch(deck, opponent, toss) {
        const started = new Date()
        const pad = n => String(n).padStart(2, "0")
        const stamp = started.getFullYear() + "-" + pad(started.getMonth() + 1) + "-" + pad(started.getDate())
            + " " + pad(started.getHours()) + "h" + pad(started.getMinutes())
        const match = {
            format: "dice-match 1",
            deck: deck,
            opponent: opponent,
            started: started.toISOString(),
            finished: null,
            toss: toss,
            score: { me: 0, opponent: 0, draws: 0 },
            result: null,
            // The toss's winner plays first
            games: [{ onThePlay: toss, mulligans: { me: 0, opponent: 0 }, winner: null, life: [{ me: 20, opponent: 20 }] }]
        }
        const file = "decks/" + fileName(deck) + "/" + stamp + " vs " + fileName(opponent) + ".json"
        openMatch(file, match)
        saveMatch()
    }

    function openMatch(file, match) {
        matchesView.visible = false
        tracker.open(match, file, match.games.map(() => []))
        // The notes, from their images
        for (let i = 0; i < match.games.length; i++) {
            backend.sendMessage(root.msgRead, notesFile(file, i))
        }
        if (!match.finished) {
            root.currentMatch = file
            root.save()
        }
    }

    // The notes as an image: a polyline per stroke
    function svgOf(strokes, inkWidth, inkHeight) {
        const width = Math.round(inkWidth || tracker.notesWidth), height = Math.round(inkHeight || tracker.notesHeight)
        let svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + width + '" height="' + height + '" viewBox="0 0 '
            + width + " " + height + '">\n<rect width="100%" height="100%" fill="white"/>\n'
        for (const stroke of strokes) {
            const points = []
            for (let i = 0; i + 1 < stroke.length; i += 2) {
                points.push(stroke[i].toFixed(1) + "," + stroke[i + 1].toFixed(1))
            }
            svg += '<polyline fill="none" stroke="black" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" points="'
                + points.join(" ") + '"/>\n'
        }
        return svg + "</svg>\n"
    }

    function strokesOf(svg) {
        const strokes = []
        const found = /points="([^"]*)"/g
        let match
        while ((match = found.exec(svg)) !== null) {
            strokes.push(match[1].trim().split(/[\s,]+/).filter(n => n).map(Number))
        }
        return strokes
    }

    function saveMatch() {
        matchTimer.restart()
    }

    Timer {
        id: matchTimer
        interval: 800
        onTriggered: {
            if (!tracker.match) {
                return
            }
            backend.sendMessage(root.msgWrite, tracker.file + "\n" + JSON.stringify(tracker.match, null, 2))
            for (let i = 0; i < tracker.match.games.length; i++) {
                backend.sendMessage(root.msgWrite, notesFile(tracker.file, i) + "\n" + svgOf(tracker.notes[i] || []))
            }
            if (tracker.match.finished && root.currentMatch === tracker.file) {
                root.currentMatch = ""
                root.save()
            }
            root.refreshLibrary() // and matches.csv with it
        }
    }

    // A match moved to another deck: its files go along
    function changeDeck(deck) {
        const file = "decks/" + fileName(deck) + "/" + tracker.file.slice(tracker.file.lastIndexOf("/") + 1)
        if (file === tracker.file) {
            return
        }
        backend.sendMessage(root.msgMove, tracker.file + "\n" + file)
        for (let i = 0; i < tracker.match.games.length; i++) {
            backend.sendMessage(root.msgMove, notesFile(tracker.file, i) + "\n" + notesFile(file, i))
        }
        if (root.currentMatch === tracker.file) {
            root.currentMatch = file
            root.save()
        }
        tracker.file = file
        tracker.match.deck = deck
        tracker.changed()
    }

    // Every match, a line each, for spreadsheets
    function writeCsv() {
        const quote = text => '"' + String(text === null || text === undefined ? "" : text).replace(/"/g, '""') + '"'
        const lines = [["started", "deck", "opponent", "toss", "result", "score", "games"].concat(
            [1, 2, 3].reduce((all, n) => all.concat(["g" + n + " winner", "g" + n + " on the play", "g" + n + " my mulligans",
                "g" + n + " their mulligans", "g" + n + " my life", "g" + n + " their life"]), [])).join(",")]
        for (const deck of root.decks) {
            for (const entry of deck.matches) {
                const m = entry.match
                const row = [m.started, m.deck, m.opponent, m.toss, m.result || "playing",
                    m.score.me + "-" + m.score.opponent, m.games.length]
                for (let n = 0; n < 3; n++) {
                    const g = m.games[n]
                    const last = g ? g.life[g.life.length - 1] : null
                    row.push(g ? g.winner : "", g ? g.onThePlay : "", g ? g.mulligans.me : "", g ? g.mulligans.opponent : "",
                        last ? last.me : "", last ? last.opponent : "")
                }
                lines.push(row.map(quote).join(","))
            }
        }
        backend.sendMessage(root.msgWrite, "matches.csv\n" + lines.join("\n") + "\n")
    }

    AppLoad {
        id: backend
        applicationID: "dice"
        onMessageReceived: (type, contents) => {
            if (type === root.msgStroke) {
                if (!root.nativeInk) {
                    return
                }
                if (tracker.visible) {
                    tracker.penStroke(JSON.parse(contents))
                } else if (notesDrawer.visible) {
                    notesDrawer.penStroke(JSON.parse(contents))
                }
                return
            }
            if (type === root.msgSharing) {
                const sharing = JSON.parse(contents)
                matchesView.sharing = sharing.on
                matchesView.shareUrl = sharing.url
                return
            }
            if (type === root.msgDecks) {
                root.decks = JSON.parse(contents).decks
                const playing = root.decks.reduce((all, d) => all.concat(d.matches), []).find(m => m.file === root.currentMatch)
                matchesView.unfinished = playing && !playing.match.finished ? playing : null
                root.writeCsv()
                return
            }
            if (type === root.msgFile) {
                // A game's notes, for the match open
                const at = contents.indexOf("\n")
                const path = contents.slice(0, at)
                if (path === root.notesPath) {
                    notesDrawer.strokes = root.strokesOf(contents.slice(at + 1))
                    return
                }
                for (let i = 0; tracker.match && i < tracker.match.games.length; i++) {
                    if (path === root.notesFile(tracker.file, i)) {
                        tracker.setNotes(i, root.strokesOf(contents.slice(at + 1)))
                    }
                }
                return
            }
            if (type !== root.msgState) {
                return
            }
            const state = JSON.parse(contents)
            if (state.lives && state.lives.length === state.playerCount) {
                root.playerCount = state.playerCount
                root.startingLife = state.startingLife
                root.lifeScale = state.lifeScale || 1
                root.lives = state.lives
                root.counters = state.counters && state.counters.length === state.playerCount
                    ? state.counters : state.lives.map(() => [0, 0, 0, 0])
                root.lifeHistory = state.lifeHistory && state.lifeHistory.length === state.playerCount
                    ? state.lifeHistory : state.lives.map(life => [life])
            }
            if (state.tab) {
                root.tab = state.tab
            }
            if (state.diceCount) {
                root.diceCount = state.diceCount
            }
            root.lastRoll = state.lastRoll || null
            root.history = state.history || []
            root.rollNumber = state.rollNumber || 0
            root.currentMatch = state.currentMatch || ""
            root.refreshLibrary()
            backend.sendMessage(root.msgRead, root.notesPath)
        }
    }

    // Tabs
    Row {
        id: tabs
        anchors {
            top: parent.top
            topMargin: 16
            horizontalCenter: parent.horizontalCenter
        }
        height: 80
        spacing: 16
        Button {
            width: 300
            text: "Life"
            fontSize: 36
            checked: root.tab === "life"
            onClicked: { root.tab = "life"; root.save() }
        }
        Button {
            width: 300
            text: "Dice"
            fontSize: 36
            checked: root.tab === "dice"
            onClicked: { root.tab = "dice"; root.save() }
        }
    }

    // The match tracker: decks, their matches, a match being played
    Button {
        anchors {
            top: parent.top
            topMargin: 16
            left: parent.left
            leftMargin: 16
        }
        width: 150
        height: 80
        text: "Games"
        fontSize: 34
        onClicked: {
            root.refreshLibrary()
            matchesView.deck = ""
            matchesView.visible = true
        }
    }

    // Switches between counting life by 1 and by 100
    Button {
        id: scaleButton
        anchors {
            top: parent.top
            topMargin: 16
            right: parent.right
            rightMargin: 16
        }
        width: 130
        height: 80
        visible: root.tab === "life"
        // Switching resets the lives, so ask again during a game
        property bool confirming: false
        text: confirming ? "Sure?" : "×100"
        fontSize: 34
        checked: root.lifeScale === 100 !== confirming
        onClicked: {
            if (root.gameInProgress && !confirming) {
                confirming = true
                scaleConfirmTimer.restart()
                return
            }
            confirming = false
            root.lifeScale = root.lifeScale === 1 ? 100 : 1
            root.startingLife = root.lifeScale === 1 ? 20 : 8000
            root.resetLives()
        }
        Timer {
            id: scaleConfirmTimer
            interval: 3000
            onTriggered: scaleButton.confirming = false
        }
    }

    // Life counters
    Item {
        id: lifeView
        anchors {
            top: tabs.bottom
            topMargin: 16
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: 16
        }
        visible: root.tab === "life"

        Row {
            id: lifeSettings
            height: 64
            spacing: 10

            Text {
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                text: "Players"
                font.pixelSize: 26
            }
            Repeater {
                model: [1, 2, 3, 4]
                delegate: Button {
                    id: playersButton
                    width: 60
                    // Switching resets the lives, so ask again during a game
                    property bool confirming: false
                    text: confirming ? "Sure?" : modelData
                    fontSize: confirming ? 18 : 28
                    checked: root.playerCount === modelData !== confirming
                    onClicked: {
                        if (root.gameInProgress && !confirming) {
                            confirming = true
                            playersConfirmTimer.restart()
                            return
                        }
                        confirming = false
                        root.playerCount = modelData
                        root.resetLives()
                    }
                    Timer {
                        id: playersConfirmTimer
                        interval: 3000
                        onTriggered: playersButton.confirming = false
                    }
                }
            }
            Item { width: 14; height: 1 }
            Text {
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                text: "Life"
                font.pixelSize: 26
            }
            Repeater {
                model: root.startingLives
                delegate: Button {
                    id: lifeButton
                    width: 70
                    // Switching resets the lives, so ask again during a game
                    property bool confirming: false
                    text: confirming ? "Sure?" : modelData >= 1000 ? modelData / 1000 + "k" : modelData
                    fontSize: confirming ? 22 : 28
                    checked: root.startingLife === modelData !== confirming
                    onClicked: {
                        if (root.gameInProgress && !confirming) {
                            confirming = true
                            lifeConfirmTimer.restart()
                            return
                        }
                        confirming = false
                        root.startingLife = modelData
                        root.resetLives()
                    }
                    Timer {
                        id: lifeConfirmTimer
                        interval: 3000
                        onTriggered: lifeButton.confirming = false
                    }
                }
            }
            Item { width: 14; height: 1 }
            Button {
                id: resetButton
                // Ask again before throwing away a game in progress
                property bool confirming: false
                width: 120
                text: confirming ? "Sure?" : "Reset"
                checked: confirming
                onClicked: {
                    if (confirming) {
                        confirming = false
                        root.resetLives()
                    } else {
                        confirming = true
                        confirmTimer.restart()
                    }
                }
                Timer {
                    id: confirmTimer
                    interval: 3000
                    onTriggered: resetButton.confirming = false
                }
            }
        }

        // Players across the table face the other way: the top row is upside down
        Item {
            id: players
            anchors {
                top: lifeSettings.bottom
                topMargin: 16
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            readonly property int topCount: root.playerCount === 1 ? 0 : root.playerCount === 4 ? 2 : 1
            readonly property int bottomCount: root.playerCount - topCount
            readonly property real rowHeight: (height - (topCount ? spacing : 0)) / (topCount ? 2 : 1)
            readonly property real spacing: 16

            Repeater {
                model: root.playerCount
                delegate: PlayerPanel {
                    readonly property bool onTop: index < players.topCount
                    readonly property int column: onTop ? index : index - players.topCount
                    readonly property int columns: onTop ? players.topCount : players.bottomCount
                    x: column * (players.width + players.spacing) / columns
                    y: onTop ? 0 : players.height - players.rowHeight
                    width: (players.width + players.spacing) / columns - players.spacing
                    height: players.rowHeight
                    upsideDown: onTop
                    player: index
                }
            }
        }
    }

    // Dice
    Column {
        id: diceView
        anchors {
            top: tabs.bottom
            topMargin: 24
            left: parent.left
            right: parent.right
            margins: 16
        }
        spacing: 20
        visible: root.tab === "dice"

        Row {
            height: 64
            spacing: 10
            Text {
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                text: "How many"
                font.pixelSize: 26
            }
            Repeater {
                model: [1, 2, 3, 4, 5]
                delegate: Button {
                    width: 70
                    text: modelData
                    checked: root.diceCount === modelData
                    onClicked: { root.diceCount = modelData; root.save() }
                }
            }
        }

        Grid {
            id: diceGrid
            columns: 4
            spacing: 16
            readonly property real keyWidth: (diceView.width - 3 * spacing) / 4
            Repeater {
                model: root.dice
                delegate: Button {
                    width: diceGrid.keyWidth
                    height: 140
                    text: modelData.name
                    fontSize: 44
                    onClicked: root.roll(modelData)
                }
            }
        }

        // Result of the last roll
        Rectangle {
            width: parent.width
            height: 420
            border.width: 3
            radius: 12

            Text {
                anchors {
                    top: parent.top
                    left: parent.left
                    margins: 16
                }
                text: root.lastRoll ? root.lastRoll.label : "Tap a die to roll"
                font.pixelSize: 32
            }
            Text {
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 16
                }
                visible: root.lastRoll !== null
                text: "#" + root.rollNumber
                font.pixelSize: 28
                color: "#606060"
            }
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.lastRoll && root.lastRoll.values.length > 1 ? -30 : 10
                visible: root.lastRoll !== null
                text: {
                    if (!root.lastRoll) {
                        return ""
                    }
                    if (root.lastRoll.coin) {
                        return root.lastRoll.values.length === 1 ? root.lastRoll.text
                            : root.lastRoll.values.filter(v => v === 1).length + " heads"
                    }
                    return String(root.lastRoll.values.reduce((a, b) => a + b, 0))
                }
                font.pixelSize: root.lastRoll && root.lastRoll.coin ? 110 : 200
                font.bold: true
            }
            // The individual dice, when rolling several
            Text {
                anchors {
                    bottom: parent.bottom
                    bottomMargin: 24
                    horizontalCenter: parent.horizontalCenter
                }
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: root.lastRoll !== null && root.lastRoll.values.length > 1
                text: root.lastRoll ? root.lastRoll.text : ""
                font.pixelSize: 36
            }
        }

        Text {
            visible: root.history.length > 0
            text: "Previous rolls"
            font.pixelSize: 28
            font.bold: true
        }
        Repeater {
            model: root.history.slice(0, 8)
            delegate: Text {
                text: modelData
                font.pixelSize: 26
                elide: Text.ElideRight
                width: diceView.width
            }
        }
    }

    // The drawer's freehand notes, as an image in the data folder
    readonly property string notesPath: "notes.svg"

    NotesDrawer {
        id: notesDrawer
        anchors.fill: parent
        z: 50
        visible: !matchesView.visible && !tracker.visible
        onEdited: notesTimer.restart()
    }

    Timer {
        id: notesTimer
        interval: 800
        onTriggered: backend.sendMessage(root.msgWrite, root.notesPath + "\n"
            + root.svgOf(notesDrawer.strokes, notesDrawer.inkWidth, notesDrawer.inkHeight))
    }

    Matches {
        id: matchesView
        anchors.fill: parent
        z: 100
        decks: root.decks
        onClose: visible = false
        onOpenMatch: (file, match) => root.openMatch(file, match)
        onNewMatch: (deck, opponent, toss) => root.newMatch(deck, opponent, toss)
        onShare: on => backend.sendMessage(root.msgShare, on ? "on" : "off")
    }

    Tracker {
        id: tracker
        anchors.fill: parent
        z: 101
        decks: root.decks.map(d => d.name)
        onSave: root.saveMatch()
        onChangeDeck: deck => root.changeDeck(deck)
        onBack: {
            visible = false
            root.refreshLibrary()
            matchesView.deck = tracker.match ? tracker.match.deck : ""
            matchesView.visible = true
        }
        onRematch: {
            back()
            matchesView.rematch(tracker.match.deck, tracker.match.opponent)
        }
    }

    component PlayerPanel: Item {
        id: panel
        property int player
        property bool upsideDown: false
        property int recentChange: 0   // shown for a moment, to see what a series of taps added up to
        property bool recentEntry: false // whether the current series of taps has a history entry

        function change(delta) {
            const merge = recentTimer.running && recentEntry
            recentEntry = root.changeLife(player, delta, merge)
            recentChange += delta
            recentTimer.restart()
        }

        Timer {
            id: recentTimer
            interval: 2500
            onTriggered: panel.recentChange = 0
        }

        Rectangle {
            anchors.fill: parent
            rotation: panel.upsideDown ? 180 : 0
            border.width: 4
            radius: 16

            readonly property real lifeSize: Math.min(width * 0.32, height * 0.36)
            readonly property real historyWidth: root.lifeScale === 1 ? 46 : 74
            // The life total sits above the small counters
            readonly property real lifeOffset: -height * 0.14

            Text {
                anchors {
                    top: parent.top
                    horizontalCenter: parent.horizontalCenter
                    topMargin: 12
                }
                text: "Player " + (panel.player + 1)
                font.pixelSize: 26
            }
            Text {
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 12
                }
                visible: panel.recentChange !== 0
                text: (panel.recentChange > 0 ? "+" : "−") + Math.abs(panel.recentChange)
                font.pixelSize: 34
                font.bold: true
            }

            // Tap the left half to lose life, the right half to gain it
            Text {
                anchors {
                    left: parent.left
                    leftMargin: parent.historyWidth + 20
                    verticalCenter: parent.verticalCenter
                    verticalCenterOffset: parent.lifeOffset
                }
                text: "−"
                font.pixelSize: parent.lifeSize * 0.5
                color: "#808080"
            }
            Text {
                anchors {
                    right: parent.right
                    rightMargin: parent.width * 0.06
                    verticalCenter: parent.verticalCenter
                    verticalCenterOffset: parent.lifeOffset
                }
                text: "+"
                font.pixelSize: parent.lifeSize * 0.5
                color: "#808080"
            }
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: parent.lifeOffset
                anchors.horizontalCenterOffset: parent.historyWidth / 2
                // Shrinks to fit totals in the thousands between the − and +
                width: parent.width * 0.64 - parent.historyWidth
                horizontalAlignment: Text.AlignHCenter
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 24
                text: root.lives[panel.player] ?? ""
                font.pixelSize: parent.lifeSize
                font.bold: true
            }
            TapHandler {
                onTapped: (point) => panel.change((point.position.x < parent.width / 2 ? -1 : 1) * root.lifeScale)
            }

            // Life history, newest at the bottom; the oldest scroll off the top
            Item {
                anchors {
                    top: parent.top
                    topMargin: 52
                    bottom: lifeButtons.top
                    bottomMargin: 12
                    left: parent.left
                    leftMargin: 12
                }
                width: parent.historyWidth
                clip: true
                Column {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    Repeater {
                        model: root.lifeHistory[panel.player] || []
                        delegate: Text {
                            width: parent.width
                            text: modelData
                            font.pixelSize: 20
                            color: "#505050"
                        }
                    }
                }
            }

            // Small counters, for poison, commander damage and such
            Row {
                id: smallCounters
                anchors {
                    bottom: parent.bottom
                    bottomMargin: 12
                    horizontalCenter: parent.horizontalCenter
                }
                readonly property real counterWidth: Math.min(96, (parent.width - 40) / 4 - spacing)
                spacing: Math.min(28, parent.width * 0.04)
                Repeater {
                    model: 4
                    delegate: Column {
                        id: counter
                        required property int index
                        readonly property int value: (root.counters[panel.player] || [])[index] ?? 0
                        spacing: 4
                        Button {
                            width: parent.parent.counterWidth
                            height: 48
                            text: "+"
                            onClicked: root.changeCounter(panel.player, counter.index, 1)
                        }
                        Text {
                            width: parent.parent.counterWidth
                            horizontalAlignment: Text.AlignHCenter
                            text: counter.value < 0 ? "−" + -counter.value : counter.value
                            font.pixelSize: 40
                            font.bold: counter.value !== 0
                            color: counter.value !== 0 ? "black" : "#909090"
                            // Taps between the buttons shouldn't change the life total
                            TapHandler {
                                gesturePolicy: TapHandler.WithinBounds
                            }
                        }
                        Button {
                            width: parent.parent.counterWidth
                            height: 48
                            text: "−"
                            onClicked: root.changeCounter(panel.player, counter.index, -1)
                        }
                    }
                }
            }

            Row {
                id: lifeButtons
                anchors {
                    bottom: smallCounters.top
                    horizontalCenter: parent.horizontalCenter
                    bottomMargin: 16
                }
                height: Math.min(64, parent.height * 0.18)
                spacing: 16
                Button {
                    width: root.lifeScale === 1 ? 90 : 120
                    text: "−" + 5 * root.lifeScale
                    onClicked: panel.change(-5 * root.lifeScale)
                }
                Button {
                    width: root.lifeScale === 1 ? 90 : 120
                    text: "+" + 5 * root.lifeScale
                    onClicked: panel.change(5 * root.lifeScale)
                }
            }
        }
    }
}
