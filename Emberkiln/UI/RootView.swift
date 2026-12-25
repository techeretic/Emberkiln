import SpriteKit
import SwiftUI

struct RootView: View {
    @State private var game: GameState
    @State private var scores: ScoreStore
    @State private var scene: GameScene
    @State private var showScores = false
    @State private var showHelp = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let game = GameState()
        let scores = ScoreStore()
        _game = State(initialValue: game)
        _scores = State(initialValue: scores)
        _scene = State(initialValue: GameScene(game: game, scores: scores))
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                SpriteView(scene: scene, preferredFramesPerSecond: 120)
                    .ignoresSafeArea()

                switch game.phase {
                case .menu:
                    MenuView(best: scores.best, play: scene.startGame, showScores: { showScores = true },
                             showHelp: { showHelp = true })
                        .transition(.opacity)
                case .ready, .playing, .levelCleared:
                    HUDView(game: game, pause: scene.pause)
                        .frame(maxWidth: fieldWidth(proxy))
                    if game.phase == .ready {
                        Text("Tap to launch")
                            .font(.system(.headline, design: .rounded, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.top, proxy.size.height * 0.18)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                    if game.phase == .levelCleared {
                        LevelClearedView(level: game.level, bonus: game.lastBonus)
                            .allowsHitTesting(false)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                case .paused:
                    HUDView(game: game, pause: {})
                        .frame(maxWidth: fieldWidth(proxy))
                    PauseView(game: game, canSwitchField: scene.canSwitchField, resume: scene.resume,
                              switchField: scene.switchField, restart: scene.startGame, quit: scene.quit)
                        .transition(.opacity)
                case .gameOver:
                    GameOverView(game: game, best: scores.best, again: scene.startGame, menu: scene.showMenu)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.22), value: game.phase)
            .onAppear { scene.insets = insets(proxy) }
            .onChange(of: proxy.safeAreaInsets) { scene.insets = insets(proxy) }
        }
        .background(Color.night)
        .onChange(of: scenePhase) {
            if scenePhase != .active { scene.pause() }
        }
        .sheet(isPresented: $showScores) { ScoresView(scores: scores) }
        .sheet(isPresented: $showHelp) { HelpView() }
    }

    /// The score bar is as wide as the field, which can be narrower than the screen.
    private func fieldWidth(_ proxy: GeometryProxy) -> CGFloat {
        let safe = proxy.safeAreaInsets
        let full = CGSize(width: proxy.size.width + safe.leading + safe.trailing,
                          height: proxy.size.height + safe.top + safe.bottom)
        return GameScene.fieldFrame(in: full, insets: insets(proxy), field: game.field).width
    }

    private func insets(_ proxy: GeometryProxy) -> UIEdgeInsets {
        let safe = proxy.safeAreaInsets
        return UIEdgeInsets(top: safe.top, left: safe.leading, bottom: safe.bottom, right: safe.trailing)
    }
}

/// The big button used on every screen.
struct EmberButton: View {
    let title: String
    var symbol: String?
    var filled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.system(.title3, design: .rounded, weight: .bold))
            .foregroundStyle(filled ? Color(Palette.ink) : .white)
            .frame(maxWidth: 260)
            .padding(.vertical, 14)
            .background {
                if filled {
                    Capsule().fill(LinearGradient(colors: [.emberHot, .ember], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .ember.opacity(0.55), radius: 14, y: 4)
                } else {
                    Capsule().fill(.white.opacity(0.10))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct TitleMark: View {
    var body: some View {
        VStack(spacing: 2) {
            Text("EMBER")
                .font(.system(size: 58, weight: .black, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.emberHot, .ember, Color(Palette.flame)], startPoint: .top,
                                                endPoint: .bottom))
                .shadow(color: .ember.opacity(0.6), radius: 18)
            Text("KILN")
                .font(.system(size: 58, weight: .black, design: .rounded))
                .tracking(14)
                .foregroundStyle(.white)
                .padding(.leading, 14)
        }
        .accessibilityElement()
        .accessibilityLabel("Emberkiln")
    }
}

struct MenuView: View {
    let best: Int
    let play: () -> Void
    let showScores: () -> Void
    let showHelp: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            TitleMark()
            Text("Break every brick. There is no last level.")
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.bottom, 26)
            EmberButton(title: "Play", symbol: "play.fill", action: play)
            EmberButton(title: "High scores", symbol: "trophy.fill", filled: false, action: showScores)
            EmberButton(title: "How to play", symbol: "questionmark.circle.fill", filled: false, action: showHelp)
            if best > 0 {
                Text("Best \(best.formatted())")
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color.emberHot)
                    .padding(.top, 8)
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.night.opacity(0.45))
    }
}

