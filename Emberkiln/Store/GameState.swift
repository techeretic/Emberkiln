import Foundation
import Observation

enum PowerKind: String, CaseIterable, Hashable {
    case wide, multi, slow, fire, life

    var symbol: String {
        switch self {
        case .wide: "arrow.left.and.right"
        case .multi: "circle.hexagongrid.fill"
        case .slow: "tortoise.fill"
        case .fire: "flame.fill"
        case .life: "heart.fill"
        }
    }

    var title: String {
        switch self {
        case .wide: "Wide paddle"
        case .multi: "Two more balls"
        case .slow: "Slow ball"
        case .fire: "Fireball"
        case .life: "Extra life"
        }
    }

    /// How often it drops, against the others.
    var weight: Int {
        switch self {
        case .wide: 30
        case .multi: 28
        case .slow: 22
        case .fire: 14
        case .life: 6
        }
    }
}

/// What the screens show. The scene writes it, SwiftUI reads it.
@Observable
final class GameState {
    enum Phase { case menu, ready, playing, paused, levelCleared, gameOver }

    static let startLives = 3
    static let maxLives = 5

    var phase = Phase.menu
    var score = 0
    var level = 1
    var lives = GameState.startLives
    var combo = 0
    var activeEffects = Set<PowerKind>()
    /// Set at game over: 1 is a new best score. Nil when the score didn't make the list.
    var lastRank: Int?
    var lastBonus = 0
    /// The shape of the field this game is played on. It only changes when the player asks.
    var field = Field.tall
    /// The score when the level in play began. Switching the field takes the player back to it.
    var levelStartScore = 0

    var multiplier: Int { min(1 + combo / 4, 8) }

    func reset() {
        score = 0
        level = 1
        lives = GameState.startLives
        combo = 0
        activeEffects = []
        lastRank = nil
        lastBonus = 0
        levelStartScore = 0
    }
}

struct ScoreEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    let score: Int
    let level: Int
    let date: Date
    /// True for a game on the wide field. Missing in scores saved before there was one.
    var wide: Bool?
}

/// The ten best games, kept on the device.
@Observable
final class ScoreStore {
    static let limit = 10
    private let key = "highScores.v1"
    private let defaults: UserDefaults

    private(set) var entries: [ScoreEntry] = []

    var best: Int { entries.first?.score ?? 0 }
    var bestLevel: Int { entries.map(\.level).max() ?? 0 }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode([ScoreEntry].self, from: data) {
            entries = saved
        }
    }

    /// Adds a finished game. Returns its place in the list (1 is the best), or nil if it didn't make it.
    @discardableResult
    func submit(score: Int, level: Int, wide: Bool = false, date: Date = .now) -> Int? {
        guard score > 0 else { return nil }
        let entry = ScoreEntry(score: score, level: level, date: date, wide: wide ? true : nil)
        let index = entries.firstIndex { score > $0.score } ?? entries.count
        guard index < ScoreStore.limit else { return nil }
        entries.insert(entry, at: index)
        entries = Array(entries.prefix(ScoreStore.limit))
        save()
        return index + 1
    }

    func clear() {
        entries = []
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: key) }
    }
}

enum Settings {
    static let soundKey = "settings.sound"
    static let hapticsKey = "settings.haptics"

    static var sound: Bool { UserDefaults.standard.object(forKey: soundKey) as? Bool ?? true }
    static var haptics: Bool { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }
}
