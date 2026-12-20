# Dice & Life

Life counters and dice for tabletop games (Magic: The Gathering and others) on
the reMarkable Paper Pro family, as an [AppLoad](https://github.com/asivery/rm-appload) app.

<img src="docs/life.png" width="320" alt="Life counters for 4 players"> <img src="docs/dice.png" width="320" alt="Rolling 5 d20">

- **Life**: 1 to 4 players starting at 20, 25, 30 or 40. Tap the left half of a
  player's panel to lose 1 life, the right half to gain 1, or use −5 and +5.
  Players across the table get upside-down panels, and each panel shows what
  the last few taps added up to. Each panel also has 4 small counters
  (poison, commander damage…), starting at 0. For games with life in the
  thousands, like Yu-Gi-Oh, ×100 (top right) counts by 100 and 500 instead,
  starting at 4000, 8000, 10000 or 16000. A small column on the side of each
  panel lists the player's life totals, taps in quick succession making a
  single entry.
- **Dice**: a coin, d4, d6, d8, d10, d12, d20 and d100, 1 to 5 at a time, with
  the total and the previous rolls. Each roll is numbered, so rolling the same
  result twice still visibly changes the screen.

- **Notes**: a drawer on the right edge, folded by default (the arrow and pen
  tab), opens a white page to write on freehand with the pen. The notes are
  kept, as `notes.svg` in the app's data folder; Clear empties the page.

- **Games** (top left): a match tracker for competitive 1 against 1 Magic,
  best of three, from 20 life.
  - **New match**: your deck (one of yours, or New…), who you're playing
    against (typed), who won the toss.
  - **The match**: life totals on top (tap halves, −5/+5, each player's
    history and mulligans), notes written with the pen below, a page per game.
    I won, Draw or They won ends a game and starts the next (its loser on the
    play) until a player has won two. The top bar has the games (G1, G2…), the
    deck, the opponent, the toss and who's on the play: tap one to change it.
  - **The decks**: each with its record; open one for its matches, newest
    first, and open a match to see or go on with it.
  - **Share over Wi-Fi** (on the decks screen) serves a page at
    `http://<the tablet's address>:8080` for browsers on the same network: the
    decks, their matches, each game's life totals, mulligans and notes, and
    downloads (a match's JSON, its notes, matches.csv, or everything as a zip).
    The server is `http_share.h`, from [xochitl-helpers](https://github.com/cyprienruffino/xochitl-helpers).

  Matches are files in `~/.local/share/dice/decks/<deck>/`: `<date> vs
  <opponent>.json` (deck, opponent, toss, score, result, and per game who was
  on the play, the mulligans, the winner and the life totals), and each game's
  notes as an image beside it, `… - game 1.svg`. `~/.local/share/dice/matches.csv`
  lists every match, a line each, for spreadsheets.

Life totals and rolls are saved in `~/.local/share/dice/state.json`, so a game
survives closing the app. The backend (`backend/`) does that saving and reads
and writes the matches' files; the frontend is `ui/` (`main.qml`, the tracker
in `Matches.qml` and `Tracker.qml`).

## With reNix

[reNix](https://github.com/cyprienruffino/reNix) builds and installs it (a
plain AppLoad app: no recipe of its own needed). In your config's flake
inputs:

```nix
dice = { url = "git+https://github.com/cyprienruffino/remarkable-dice?submodules=1"; flake = false; };
```

and in its home-manager configuration:

```nix
remarkable.appload.apps.dice.src = inputs.dice;
```

## Building

The helpers (native ink, the pen's strokes, Wi-Fi sharing) are the
[xochitl-helpers](https://github.com/cyprienruffino/xochitl-helpers) submodule:
clone with `git clone --recursive`, or run `git submodule update --init`.

In `nix develop` (from [nix-remarkable-sdk](https://github.com/cyprienruffino/nix-remarkable-sdk)):

```sh
# On the PC, with the backend
cmake -B build-pc -G Ninja && cmake --build build-pc
cmake --install build-pc --prefix dist-pc/dice
appload-run dist-pc/dice

# On the tablet
cmake -B build-rm -G Ninja -DCMAKE_TOOLCHAIN_FILE=$RM_TOOLCHAIN_FILE && cmake --build build-rm
cmake --install build-rm --prefix dist/dice
rm-deploy dist/dice
```
