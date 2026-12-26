import SpriteKit
import UIKit

/// The playing field. It moves the balls itself, in small steps, so a ball can never slip through a brick.
final class GameScene: SKScene {
    let game: GameState
    let scores: ScoreStore

    /// The screen's safe area, set by the SwiftUI side.
    var insets = UIEdgeInsets.zero {
        didSet { if insets != oldValue { relayout() } }
    }

    // MARK: Pieces

    private final class Brick {
        let col: Int
        let row: Int
        let kind: BrickKind
        let colorIndex: Int
        let worth: Int
        var hp: Int
        var alive = true
        var rect = CGRect.zero
        let node = SKSpriteNode()

        init(_ spec: BrickSpec) {
            col = spec.col
            row = spec.row
            kind = spec.kind
            colorIndex = spec.colorIndex
            if case .normal(let hp) = spec.kind {
                self.hp = hp
                worth = hp
            } else {
                hp = 1
                worth = 2
            }
        }
    }

    private final class Ball {
        var pos: CGPoint
        var dir = CGVector(dx: 0, dy: 1)
        var stuck = true
        var trail = 0.0
        let node = SKSpriteNode()

        init(pos: CGPoint) { self.pos = pos }
    }

    private final class Drop {
        let kind: PowerKind
        var pos: CGPoint
        let node = SKSpriteNode()

        init(kind: PowerKind, pos: CGPoint) {
            self.kind = kind
            self.pos = pos
        }
    }

    private struct Metrics {
        var width: CGFloat = 0
        var height: CGFloat = 0
        var top: CGFloat = 0
        var side: CGFloat = 6
        var gap: CGFloat = 3
        var brickW: CGFloat = 0
        var brickH: CGFloat = 0
        var paddleY: CGFloat = 0
        var paddleH: CGFloat = 0
        var ballR: CGFloat = 0
    }

    private let world = SKNode()
    private let brickLayer = SKNode()
    private let effectLayer = SKNode()
    private let backdrop = SKSpriteNode()
    private let ceiling = SKSpriteNode(color: Palette.ember.withAlphaComponent(0.55), size: .zero)
    private let paddle = SKSpriteNode()
    private let floor = SKSpriteNode(color: Palette.ember.withAlphaComponent(0.35), size: .zero)
    private let walls = [SKSpriteNode(color: Palette.ember.withAlphaComponent(0.35), size: .zero),
                         SKSpriteNode(color: Palette.ember.withAlphaComponent(0.35), size: .zero)]

    /// Where the field sits on the screen. It can be narrower than the screen, and a wide field on an upright
    /// iPad is shorter too.
    private var origin = CGPoint.zero
    private var wasLandscape: Bool?
    private var m = Metrics()
    private var bricks: [Brick] = []
    private var grid: [Int: Brick] = [:]
    private var balls: [Ball] = []
    private var drops: [Drop] = []
    private var textures: [String: SKTexture] = [:]

    private var paddleX: CGFloat = 0
    private var paddleW: CGFloat = 0
    private var paddleDrawnW: CGFloat = 0
    private var lastTime: TimeInterval = 0
    private var wide = 0.0
    private var slow = 0.0
    private var fire = 0.0
    private var levelTime = 0.0
    private var sinceBrick = 0.0
    private var touchTravel: CGFloat = 0
    private var fireShown = false

    private static let wideSeconds = 12.0
    private static let slowSeconds = 10.0
    private static let fireSeconds = 8.0
    private static let maxBalls = 12
    private static let maxAngle = CGFloat.pi / 3

