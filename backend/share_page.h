// The Wi-Fi page: the decks, their matches, a match's games (life totals,
// mulligans, notes), drawn by the browser from /api/library, the same JSON
// as the app's; files from /file/<path>, everything from /all.zip.
#pragma once

constexpr const char *SHARE_PAGE = R"html(<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Dice &amp; Life games</title>
<style>
body { font-family: sans-serif; max-width: 52rem; margin: 2rem auto; padding: 0 1rem; color: #111 }
a { color: inherit }
table { border-collapse: collapse; width: 100% }
td, th { padding: .4rem .5rem; border-bottom: 1px solid #ccc; text-align: left; vertical-align: top }
.muted { color: #666 }
.game { border: 2px solid #111; border-radius: 8px; padding: .8rem 1rem; margin: 1rem 0 }
.game img { width: 100%; border: 1px solid #ccc; margin-top: .6rem }
.links a { margin-right: 1rem }
</style></head><body>
<h1>Games</h1>
<p class="links"><a href="#">Decks</a><a href="/file/matches.csv?download">All matches (CSV)</a><a href="/all.zip">Everything (.zip)</a></p>
<div id="view">Loading…</div>
<script>
let decks = []
const esc = text => String(text ?? "").replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c])
const when = iso => iso ? new Date(iso).toLocaleString([], { dateStyle: "medium", timeStyle: "short" }) : ""
const result = m => (m.result === "won" ? "Won " : m.result === "lost" ? "Lost " : m.result === "draw" ? "Drew " : "Playing ")
    + m.score.me + "–" + m.score.opponent
const record = list => {
    const n = r => list.filter(e => e.match.result === r).length
    return n("won") + "–" + n("lost") + (n("draw") ? "–" + n("draw") : "")
}
const side = s => s === "me" ? "me" : "them"
const fileUrl = path => "/file/" + path.split("/").map(encodeURIComponent).join("/")
const notesFile = (file, game) => file.replace(/\.json$/, "") + " - game " + (game + 1) + ".svg"

function showDecks() {
    if (!decks.length) return "<p>No games yet.</p>"
    return "<table><tr><th>Deck</th><th>Matches</th><th>Record</th></tr>" + decks.map(d =>
        `<tr><td><a href="#deck=${encodeURIComponent(d.name)}">${esc(d.name)}</a></td><td>${d.matches.length}</td><td>${record(d.matches)}</td></tr>`).join("")
        + "</table>"
}

function showDeck(name) {
    const deck = decks.find(d => d.name === name)
    if (!deck) return "<p>No such deck.</p>"
    return `<h2>${esc(deck.name)}</h2><p class="muted">${deck.matches.length} matches · ${record(deck.matches)}</p>`
        + "<table><tr><th>When</th><th>Against</th><th>Toss</th><th>Result</th><th></th></tr>"
        + deck.matches.slice().reverse().map(e => `<tr><td>${when(e.match.started)}</td><td><a href="#match=${encodeURIComponent(e.file)}">${esc(e.match.opponent)}</a></td>`
            + `<td>${e.match.toss === "me" ? "won" : "lost"}</td><td>${result(e.match)}</td><td><a href="${fileUrl(e.file)}?download">JSON</a></td></tr>`).join("")
        + "</table>"
}

function showMatch(file) {
    const entry = decks.flatMap(d => d.matches).find(e => e.file === file)
    if (!entry) return "<p>No such match.</p>"
    const m = entry.match
    let html = `<h2>${esc(m.deck)} vs ${esc(m.opponent)}</h2>`
        + `<p>${when(m.started)} · toss ${m.toss === "me" ? "won" : "lost"} · <b>${result(m)}</b> · <a href="${fileUrl(file)}?download">JSON</a>`
        + ` · <a href="#deck=${encodeURIComponent(m.deck)}">${esc(m.deck)}</a></p>`
    m.games.forEach((g, i) => {
        const last = g.life[g.life.length - 1]
        const totals = who => g.life.map(e => e[who]).filter((t, k, all) => k === 0 || t !== all[k - 1]).join(" → ")
        html += `<div class="game"><h3>Game ${i + 1}: ${g.winner === "me" ? "won" : g.winner === "opponent" ? "lost" : g.winner === "draw" ? "drawn" : "playing"}`
            + ` <span class="muted">${last.me}–${last.opponent}</span></h3>`
            + `<p>On the play: ${side(g.onThePlay)} · mulligans: me ${g.mulligans.me}, them ${g.mulligans.opponent}</p>`
            + `<p>My life: ${totals("me")}<br>Their life: ${totals("opponent")}</p>`
            + `<a href="${fileUrl(notesFile(file, i))}?download"><img src="${fileUrl(notesFile(file, i))}" alt="Notes, game ${i + 1}"></a></div>`
    })
    return html
}

function route() {
    const hash = decodeURIComponent(location.hash.slice(1))
    document.getElementById("view").innerHTML = hash.startsWith("deck=") ? showDeck(hash.slice(5))
        : hash.startsWith("match=") ? showMatch(hash.slice(6)) : showDecks()
}

fetch("/api/library").then(r => r.json()).then(data => { decks = data.decks; route() })
    .catch(() => document.getElementById("view").textContent = "Couldn't read the games")
window.addEventListener("hashchange", route)
</script></body></html>
)html";