struct HUDView: View {
    let game: GameState
    let pause: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center) {
                Button(action: pause) {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Pause")

                VStack(alignment: .leading, spacing: 0) {
                    Text("LEVEL \(game.level)")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .foregroundStyle(Color.emberHot)
                    HStack(spacing: 3) {
                        ForEach(0..<GameState.maxLives, id: \.self) { index in
                            Image(systemName: "heart.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(index < game.lives ? Color(Palette.bricks[0]) : .white.opacity(0.14))
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel("\(game.lives) lives")
                }
                .padding(.leading, 6)

                Spacer()

                if game.multiplier > 1 {
                    Text("×\(game.multiplier)")
                        .font(.system(.headline, design: .rounded, weight: .black))
                        .foregroundStyle(Color(Palette.ink))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.ember, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
                Text(game.score.formatted())
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(game.score)))
                    .animation(.snappy(duration: 0.2), value: game.score)
                    .accessibilityLabel("Score \(game.score)")
            }
            .frame(height: 44)

            HStack(spacing: 6) {
                ForEach(PowerKind.allCases.filter { game.activeEffects.contains($0) }, id: \.self) { kind in
                    Label(kind.title, systemImage: kind.symbol)
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(Color(Palette.ink))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.power(kind), in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: 20)
            .allowsHitTesting(false)

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .animation(.spring(duration: 0.25), value: game.activeEffects)
        .animation(.spring(duration: 0.25), value: game.multiplier)
    }
}

struct LevelClearedView: View {
    let level: Int
    let bonus: Int

    var body: some View {
        VStack(spacing: 6) {
            Text("LEVEL \(level) CLEAR")
                .font(.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.emberHot, .ember], startPoint: .top, endPoint: .bottom))
                .shadow(color: .ember.opacity(0.7), radius: 16)
            Text("+\(bonus.formatted()) bonus")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
        }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 14) { content }
            .padding(26)
            .frame(maxWidth: 320)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.14)))
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.night.opacity(0.6))
    }
}

struct PauseView: View {
    let game: GameState
    let canSwitchField: Bool
    let resume: () -> Void
    let switchField: () -> Void
    let restart: () -> Void
    let quit: () -> Void
    @AppStorage(Settings.soundKey) private var sound = true
    @AppStorage(Settings.hapticsKey) private var haptics = true

    var body: some View {
        Card {
            Text("Paused")
                .font(.system(.largeTitle, design: .rounded, weight: .black))
                .foregroundStyle(.white)
            EmberButton(title: "Resume", symbol: "play.fill", action: resume)
            if canSwitchField {
                let wide = game.field == .wide
                EmberButton(title: wide ? "Play on the tall field" : "Play on the wide field",
                            symbol: wide ? "rectangle.portrait.fill" : "rectangle.fill", filled: false, action: switchField)
                Text("Starts level \(game.level) again\(game.score > game.levelStartScore ? ", and takes back this level's points" : "").")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 4)
            }
            EmberButton(title: "Start over", symbol: "arrow.counterclockwise", filled: false, action: restart)
            EmberButton(title: "Main menu", symbol: "house.fill", filled: false, action: quit)
            VStack(spacing: 8) {
                Toggle("Sound", isOn: $sound)
                Toggle("Haptics", isOn: $haptics)
            }
            .font(.system(.body, design: .rounded, weight: .semibold))
            .tint(.ember)
            .padding(.top, 6)
        }
    }
}

struct GameOverView: View {
    let game: GameState
    let best: Int
    let again: () -> Void
    let menu: () -> Void