    init(game: GameState, scores: ScoreStore) {
        self.game = game
        self.scores = scores
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        backgroundColor = Palette.nightBottom
        backdrop.zPosition = -10
        backdrop.anchorPoint = .zero
        addChild(backdrop)
        addChild(world)
        ceiling.zPosition = 1
        world.addChild(ceiling)
        for wall in walls + [floor] {
            wall.zPosition = 1
            world.addChild(wall)
        }
        world.addChild(brickLayer)
        effectLayer.zPosition = 5
        world.addChild(effectLayer)
        paddle.zPosition = 3
        world.addChild(paddle)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        Sound.shared.prepare()
        relayout()
        if bricks.isEmpty { showMenu() }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        relayout()
        guard size.width > 10, size.height > 10 else { return }
        let landscape = size.width > size.height
        let turned = wasLandscape != nil && wasLandscape != landscape
        wasLandscape = landscape
        if game.phase == .menu {
            // Nothing is at stake behind the menu, so the field just follows the screen.
            if !bricks.isEmpty, fieldForScreen != game.field { showMenu() }
        } else if turned, canSwitchField {
            // Mid-game the bricks stay as they are. The pause screen offers the other field.
            pause()
        }
    }

    // MARK: The field's shape

    /// Only an iPad has room for the wide field.
    var canSwitchField: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The field a new game gets: wide on an iPad held sideways, tall everywhere else.
    private var fieldForScreen: Field {
        canSwitchField && size.width > size.height * 1.15 ? .wide : .tall
    }

    /// Starts the level in play again on the other field. The points made on this level are taken back, so
    /// switching can't be used to break the same bricks twice.
    func switchField() {
        guard game.phase == .paused, canSwitchField else { return }
        removeAction(forKey: "next")
        game.field = game.field == .wide ? .tall : .wide
        game.score = game.levelStartScore
        clearField()
        relayout()
        load(level: game.level)
        paddleX = m.width / 2
        drawPaddle()
        serve()
        lastTime = 0
        game.phase = .ready
    }

    /// Where a field of this shape sits in a screen of this size. Its top edge is always the screen's.
    static func fieldFrame(in size: CGSize, insets: UIEdgeInsets, field: Field) -> CGRect {
        switch field {
        case .tall:
            // Never wider than a tall phone screen would make it, so bricks keep their shape on an iPad.
            let width = min(size.width, (size.height * 0.56).rounded())
            return CGRect(x: ((size.width - width) / 2).rounded(), y: 0, width: width, height: size.height)
        case .wide:
            // The whole screen of an iPad held sideways. Upright, it keeps its shape and takes the top of the screen.
            let width = min(size.width, (size.height * 1.6).rounded())
            let height = min(size.height, (width / 1.3).rounded() + insets.top + 58)
            return CGRect(x: ((size.width - width) / 2).rounded(), y: size.height - height, width: width, height: height)
        }
    }

    // MARK: Layout

    private func relayout() {
        guard size.width > 10, size.height > 10 else { return }
        let old = m
        let wideField = game.field == .wide
        let frame = GameScene.fieldFrame(in: size, insets: insets, field: game.field)
        m.width = frame.width
        m.height = frame.height
        origin = frame.origin
        world.removeAction(forKey: "shake")
        world.position = origin
        m.top = m.height - insets.top - 58
        let cols = CGFloat(game.field.cols)
        m.brickW = (m.width - 2 * m.side - m.gap * (cols - 1)) / cols
        m.brickH = (m.brickW * (wideField ? 0.42 : 0.5)).rounded()
        // A field that stops short of the bottom of the screen is clear of the home indicator already.
        m.paddleY = (origin.y > 1 ? 0 : insets.bottom) + max(wideField ? 60 : 72, m.height * 0.11)
        // The ball and paddle are sized for nine bricks across, however many there are.
        let unit = m.width * 9 / cols
        m.paddleH = max(12, unit * 0.034)
        m.ballR = max(6, unit * 0.019)

        textures.removeAll()
        backdrop.texture = Art.background(size: size)
        backdrop.size = size
        ceiling.size = CGSize(width: m.width, height: 1.5)
        ceiling.position = CGPoint(x: m.width / 2, y: m.top)
        for (index, wall) in walls.enumerated() {
            wall.isHidden = origin.x < 1
            wall.size = CGSize(width: 1.5, height: m.top)
            wall.position = CGPoint(x: index == 0 ? 0 : m.width, y: m.top / 2)
        }

        floor.isHidden = origin.y < 1
        floor.size = CGSize(width: m.width, height: 1.5)
        floor.position = CGPoint(x: m.width / 2, y: 0)

        for brick in bricks { place(brick) }
        let sx = old.width > 0 ? m.width / old.width : 1
        let sy = old.height > 0 ? m.height / old.height : 1
        paddleX = old.width > 0 ? paddleX * sx : m.width / 2
        paddleW = targetPaddleWidth
        paddleDrawnW = 0
        for ball in balls {
            ball.pos = CGPoint(x: ball.pos.x * sx, y: ball.pos.y * sy)
            dress(ball)
        }
        for drop in drops {
            drop.pos = CGPoint(x: drop.pos.x * sx, y: drop.pos.y * sy)
            dress(drop)
        }
        drawPaddle()
    }

