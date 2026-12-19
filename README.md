<p align="center"><img src="Design/logo-wordmark.png" alt="Block Blurst" width="420"></p>

# Block Blurst

[![GitHub stars](https://img.shields.io/github/stars/lmcoolj/Block-Blurst?style=social)](https://github.com/lmcoolj/Block-Blurst/stargazers)

Like it? Give it a star. It helps more people find the game.

A calm, ad-free block-placement puzzle for iPhone and iPad. Drag pieces from a tray of
three onto an 8×8 board. When a row or column fills up, it bursts. The game ends
when none of the pieces in your tray fit anywhere.

The app has three games, picked on the main menu. Each keeps its own saved game and best score:

| Game | How it plays |
| --- | --- |
| **Block Blurst** | The puzzle: drag pieces from the tray onto the 8×8 board |
| **Block Drop** | Falling blocks on a 10×20 board, with hold, a landing shadow, levels and music |
| **Sand Blurst** | Pieces crumble into sand. Join one color from the left wall to the right to clear it |

Both falling games use the same gestures: drag to steer, tap to turn (the left half of the
screen turns the other way), pull down to fall faster, flick down to drop. In Block Drop,
swipe up to hold a piece.

- **Block Drop scoring:** 100 × rows² × level for a clear, plus 1 point per square pulled down
  and 2 per square dropped. Every 10 rows is a new level, about a fifth faster.
- **Sand Blurst scoring:** 1 point per grain cleared × level, plus 1 per grain pulled or dropped.
  Every 4 clears is a new level.
- **Music:** our own arrangement of *Korobeiniki*, a Russian folk song in the public domain,
  synthesized in code. It plays in silent mode too, has its own switch in Block Drop's
  settings, and stays quiet while you're playing your own music.

- **Offline.** The app makes no network requests at all.
- **No third-party code.** No ads, analytics, crash reporters or tracking. Apple frameworks only
  (SwiftUI, SpriteKit, UIKit).
- **No accounts or permissions.** Your game, best score and settings stay on the device.
- **Fair deals.** Every tray is checked by search to be playable before you see it (see below).

## Requirements

- Xcode 26 or newer
- iOS 17.0 or newer
- iPhone (portrait) or iPad (any orientation, any window size)

## Build and run

Open `Block Blurst/Block Blurst.xcodeproj`, pick an iPhone simulator or device, and run the
**Block Blurst** scheme. From the command line:

```bash
cd "Block Blurst" && xcodebuild -scheme "Block Blurst" -destination "platform=iOS Simulator,name=iPhone 17" build
```

Debug builds accept launch arguments (set them in the scheme or with `simctl launch`):

| Argument | What it does |
| --- | --- |
| (any scenario) | Skips the main menu |
| `-scenario clear` | Starts on a board where the 2×2 square clears 4 lines and empties the board |
| `-scenario gameover` | Starts on a checkerboard one move from game over |
| `-scenario blurst` | Starts where the 3×3 square makes a 6-line BLOCK BLURST and empties the board |
| `-skin watermelon` (or `lava`, `magma`) | Starts with that block skin |
| `-game drop` (or `sand`) | Opens that game without the menu |
| `-prepared` | With `-game`: starts one move from a big clear |
| `-slowmo` | Runs animations at 1/10 speed |

## Tests

```bash
cd "Block Blurst" && xcodebuild test -scheme "Block Blurst" -destination "platform=iOS Simulator,name=iPhone 17" -only-testing:"Block BlurstTests"
```

That runs everything, including the bot simulation, which takes about 4 minutes. For a quick
run, add `-skip-testing:"Block BlurstTests/SimulationTests"`. To save the simulation report to
a file, set `TEST_RUNNER_SIM_REPORT_PATH=/path/to/report.txt` before `xcodebuild`.

The suite covers placement, line clears, scoring, game over, the tray flow, the solver
(checked against a brute-force reference), the generator's fallbacks, starting boards,
determinism from a seed, and save/load.

## Project layout

```
Block Blurst/Block Blurst/
  Core/          Game rules: no UIKit, all value types, fully unit tested
    Board.swift            64-bit bitboard, placement, line clears
    Shape.swift            Pieces built from "#." patterns
    PieceCatalog.swift     The 37 pieces and their weights
    TraySolver.swift       Search: can these pieces all be placed?
    TrayGenerator.swift    Deals fair trays, with fallbacks
    StartBoardGenerator.swift
    SeededRNG.swift        SplitMix64, seedable and saved with the game
    Game.swift             Score, tray, turns, game over
    Arcade/                Rules for Block Drop and Sand Blurst, and the list of games
  Render/        SpriteKit drawing: theme colours, block sprites, haptics
  UI/            SwiftUI overlays: main menu, settings panel, game-over card
  Persistence/   Save file and settings
  Arcade/        The scenes for Block Drop and Sand Blurst, and what they share
  GameScene.swift          Board, tray, drag and drop, animations
  GameViewController.swift Hosts the scene, autosaves, shows overlays
Design/          Logo artwork and the script that draws it
```

## How fairness works

Every tray is dealt so that **all three pieces can be placed**, in some order, on the current
board. That includes the lines that clear between placements.

1. The generator draws three pieces by weight (table below) from a seeded random number
   generator.
2. `TraySolver` tries every order and every position, clearing full lines after each placement,
   and stops at the first way to place all three. Boards it has already proved hopeless are
   remembered, and identical pieces are only tried once.
3. If the tray can't be placed, it re-rolls. After 30 tries it draws only pieces of up to 4
   cells (20 tries), then up to 3 cells, then up to 2, and finally three single blocks.

The last step always works: a board you can reach in play has no full rows (they would have
cleared), so it has at least 8 empty cells, and three single blocks always fit.

There is **no adaptive difficulty**. The weights never change with your score, the board or your
history, so the game doesn't get easier or harder to steer you. It gets harder only because the
board fills up.

### Piece weights

The total weight is 55, so a weight of 1 is about a 1.8% chance per draw.

| Group | Pieces | Weight each |
| --- | --- | --- |
| Small | dot, 2-line (×2 orientations) | 3 |
| Lines | 3-line ×2 · 4-line ×2 · 5-line ×2 | 3 · 2 · 1 |
| Blocks | 2×2 square · 3×3 square · 3×2 and 2×3 rectangles | 3 · 1 · 1 |
| Corners | 3-cell corner ×4 · 5-cell big corner ×4 | 2 · 1 |
| Hooks | 4-cell L-hooks ×8 | 1 |
| Twists | T-shapes ×4 · S/Z-shapes ×4 | 1 |

## Scoring

| Event | Points |
| --- | --- |
| Placing a piece | 10 per cell |
| Clearing lines in one move (a combo) | 100 × n²: 100, 400, 900, 1,600, 2,500, 3,600 |
| **BLOCK BLURST:** the biggest combo possible (6 lines, with the 3×3 square) | +5,000 bonus |
| Emptying the whole board | +1,000 bonus (and a rainbow) |

Bigger combos are worth more for every line: a 4-line combo scores 16 times a single line. The
biggest possible combo is worked out from the piece catalog (the widest-plus-tallest piece), so
it stays right if pieces change. A BLOCK BLURST fills the screen with "BLOCK BLURRRRSTT!!!" in
gold, with rings, sparkles and a drum-roll of haptics. There are no streaks across moves: each
move scores on its own.

### Block skins

Every time you empty the board, after the rainbow, the blocks change look for the rest of that
game: **Watermelon** (green rind, red flesh, seeds), then **Lava** (molten and glowing), then
**Magma** (dark rock with glowing cracks), then back to the plain colours. The skin is saved with
the game. All the artwork is drawn in code (`Render/BlockSkin.swift`).

## Simulation results

The `SimulationTests` suite plays thousands of games with two bots and checks every tray the
generator deals against an independent brute-force solver.

| Bot | Games | Trays dealt | Unplaceable trays | Fallback deals | Slowest move + deal |
| --- | --- | --- | --- | --- | --- |
| Random (picks any legal move) | 5,000 | 26,454 | **0** | 1 | 8.2 ms |
| Greedy (picks the best-scoring move) | 1,000 | 88,425 | **0** | 0 | 5.0 ms |

The solver and the reference never disagreed, and no game ended on a freshly dealt tray.
Median scores were 590 (random bot) and 16,630 (greedy bot). Times are from a Debug build in
the iOS Simulator on an Apple-silicon Mac, with other builds running at the same time. A typical
move plus deal takes well under a millisecond (p99 0.55 ms and 0.10 ms), so dealing doesn't drop
frames at 60 fps. The rare slowest case is about one frame.

## Design

- **Palette "Dusk".** Six piece colours on soft grey-lilac in light mode and deep navy in dark
  mode. A button on the main menu switches between them; Settings can also match the device.
- **Motion.** Placed pieces settle with a small squash. Cleared lines burst outward in a wave
  with flying shards. A clean board turns everything rainbow for 3 seconds; with Reduce Motion
  on, the rainbow holds still.
- **Haptics.** A soft bump when you pick up a piece, a tick each time its shadow snaps to a new
  spot (a firmer one when dropping there would clear lines), a light tap on placement, combo
  hits that roll faster and harder with every extra line, a drum roll for a BLOCK BLURST, a
  success pattern for a clean board, and a distinct buzz at game over. You can turn them off in
  Settings.
- **Sound.** Original sound effects synthesized in code at launch (`Render/SoundEffects.swift`),
  with no audio files. A single line rings a two-note chime. A combo climbs a pentatonic scale,
  one note per line, and lands on a chord that gets fuller with each extra line. A BLOCK BLURST
  gets a deep boom, a rising run timed to the haptic drum roll, a big shimmering chord and
  sparkles. Sounds use the ambient audio session, so they mix with your music and follow the
  ring/silent switch. You can turn them off in Settings.
- **Logo.** The mark is a staircase of blocks with the top-right block bursting off. It is drawn
  by `Design/make-logo.swift`, which also writes the app icon in standard, dark and tinted
  versions. Regenerate everything with `swift Design/make-logo.swift` from the repository root.

## Screens

- **Main menu** at launch: the logo, your best score, **Continue** (with the score of your saved
  game) or **Play**, **New game** (asks first if a game is in progress) and **Settings**. The
  house button in the game, or **Main menu** on the game-over card, brings you back. The game
  waits underneath, saved.
- **Game:** the board, the tray, and the score with your best above it.
- **Settings** panel and **game-over** card are drawn over the game. Swipe the settings panel
  down (or tap outside it) to close it.

## iPad

The board grows to fill the window, up to a comfortable size. iPad has an extra **Layout**
setting:

- **Automatic** (default): side by side when the window is wider than tall, stacked otherwise.
- **Stacked:** the board on top, the tray underneath, as on iPhone.
- **Side by side:** the board on the left, with the score and a vertical tray on the right.

The game, menu and settings adapt as the window is rotated or resized in multitasking, and the
menu and settings scroll if the window is too short for them.

## Settings

- **Starting board:** Empty (default), or Partly filled, which starts with 16 cells (a quarter of
  the board) scattered in small clumps and never a complete line.
- **Layout** (iPad only): Automatic, Stacked or Side by side.
- **Drag sensitivity:** 1× (pieces follow your finger) up to 2× in five steps, 1.25× by default.
  Higher settings move the piece further than your finger, so you can reach across the board
  with a small thumb movement. Tap a step or slide your finger along the steps.
- **Sound:** on or off.
- **Haptics:** on or off.
- **New game** and **Reset best**, each with a confirmation.

## Web version

`Web/index.html` is a homepage and a playable web version of the game in one file with no
dependencies: the same pieces, fair deals, combos, BLOCK BLURST, block skins and synthesized
sounds. Its only network request is the GitHub star count. Your game and best score are kept in the browser's local
storage. A button switches between light and dark; until you use it, the page follows your system.
While you play, the page is locked to one screen, so dragging never scrolls it. Open the file in a browser, or serve the folder:

```bash
python3 -m http.server --directory Web
```

## Privacy

Block Blurst collects nothing. The current game is saved as a small JSON file in the app's
Application Support folder. The best score and settings are kept in `UserDefaults`. Nothing
leaves the device.
