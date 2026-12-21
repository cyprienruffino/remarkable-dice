# Dice & Life

Life counters, dice and a Magic: The Gathering match tracker for the
reMarkable Paper Pro and Paper Pro Move, as an
[AppLoad](https://github.com/asivery/rm-appload) app.

<img src="docs/life.png" width="320" alt="Life counters for 4 players"> <img src="docs/dice.png" width="320" alt="Rolling 5 d20">

## Features

- **Life counters** for 1 to 4 players, starting at 20, 25, 30 or 40. Tap
  the left half of a panel to lose a life, the right half to gain one, or
  use −5 and +5. Players across the table get upside-down panels. Each
  panel shows what the last taps added up to, keeps a history of life
  totals, and has four small counters (poison, commander damage...). For
  games with life in the thousands, ×100 counts by 100 and 500.
- **Dice**: a coin, d4, d6, d8, d10, d12, d20 and d100, up to five at a
  time, with the total and the previous rolls.
- **Notes**: a drawer on the right edge with a page to write on with the
  pen.
- **A match tracker** for 1v1 Magic, best of three:
  - record your decks, opponents and who won the toss;
  - each game has life totals, mulligans, who's on the play, and a page of
    handwritten notes;
  - each deck shows its record and its matches;
  - **Share over Wi-Fi** serves a page to browsers on the same network,
    with every match and downloads: a match as JSON, its notes as SVG,
    all matches as CSV, or everything as a zip.

A game in progress survives closing the app.

## Installing

The tablet needs [xovi](https://github.com/asivery/xovi) and AppLoad. For
writing at the pen's native speed, it also needs
[xochitl-helpers](https://github.com/cyprienruffino/xochitl-helpers)' xovi
extension; without it the notes still work, drawn more slowly.

To install the latest release from a PC, with the tablet in developer mode
and connected over USB (or replace `10.11.99.1` with its address on Wi-Fi):

```sh
curl -L https://github.com/cyprienruffino/remarkable-dice/releases/latest/download/dice-aarch64.tar.gz | ssh root@10.11.99.1 'tar -xzf - -C /home/root/xovi/exthome/appload/'
```

then tap **Reload** in AppLoad's menu. To update, run it again with the app
closed. SSH asks for the tablet's password, shown in its settings on the
*Copyrights and licenses* page.

Or, with [reNix](https://github.com/cyprienruffino/reNix), add the repo to
your configuration's flake inputs:

```nix
dice = { url = "git+https://github.com/cyprienruffino/remarkable-dice?submodules=1"; flake = false; };
```

and the app to its home-manager configuration:

```nix
remarkable.appload.apps.dice.src = inputs.dice;
```

## Your data

Everything is in `~/.local/share/dice/` on the tablet:

| File | |
| --- | --- |
| `state.json` | the current life totals and rolls |
| `notes.svg` | the notes drawer's page |
| `decks/<deck>/<date> vs <opponent>.json` | a match: toss, games, life totals, mulligans, result |
| `decks/<deck>/<date> vs <opponent> - game N.svg` | a game's notes |
| `matches.csv` | every match, one per line |

## Building

Clone with its submodule (`git clone --recursive`), then, in the dev shell
of [reNix-devtools](https://github.com/cyprienruffino/reNix-devtools)
(`nix develop github:cyprienruffino/reNix-devtools`):

```sh
# For the PC, to try it with appload-run
cmake -B build-pc -G Ninja && cmake --build build-pc
cmake --install build-pc --prefix dist-pc/dice
appload-run dist-pc/dice

# For the tablet
cmake -B build-rm -G Ninja -DCMAKE_TOOLCHAIN_FILE=$RM_TOOLCHAIN_FILE && cmake --build build-rm
cmake --install build-rm --prefix dist/dice
rm-deploy dist/dice
```

The frontend is in `ui/` (QML); the backend, in `backend/` (C++), saves the
state and reads and writes the matches' files. The JSON is handled in QML.