    /// The wide field's paddle covers less of it, which is what makes that field harder.
    private var targetPaddleWidth: CGFloat {
        game.field == .wide ? m.width * (wide > 0 ? 0.25 : 0.16) : m.width * (wide > 0 ? 0.36 : 0.23)
    }

    private func place(_ brick: Brick) {
        let x = m.side + m.brickW / 2 + CGFloat(brick.col) * (m.brickW + m.gap)
        let y = m.top - m.brickH * 2 - m.brickH / 2 - CGFloat(brick.row) * (m.brickH + m.gap)
        brick.rect = CGRect(x: x - m.brickW / 2, y: y - m.brickH / 2, width: m.brickW, height: m.brickH)
        brick.node.position = CGPoint(x: x, y: y)
        // A brick that is still popping in is scaled down, and a size set now would be blown up with it.
        let scale = brick.node.xScale
        brick.node.setScale(1)
        brick.node.size = brick.rect.size
        brick.node.setScale(scale)
        brick.node.texture = texture(for: brick)
    }

    private func texture(for brick: Brick) -> SKTexture {
        let size = CGSize(width: m.brickW, height: m.brickH)
        switch brick.kind {
        case .steel: return cached("steel") { Art.steel(size: size) }
        case .bomb: return cached("bomb") { Art.bomb(size: size) }
        case .normal:
            return cached("brick-\(brick.colorIndex)-\(brick.hp)") {
                Art.brick(color: Palette.bricks[brick.colorIndex % Palette.bricks.count], hp: brick.hp, size: size)
            }
        }
    }

    private func cached(_ key: String, _ make: () -> SKTexture) -> SKTexture {
        if let found = textures[key] { return found }
        let made = make()
        textures[key] = made
        return made
    }

    private func dress(_ ball: Ball) {
        let burning = fire > 0
        ball.node.texture = cached(burning ? "ball-fire" : "ball") { Art.ball(radius: m.ballR, fire: burning) }
        ball.node.size = CGSize(width: m.ballR * 6, height: m.ballR * 6)
        ball.node.position = ball.pos
    }

    private func dress(_ drop: Drop) {
        let size = CGSize(width: m.brickW * 0.95, height: m.brickH * 1.05)
        drop.node.texture = cached("drop-\(drop.kind.rawValue)") { Art.capsule(drop.kind, size: size) }
        drop.node.size = size
        drop.node.position = drop.pos
    }

    private func drawPaddle() {
        if abs(paddleDrawnW - paddleW) > 0.5 {
            paddleDrawnW = paddleW
            let size = CGSize(width: paddleW, height: m.paddleH)
            paddle.texture = Art.paddle(size: size)
            paddle.size = size
        }
        paddleX = min(max(paddleX, paddleW / 2), m.width - paddleW / 2)
        paddle.position = CGPoint(x: paddleX, y: m.paddleY)
    }

    // MARK: Starting and stopping

    /// Behind the menu: a level to look at, with nothing moving.
    func showMenu() {
        removeAction(forKey: "next")
        game.field = fieldForScreen
        relayout()
        clearField()
        load(level: Int.random(in: 1...40))
        brickLayer.alpha = 0.5
        paddle.isHidden = true
        game.phase = .menu
    }

