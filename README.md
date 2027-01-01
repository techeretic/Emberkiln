<p align="center">
  <img src="docs/hero.png" alt="Emberkiln: the brick breaker with no last level. For iPhone and iPad." width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17%2B-FF8A3D?style=for-the-badge" alt="iOS 17 or later">
  <img src="https://img.shields.io/badge/iPhone%20%2B%20iPad-FF5D6C?style=for-the-badge" alt="iPhone and iPad">
  <img src="https://img.shields.io/badge/Swift-5-FF9F43?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5">
  <img src="https://img.shields.io/badge/SwiftUI%20%2B%20SpriteKit-4DA8FF?style=for-the-badge" alt="SwiftUI and SpriteKit">
  <img src="https://img.shields.io/badge/packages-none-62E08A?style=for-the-badge" alt="No packages">
  <img src="https://img.shields.io/badge/network-never-9B7BFF?style=for-the-badge" alt="Never uses the network">
  <img src="https://img.shields.io/badge/license-Apache%202.0-FF6BCB?style=for-the-badge" alt="Apache 2.0 license">
</p>

# Emberkiln

A paddle-and-ball brick breaker for iPhone and iPad. Keep the ember in play, break every brick, and see how far you get:
**there is no last level**.

There is an Android version too, in open beta on Google Play. The steps to join are on
[emberkiln.prathamesh.dev](https://emberkiln.prathamesh.dev/#android).

<p align="center">
  <img src="docs/menu.png" width="240" alt="The Emberkiln menu">
  <img src="docs/play.png" width="240" alt="Level 1 with the ball in play">
  <img src="docs/over.png" width="240" alt="Game over with a new best score">
</p>

Website: [emberkiln.prathamesh.dev](https://emberkiln.prathamesh.dev) · [Privacy](https://emberkiln.prathamesh.dev/privacy.html) · [Support](https://emberkiln.prathamesh.dev/support.html)

It grew out of [Bricks on prathamesh.tools](https://prathamesh.tools/tools/bricks/), and keeps what makes that one
feel right: the paddle sets the angle, and the ball never slips through a brick.

## The game

| | |
|---|---|
| ♾️ **Unlimited levels** | Every level is made from its number and the field's shape, so level 57 is the same level 57 on every device. Twelve shapes, more rows, tougher bricks and a faster ball as you climb. |
| 🔥 **Multiplier** | Break bricks without touching the paddle and each one is worth more, up to ×8. |
| 🏆 **High scores** | Your ten best games, kept on the device. |
| 🔊 **Sound and haptics** | Each has its own switch. Sound obeys the silent switch and plays over your music. |
| 📱 **iPhone and iPad** | Start a game with an iPad sideways and you get the wide field: fifteen bricks across, fewer rows, and a paddle that covers less of it. Upright, it is the same tall field as on iPhone. Turn the iPad mid-game and the bricks stay put; the pause screen lets you play the level again on the other field. |
| 🔒 **Private** | No network, no accounts, no tracking. Nothing leaves the device. |

### Bricks

<p align="center">
  <img src="docs/bricks.png" alt="Five kinds of brick: plain takes one hit, outlined two, filled centre three, steel can't be broken, glowing blows up its neighbours." width="100%">
</p>

### Power-ups

Some bricks drop one when they break. Catch it with the paddle.

<p align="center">
  <img src="docs/powerups.png" alt="Five power-ups: wide paddle for 12 seconds, two more balls, slow ball for 10 seconds, fireball for 8 seconds, extra life up to five." width="100%">
</p>

| | What it does | How often |
|---|---|---|
| 🟦 Wide paddle | A wider paddle for 12 seconds | 30 in 100 |
| 🟩 Two more balls | Splits one ball into three | 28 in 100 |
| 🟪 Slow ball | A slower ball for 10 seconds | 22 in 100 |
| 🟧 Fireball | Burns straight through bricks for 8 seconds | 14 in 100 |
| 🩷 Extra life | One more life, up to five | 6 in 100 |

### Scoring

| For | Points |
|---|---|
| Breaking a brick | 10 × the hits it needed × your multiplier |
| Setting off a glowing brick | 20 × your multiplier |
| Catching a power-up | 25 |
| Clearing a level | 100 × the level number |

The multiplier goes up by one for every four bricks you break in a row, and drops back to ×1 when the ball touches
the paddle.

### A round

```mermaid
%%{init: {'theme': 'base', 'themeVariables': {'primaryColor': '#1B1340', 'primaryTextColor': '#FFE3A6', 'primaryBorderColor': '#FF8A3D', 'lineColor': '#FF8A3D', 'textColor': '#FF8A3D', 'fontFamily': 'ui-rounded, system-ui, sans-serif'}}}%%
flowchart LR
    menu([Menu]) -->|Play| ready([Ball on the paddle])
    ready -->|Tap| play([Ball in play])
    play -->|Last ball lost,<br>lives left| ready
    play -->|Every brick broken| clear([Level cleared])
    clear -->|Next level| ready
    play -->|Last life lost| over([Game over])
    over -->|Play again| ready
    over --> menu
```

## How to play

Drag anywhere to move the paddle. Tap to launch the ball. Where the ball lands on the paddle sets its angle: the
middle sends it straight up, the ends send it off at up to 60°. You start with three lives.

## Build it

You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
xcodegen generate
open Emberkiln.xcodeproj
```

Pick a simulator and run. For a real device, put your team in `Config/Local.xcconfig` (it isn't in git), and change
the bundle ID `tools.prathamesh.emberkiln` in `project.yml` to one of your own:

```
DEVELOPMENT_TEAM = ABCDE12345
```

Run the tests:

```sh
xcodebuild -project Emberkiln.xcodeproj -scheme Emberkiln -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

## How it's made

SwiftUI for the screens, SpriteKit for the field, and nothing else: no packages, no image files, no audio files.

| Where | What |
|---|---|
| `Emberkiln/Game/GameScene.swift` | The field. It moves each ball in steps of at most half its radius, so it hits everything in its path at any speed. |
| `Emberkiln/Game/LevelGenerator.swift` | Makes a level from its number with a seeded generator. Steel bricks never touch, so no brick can be walled in. |
| `Emberkiln/Game/Art.swift` | Draws every brick, ball and background in code, and holds the colours. |
| `Emberkiln/Game/Sound.swift` | Makes every sound in code when the app starts. |
| `Emberkiln/Store/GameState.swift` | The score, lives and level the screens show, and the high scores list. |
| `Emberkiln/UI/RootView.swift` | Menu, score bar, pause, game over, high scores and help. |
| `scripts/make-icon.swift` | Draws the app icon. |

| `scripts/make-readme-art.sh` | Draws the banner and the picture strips on this page from `scripts/readme-art/art.html`. |

### Colours

<p align="center">
  <img src="docs/palette.png" alt="The eight brick colours, the three ember colours and the two night colours, with their hex codes." width="100%">
</p>

The top row is the eight brick colours, one per row of bricks. Below them are the ember colours of the ball and
the title, and the two ends of the night sky behind the field. They all live in `Palette` in `Art.swift`.

Releases to TestFlight are described in [RELEASE.md](RELEASE.md).

The website at [emberkiln.prathamesh.dev](https://emberkiln.prathamesh.dev) is the `site/` folder. `scripts/publish-site.sh`
pushes it to the `gh-pages` branch, which GitHub Pages serves.

## License

The code is under the [Apache License 2.0](LICENSE). The name "Emberkiln" and the app icon are not: if you publish
your own build, give it another name and icon. See [NOTICE](NOTICE).