    var body: some View {
        Card {
            Text("Game over")
                .font(.system(.largeTitle, design: .rounded, weight: .black))
                .foregroundStyle(.white)
            if game.lastRank == 1 {
                Label("New best score", systemImage: "crown.fill")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(Color(Palette.ink))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(LinearGradient(colors: [.emberHot, .ember], startPoint: .top, endPoint: .bottom),
                                in: Capsule())
            } else if let rank = game.lastRank {
                Text("Number \(rank) on your list")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.emberHot)
            }
            Text(game.score.formatted())
                .font(.system(size: 56, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
            Text("Reached level \(game.level) · Best \(best.formatted())")
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.bottom, 6)
            EmberButton(title: "Play again", symbol: "arrow.counterclockwise", action: again)
            EmberButton(title: "Main menu", symbol: "house.fill", filled: false, action: menu)
        }
    }
}

struct ScoresView: View {
    let scores: ScoreStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Group {
                if scores.entries.isEmpty {
                    ContentUnavailableView("No scores yet", systemImage: "trophy",
                                           description: Text("Finish a game and it shows up here."))
                } else {
                    List {
                        ForEach(Array(scores.entries.enumerated()), id: \.element.id) { index, entry in
                            HStack(spacing: 14) {
                                Text("\(index + 1)")
                                    .font(.system(.headline, design: .rounded, weight: .heavy))
                                    .foregroundStyle(index == 0 ? Color(Palette.ink) : .white)
                                    .frame(width: 32, height: 32)
                                    .background(index == 0 ? Color.ember : .white.opacity(0.1), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.score.formatted())
                                        .font(.system(.title3, design: .rounded, weight: .bold))
                                        .monospacedDigit()
                                    Text("\(entry.wide == true ? "Wide field · " : "")Level \(entry.level) · \(entry.date.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.system(.footnote, design: .rounded))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .navigationTitle("High scores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if !scores.entries.isEmpty {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Clear", role: .destructive) { confirmClear = true }
                    }
                }
            }
            .confirmationDialog("Remove all high scores?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Remove all", role: .destructive) { scores.clear() }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(.ember)
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Settings.soundKey) private var sound = true
    @AppStorage(Settings.hapticsKey) private var haptics = true

    var body: some View {
        NavigationStack {
            List {
                Section("The game") {
                    row("hand.draw.fill", .ember, "Drag anywhere to move the paddle. Tap to launch the ball.")
                    row("angle", .ember, "Where the ball lands on the paddle sets its angle. The middle sends it straight up, the ends send it wide.")
                    row("square.stack.3d.up.fill", .ember, "Bricks with a white outline take two hits. Filled ones take three. Steel can't be broken.")
                    row("burst.fill", .ember, "Glowing bricks blow up their neighbours.")
                    row("multiply", .ember, "Break bricks without touching the paddle to raise your multiplier, up to ×8.")
                }
                if UIDevice.current.userInterfaceIdiom == .pad {
                    Section("On iPad") {
                        row("rectangle.fill", .ember, "Start a game with the iPad sideways for the wide field: fifteen bricks across and a paddle that covers less of it.")
                        row("rectangle.portrait.fill", .ember, "Turn the iPad mid-game and the bricks stay as they are. Pause to play the level again on the other field.")
                    }
                }
                Section("Power-ups") {
                    ForEach(PowerKind.allCases, id: \.self) { kind in
                        row(kind.symbol, .power(kind), text(for: kind))
                    }
                }
                Section("Settings") {
                    Toggle("Sound", isOn: $sound)
                    Toggle("Haptics", isOn: $haptics)
                }
                Section {
                    Text("Emberkiln works offline and collects nothing. Your scores stay on this device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("How to play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(.ember)
    }

    private func text(for kind: PowerKind) -> String {
        switch kind {
        case .wide: "Wide paddle for 12 seconds."
        case .multi: "Two more balls."
        case .slow: "Slow ball for 10 seconds."
        case .fire: "Fireball for 8 seconds: it burns straight through bricks."
        case .life: "One more life, up to five."
        }
    }

    private func row(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(Palette.ink))
                .frame(width: 30, height: 30)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(text).font(.system(.subheadline, design: .rounded))
        }
        .padding(.vertical, 2)
    }
}