    func startGame() {
        removeAction(forKey: "next")
        game.reset()
        game.field = fieldForScreen
        relayout()
        clearField()
        #if DEBUG
        // For store screenshots: `-demoLevel 7` starts on that level.
        let demoLevel = UserDefaults.standard.integer(forKey: "demoLevel")
        if demoLevel > 1 { game.level = demoLevel }
        #endif
        load(level: game.level)
        brickLayer.alpha = 1
        paddle.isHidden = false
        paddleX = m.width / 2
        serve()
        game.phase = .ready
    }

    func pause() {
        if game.phase == .playing || game.phase == .ready {
            resumePhase = game.phase
            game.phase = .paused
        }
    }

    func resume() {
        guard game.phase == .paused else { return }
        lastTime = 0
        game.phase = resumePhase
    }

    /// Leaves the game from the pause screen. The score still counts.
    func quit() {
        if game.phase == .paused { scores.submit(score: game.score, level: game.level, wide: game.field == .wide) }
        showMenu()
    }

    private var resumePhase = GameState.Phase.ready

    private func clearField() {
        for ball in balls { ball.node.removeFromParent() }
        for drop in drops { drop.node.removeFromParent() }
        balls = []
        drops = []
        effectLayer.removeAllChildren()
        wide = 0
        slow = 0
        fire = 0
        fireShown = false
        game.activeEffects = []
        game.combo = 0
        paddleW = targetPaddleWidth
    }

    private func load(level number: Int) {
        for brick in bricks { brick.node.removeFromParent() }
        bricks = []
        grid = [:]
        let level = LevelGenerator.make(number, field: game.field)
        for spec in level.bricks {
            let brick = Brick(spec)
            bricks.append(brick)
            grid[LevelGenerator.key(spec.col, spec.row)] = brick
            place(brick)
            brick.node.setScale(0.01)
            brick.node.run(.sequence([.wait(forDuration: 0.025 * Double(spec.row) + 0.012 * Double(spec.col)),
                                      .scale(to: 1, duration: 0.16)]))
            brickLayer.addChild(brick.node)
        }
        levelTime = 0
        sinceBrick = 0
    }

    /// Puts one ball on the paddle, waiting for a tap.
    private func serve() {
        let ball = Ball(pos: CGPoint(x: paddleX, y: m.paddleY + m.paddleH / 2 + m.ballR))
        ball.node.zPosition = 4
        dress(ball)
        world.addChild(ball.node)
        balls.append(ball)
    }

    private func launch() {
        for ball in balls where ball.stuck {
            let angle = CGFloat.random(in: -0.22...0.22)
            ball.dir = CGVector(dx: sin(angle), dy: cos(angle))
            ball.stuck = false
        }
        sinceBrick = 0
        game.phase = .playing
        Sound.shared.play(.launch)
        Haptics.tap()
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchTravel = 0
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, game.phase == .playing || game.phase == .ready else { return }
        let dx = touch.location(in: self).x - touch.previousLocation(in: self).x
        touchTravel += abs(dx)
        paddleX += dx * 1.25
        drawPaddle()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if game.phase == .ready, touchTravel < 14 { launch() }
    }

    // MARK: The loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 1.0 / 60 : min(currentTime - lastTime, 1.0 / 30)
        lastTime = currentTime
        guard game.phase == .playing || game.phase == .ready else { return }

        // The paddle grows and shrinks smoothly.
        let target = targetPaddleWidth
        if abs(paddleW - target) > 0.5 {
            paddleW += (target - paddleW) * min(1, CGFloat(dt) * 12)
            drawPaddle()
        }
        for ball in balls where ball.stuck {
            ball.pos = CGPoint(x: paddleX, y: m.paddleY + m.paddleH / 2 + m.ballR)
            ball.node.position = ball.pos
        }
        guard game.phase == .playing else { return }

