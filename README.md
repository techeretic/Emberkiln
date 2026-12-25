# Emberkiln

A paddle-and-ball brick breaker for iPhone and iPad. Keep the ember in play, break every brick, and see how far you get:
**there is no last level**.

<p>
  <img src="docs/menu.png" width="240" alt="The Emberkiln menu">
  <img src="docs/play.png" width="240" alt="Level 1 with the ball in play">
  <img src="docs/over.png" width="240" alt="Game over with a new best score">
</p>

It grew out of [Bricks on prathamesh.tools](https://prathamesh.tools/tools/bricks/), and keeps what makes that one
feel right: the paddle sets the angle, and the ball never slips through a brick.

## The game

- **Unlimited levels.** Every level is made from its number, so level 57 is the same level 57 on every iPhone.
  Twelve shapes, more rows, tougher bricks and a faster ball as you climb.
- **Bricks.** Plain ones break in one hit. An outline means two hits, a filled centre means three. Steel can't be
  broken. Glowing bricks blow up their neighbours.
- **Power-ups.** Catch them with the paddle:

  | | What it does |
  |---|---|
  | Wide paddle | A wider paddle for 12 seconds |
  | Two more balls | Splits one ball into three |
  | Slow ball | A slower ball for 10 seconds |
  | Fireball | Burns straight through bricks for 8 seconds |
  | Extra life | One more life, up to five |

- **Multiplier.** Break bricks without touching the paddle and each one is worth more, up to ×8.
- **High scores.** Your ten best games, kept on the device.
- **Sound and haptics**, each with its own switch. Sound obeys the silent switch and plays over your music.
- **iPhone and iPad.** On an iPad the field is a column in the middle of the screen, upright or sideways.
- **Private.** No network, no accounts, no tracking. Nothing leaves the device.

## How to play

Drag anywhere to move the paddle. Tap to launch the ball. Where the ball lands on the paddle sets its angle: the
middle sends it straight up, the ends send it off at up to 60°. You start with three lives.

## Build it

You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
xcodegen generate
open Emberkiln.xcodeproj
```

Pick a simulator and run. For a real iPhone, put your team in `Config/Local.xcconfig` (it isn't in git):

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

Releases to TestFlight are described in [RELEASE.md](RELEASE.md).