        #if DEBUG
        // For store screenshots: `-demo YES` makes the paddle follow the lowest ball.
        if UserDefaults.standard.bool(forKey: "demo"), let low = balls.min(by: { $0.pos.y < $1.pos.y }) {
            paddleX = low.pos.x + CGFloat(sin(currentTime * 1.7)) * paddleW * 0.32
            drawPaddle()
        }
        #endif
        levelTime += dt
        sinceBrick += dt
        tickEffects(dt)
        moveDrops(dt)
        moveBalls(dt)

        // A ball caught between steel bricks gets a nudge, so no game can hang.
        if sinceBrick > 12 {
            sinceBrick = 0
            for ball in balls { turn(ball, by: CGFloat.random(in: 0.2...0.45) * (Bool.random() ? 1 : -1)) }
        }
    }

    private var ballSpeed: CGFloat {
        let base = m.height * (0.56 + 0.018 * CGFloat(min(game.level - 1, 22)))
        let ramp = 1 + 0.18 * CGFloat(min(levelTime / 90, 1))
        return base * ramp * (slow > 0 ? 0.62 : 1)
    }

    private func tickEffects(_ dt: Double) {
        wide = max(0, wide - dt)
        slow = max(0, slow - dt)
        fire = max(0, fire - dt)
        var active = Set<PowerKind>()
        if wide > 0 { active.insert(.wide) }
        if slow > 0 { active.insert(.slow) }
        if fire > 0 { active.insert(.fire) }
        if active != game.activeEffects { game.activeEffects = active }
        if fireShown != (fire > 0) {
            fireShown = fire > 0
            for ball in balls { dress(ball) }
        }
    }

    private func moveDrops(_ dt: Double) {
        let fall = m.height * 0.27 * CGFloat(dt)
        let catcher = CGRect(x: paddleX - paddleW / 2, y: m.paddleY - m.paddleH / 2, width: paddleW, height: m.paddleH)
        for drop in drops {
            drop.pos.y -= fall
            drop.node.position = drop.pos
            let box = CGRect(x: drop.pos.x - drop.node.size.width / 2, y: drop.pos.y - drop.node.size.height / 2,
                             width: drop.node.size.width, height: drop.node.size.height)
            if box.intersects(catcher) {
                apply(drop.kind)
                drop.node.removeFromParent()
                drop.pos.y = -1000
            } else if drop.pos.y < -30 {
                drop.node.removeFromParent()
                drop.pos.y = -1000
            }
        }
        drops.removeAll { $0.pos.y <= -1000 }
    }

    private func apply(_ kind: PowerKind) {
        Sound.shared.play(.power)
        Haptics.knock()
        game.score += 25
        switch kind {
        case .wide: wide = GameScene.wideSeconds
        case .slow: slow = GameScene.slowSeconds
        case .fire: fire = GameScene.fireSeconds
        case .life: game.lives = min(game.lives + 1, GameState.maxLives)
        case .multi:
            guard let source = balls.first(where: { !$0.stuck }) else { return }
            for angle in [-0.42, 0.42] where balls.count < GameScene.maxBalls {
                let ball = Ball(pos: source.pos)
                ball.stuck = false
                ball.dir = source.dir
                ball.node.zPosition = 4
                turn(ball, by: angle)
                dress(ball)
                world.addChild(ball.node)
                balls.append(ball)
            }
        }
        flash(Palette.power(kind))
    }

    private func moveBalls(_ dt: Double) {
        let distance = ballSpeed * CGFloat(dt)
        let steps = max(1, Int((distance / (m.ballR * 0.5)).rounded(.up)))
        let stride = distance / CGFloat(steps)
        var lost = false

        for ball in balls where !ball.stuck {
            for _ in 0..<steps {
                ball.pos.x += ball.dir.dx * stride
                ball.pos.y += ball.dir.dy * stride
                if !collide(ball) {
                    lost = true
                    break
                }
                if game.phase != .playing { return }
            }
            ball.node.position = ball.pos
            ball.trail += dt
            if ball.trail > 1.0 / 60 {
                ball.trail = 0
                leaveTrail(ball)
            }
        }

        if lost {
            for ball in balls where ball.pos.y < -m.ballR { ball.node.removeFromParent() }
            balls.removeAll { $0.pos.y < -m.ballR }
            if balls.isEmpty { loseLife() }
        }
    }

    /// One small step of one ball. Returns false when the ball has fallen off the bottom.
    private func collide(_ ball: Ball) -> Bool {
        let r = m.ballR
        if ball.pos.x < r {
            ball.pos.x = r
            ball.dir.dx = abs(ball.dir.dx)
            Sound.shared.play(.wall)
        } else if ball.pos.x > m.width - r {
            ball.pos.x = m.width - r
            ball.dir.dx = -abs(ball.dir.dx)
            Sound.shared.play(.wall)
        }
        if ball.pos.y > m.top - r {
            ball.pos.y = m.top - r
            ball.dir.dy = -abs(ball.dir.dy)
            Sound.shared.play(.wall)
        }
        if ball.pos.y < -r { return false }

        // The paddle: where the ball lands sets the angle. The middle sends it straight up.
        let paddleTop = m.paddleY + m.paddleH / 2
        if ball.dir.dy < 0, ball.pos.y - r <= paddleTop, ball.pos.y >= m.paddleY - m.paddleH / 2,
           abs(ball.pos.x - paddleX) <= paddleW / 2 + r {
            let offset = min(max((ball.pos.x - paddleX) / (paddleW / 2), -1), 1)
            let angle = offset * GameScene.maxAngle
            ball.dir = CGVector(dx: sin(angle), dy: cos(angle))
            ball.pos.y = paddleTop + r
            game.combo = 0
            Sound.shared.play(.paddle)
            Haptics.tap()
            return true
        }

        // The nearest brick this step, if any.
        var best: Brick?
        var bestGap = CGFloat.greatestFiniteMagnitude
        var bestPoint = CGPoint.zero
        for brick in bricks where brick.alive {
            let nx = min(max(ball.pos.x, brick.rect.minX), brick.rect.maxX)
            let ny = min(max(ball.pos.y, brick.rect.minY), brick.rect.maxY)
            let gap = (ball.pos.x - nx) * (ball.pos.x - nx) + (ball.pos.y - ny) * (ball.pos.y - ny)
            if gap < r * r, gap < bestGap {
                best = brick
                bestGap = gap
                bestPoint = CGPoint(x: nx, y: ny)
            }
        }
        guard let brick = best else { return true }

        // A fireball burns straight through anything but steel.
        if fire <= 0 || brick.kind == .steel { bounce(ball, off: brick, at: bestPoint, gap: bestGap) }
        damage(brick, lethal: fire > 0)
        bricks.removeAll { !$0.alive }
        if !bricks.contains(where: { $0.kind != .steel }) { levelCleared() }
        return true
    }

    private func bounce(_ ball: Ball, off brick: Brick, at point: CGPoint, gap: CGFloat) {
        let r = m.ballR
        var normal: CGVector
        if gap > 0.0001 {
            let length = sqrt(gap)
            normal = CGVector(dx: (ball.pos.x - point.x) / length, dy: (ball.pos.y - point.y) / length)
            ball.pos = CGPoint(x: point.x + normal.dx * r, y: point.y + normal.dy * r)
        } else {
            // The centre is inside the brick: leave by the nearest side.
            let left = ball.pos.x - brick.rect.minX, right = brick.rect.maxX - ball.pos.x
            let down = ball.pos.y - brick.rect.minY, up = brick.rect.maxY - ball.pos.y
            let least = min(left, right, down, up)
            if least == left {
                normal = CGVector(dx: -1, dy: 0)
                ball.pos.x = brick.rect.minX - r
            } else if least == right {
                normal = CGVector(dx: 1, dy: 0)
                ball.pos.x = brick.rect.maxX + r
            } else if least == down {
                normal = CGVector(dx: 0, dy: -1)
                ball.pos.y = brick.rect.minY - r
            } else {
                normal = CGVector(dx: 0, dy: 1)
                ball.pos.y = brick.rect.maxY + r
            }
        }
        let dot = ball.dir.dx * normal.dx + ball.dir.dy * normal.dy
        if dot < 0 {
            ball.dir.dx -= 2 * dot * normal.dx
            ball.dir.dy -= 2 * dot * normal.dy
        }
        steady(ball)
    }

    /// Keeps the ball from going nearly flat, where it would take forever to come back down.
    private func steady(_ ball: Ball) {
        let least: CGFloat = 0.22
        if abs(ball.dir.dy) < least {
            ball.dir.dy = ball.dir.dy < 0 ? -least : least
            ball.dir.dx = (ball.dir.dx < 0 ? -1 : 1) * sqrt(1 - least * least)
        }
        let length = sqrt(ball.dir.dx * ball.dir.dx + ball.dir.dy * ball.dir.dy)
        if length > 0 {
            ball.dir.dx /= length
            ball.dir.dy /= length
        }
    }

    private func turn(_ ball: Ball, by angle: CGFloat) {
        let (s, c) = (sin(angle), cos(angle))
        ball.dir = CGVector(dx: ball.dir.dx * c - ball.dir.dy * s, dy: ball.dir.dx * s + ball.dir.dy * c)
        steady(ball)
    }

    // MARK: Bricks

    private func damage(_ brick: Brick, lethal: Bool) {
        guard brick.alive else { return }
        switch brick.kind {
        case .steel:
            Sound.shared.play(.steel)
            brick.node.run(.sequence([.fadeAlpha(to: 0.55, duration: 0.04), .fadeAlpha(to: 1, duration: 0.12)]))
        case .bomb:
            destroy(brick)
            explode(at: brick)
        case .normal:
            brick.hp -= lethal ? brick.hp : 1
            if brick.hp <= 0 {
                destroy(brick)
            } else {
                brick.node.texture = texture(for: brick)
                brick.node.run(.sequence([.scale(to: 0.9, duration: 0.04), .scale(to: 1, duration: 0.08)]))
                Sound.shared.play(.brick(game.combo))
                Haptics.tap()
            }
        }
    }

    private func destroy(_ brick: Brick) {
        brick.alive = false
        grid[LevelGenerator.key(brick.col, brick.row)] = nil
        sinceBrick = 0
        game.score += 10 * brick.worth * game.multiplier
        game.combo += 1
        Sound.shared.play(.brick(game.combo))
        Haptics.tap()

        let color = brick.kind == .bomb ? Palette.ember : Palette.bricks[brick.colorIndex % Palette.bricks.count]
        burst(at: brick.node.position, color: color, count: 7)
        brick.node.removeAllActions()
        brick.node.run(.sequence([.group([.scale(to: 1.25, duration: 0.1), .fadeOut(withDuration: 0.1)]), .removeFromParent()]))

        if drops.count < 3, Double.random(in: 0..<1) < 0.14 {
            let total = PowerKind.allCases.reduce(0) { $0 + $1.weight }
            var pick = Int.random(in: 0..<total)
            var kind = PowerKind.wide
            for candidate in PowerKind.allCases {
                if pick < candidate.weight {
                    kind = candidate
                    break
                }
                pick -= candidate.weight
            }
            if kind == .life, game.lives >= GameState.maxLives { kind = .multi }
            let drop = Drop(kind: kind, pos: brick.node.position)
            drop.node.zPosition = 2
            dress(drop)
            world.addChild(drop.node)
            drops.append(drop)
        }
    }

    private func explode(at brick: Brick) {
        Sound.shared.play(.bomb)
        Haptics.thud()
        shake()
        let ring = SKShapeNode(circleOfRadius: m.brickH)
        ring.position = brick.node.position
        ring.strokeColor = Palette.emberHot
        ring.lineWidth = 3
        ring.fillColor = Palette.ember.withAlphaComponent(0.25)
        effectLayer.addChild(ring)
        ring.run(.sequence([.group([.scale(to: 3.4, duration: 0.28), .fadeOut(withDuration: 0.28)]), .removeFromParent()]))
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                guard brick.col + dc >= 0, brick.col + dc < game.field.cols, brick.row + dr >= 0,
                      let other = grid[LevelGenerator.key(brick.col + dc, brick.row + dr)], other.kind != .steel else { continue }
                damage(other, lethal: true)
            }
        }
    }

    // MARK: Winning and losing

    private func levelCleared() {
        guard game.phase == .playing else { return }
        game.phase = .levelCleared
        let bonus = 100 * game.level
        game.lastBonus = bonus
        game.score += bonus
        Sound.shared.play(.clear)
        Haptics.success()
        for ball in balls {
            burst(at: ball.pos, color: Palette.emberHot, count: 10)
            ball.node.removeFromParent()
        }
        balls = []
        for drop in drops { drop.node.removeFromParent() }
        drops = []
        run(.sequence([.wait(forDuration: 1.7), .run { [weak self] in self?.nextLevel() }]), withKey: "next")
    }

    private func nextLevel() {
        guard game.phase == .levelCleared else { return }
        game.level += 1
        game.levelStartScore = game.score
        clearField()
        load(level: game.level)
        serve()
        game.phase = .ready
    }

    private func loseLife() {
        game.lives -= 1
        shake()
        Haptics.failure()
        for drop in drops { drop.node.removeFromParent() }
        drops = []
        wide = 0
        slow = 0
        fire = 0
        fireShown = false
        game.activeEffects = []
        game.combo = 0
        if game.lives <= 0 {
            Sound.shared.play(.over)
            game.lastRank = scores.submit(score: game.score, level: game.level, wide: game.field == .wide)
            game.phase = .gameOver
        } else {
            Sound.shared.play(.lose)
            serve()
            game.phase = .ready
        }
    }

    // MARK: Effects

    private func burst(at point: CGPoint, color: UIColor, count: Int) {
        for _ in 0..<count {
            let side = CGFloat.random(in: 3...6)
            let bit = SKSpriteNode(color: color, size: CGSize(width: side, height: side))
            bit.position = point
            bit.zRotation = .random(in: 0...(.pi))
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let reach = CGFloat.random(in: 18...52)
            let fly = SKAction.move(by: CGVector(dx: cos(angle) * reach, dy: sin(angle) * reach - 26), duration: 0.42)
            fly.timingMode = .easeOut
            bit.run(.sequence([.group([fly, .fadeOut(withDuration: 0.42), .rotate(byAngle: 3, duration: 0.42)]),
                               .removeFromParent()]))
            effectLayer.addChild(bit)
        }
    }

    private func leaveTrail(_ ball: Ball) {
        let dot = SKSpriteNode(texture: ball.node.texture, size: ball.node.size)
        dot.position = ball.pos
        dot.alpha = 0.3
        dot.zPosition = -1
        dot.run(.sequence([.group([.fadeOut(withDuration: 0.22), .scale(to: 0.3, duration: 0.22)]), .removeFromParent()]))
        effectLayer.addChild(dot)
    }

    private func shake() {
        world.removeAction(forKey: "shake")
        world.position = origin
        let base = origin
        let moves: [SKAction] = (0..<5).map { index in
            let reach = CGFloat(5 - index) * 1.6
            return .move(to: CGPoint(x: base.x + .random(in: -reach...reach), y: base.y + .random(in: -reach...reach)),
                         duration: 0.03)
        }
        world.run(.sequence(moves + [.move(to: base, duration: 0.03)]), withKey: "shake")
    }

    private func flash(_ color: UIColor) {
        let glow = SKSpriteNode(color: color, size: CGSize(width: paddleW + 16, height: m.paddleH + 16))
        glow.position = paddle.position
        glow.alpha = 0.5
        glow.zPosition = 2
        glow.run(.sequence([.group([.fadeOut(withDuration: 0.3), .scale(to: 1.3, duration: 0.3)]), .removeFromParent()]))
        effectLayer.addChild(glow)
    }
}
