import Foundation

/// A small, fast random generator with a seed, so level 57 is the same level 57 for everyone.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum BrickKind: Equatable {
    /// Breaks after `hp` hits (1...3).
    case normal(hp: Int)
    /// Can't be broken.
    case steel
    /// Blows up its eight neighbours.
    case bomb
}

struct BrickSpec: Equatable {
    let col: Int
    let row: Int
    let kind: BrickKind
    let colorIndex: Int
}

struct Level: Equatable {
    let number: Int
    let rows: Int
    let bricks: [BrickSpec]

    var breakableCount: Int { bricks.filter { $0.kind != .steel }.count }
}

/// The shape of the playing field. Tall is the phone's column of nine bricks across. Wide fills an iPad held
/// sideways: fifteen across and fewer rows.
enum Field: String, Codable {
    case tall, wide

    var cols: Int { self == .wide ? 15 : 9 }
    var maxRows: Int { self == .wide ? 7 : 11 }

    func rows(level n: Int) -> Int {
        self == .wide ? min(4 + n / 3, maxRows) : min(5 + n / 2, maxRows)
    }
}

/// Makes every level from its number and the field's shape alone: there is no last level.
enum LevelGenerator {
    static let colorCount = 8

    private enum Shape: CaseIterable {
        case wall, checker, pyramid, columns, diamond, stripes, zigzag, frame, scatter, rings, hourglass, arrows
    }

    /// The first levels come in a fixed order that teaches the game. After that the seed picks.
    private static let opening: [Shape] = [.wall, .checker, .pyramid, .columns, .diamond, .stripes, .zigzag, .frame,
                                           .rings, .hourglass]

    static func make(_ number: Int, field: Field = .tall) -> Level {
        let n = max(1, number)
        let cols = field.cols
        let center = cols / 2
        var rng = SplitMix64(state: (UInt64(n) &* 0x2545_F491_4F6C_DD1D) ^ (field == .wide ? 0x57_1D_E0 : 0))
        let rows = field.rows(level: n)
        let shape = n <= opening.count ? opening[n - 1] : Shape.allCases.randomElement(using: &rng)!

        var filled = cells(shape, rows: rows, cols: cols, rng: &rng)
        if filled.count < 14 { filled = cells(.wall, rows: rows, cols: cols, rng: &rng) }

        // Steel: never next to other steel, not even diagonally. So no brick can be walled in.
        var steel = Set<Int>()
        if n >= 3 {
            let wanted = min((n - 1) / 2, field == .wide ? 10 : 7)
            var tries = 0
            while steel.count < wanted, tries < 60 {
                tries += 1
                let col = Int.random(in: 0...center, using: &rng)
                let row = Int.random(in: 0..<rows, using: &rng)
                let pair = col == center ? [key(col, row)] : [key(col, row), key(cols - 1 - col, row)]
                guard pair.allSatisfy({ filled.contains($0) && !touches($0, steel) }) else { continue }
                steel.formUnion(pair)
            }
            // Steel must leave enough to break.
            if filled.count - steel.count < 10 { steel.removeAll() }
        }

        var bombs = Set<Int>()
        if n >= 2 {
            let wanted = min(1 + n / 4, field == .wide ? 6 : 4)
            var tries = 0
            let choices = filled.sorted()  // a set has no fixed order, and the level must not depend on it
            while bombs.count < wanted, tries < 40 {
                tries += 1
                guard let cell = choices.randomElement(using: &rng), !steel.contains(cell) else { continue }
                bombs.insert(cell)
            }
        }

        // Tougher bricks come in slowly, and mirror left to right like the shape does.
        let twoHits = min(0.08 + 0.035 * Double(n), 0.45)
        let threeHits = n < 4 ? 0 : min(0.03 * Double(n - 3), 0.30)
        var hp = [Int: Int]()
        for row in 0..<rows {
            for col in 0...center {
                let roll = Double.random(in: 0..<1, using: &rng)
                let value = roll < threeHits ? 3 : roll < threeHits + twoHits ? 2 : 1
                hp[key(col, row)] = value
                hp[key(cols - 1 - col, row)] = value
            }
        }

        let bricks = filled.sorted().map { cell -> BrickSpec in
            let (col, row) = (cell % 16, cell / 16)
            let kind: BrickKind = steel.contains(cell) ? .steel : bombs.contains(cell) ? .bomb : .normal(hp: hp[cell] ?? 1)
            return BrickSpec(col: col, row: row, kind: kind, colorIndex: (row + n) % colorCount)
        }
        return Level(number: n, rows: rows, bricks: bricks)
    }

    static func key(_ col: Int, _ row: Int) -> Int { row * 16 + col }

    private static func touches(_ cell: Int, _ others: Set<Int>) -> Bool {
        let (col, row) = (cell % 16, cell / 16)
        for dr in -1...1 {
            for dc in -1...1 where others.contains(key(col + dc, row + dr)) && col + dc >= 0 && row + dr >= 0 {
                return true
            }
        }
        return false
    }

    private static func cells(_ shape: Shape, rows: Int, cols: Int, rng: inout SplitMix64) -> Set<Int> {
        let center = cols / 2
        let mid = Double(rows - 1) / 2
        let scatter = (0..<rows).map { _ in (0...center).map { _ in Double.random(in: 0..<1, using: &rng) < 0.66 } }
        var out = Set<Int>()
        for row in 0..<rows {
            for col in 0..<cols {
                let dx = abs(col - center)
                let dy = abs(Double(row) - mid)
                let on: Bool
                switch shape {
                case .wall: on = true
                case .checker: on = (col + row) % 2 == 0
                case .pyramid: on = Double(dx) <= Double(rows - 1 - row) * Double(center) / Double(max(rows - 1, 1)) + 0.5
                case .columns: on = col % 2 == 0
                case .diamond: on = Double(dx) / Double(center) + dy / max(mid, 1) <= 1.05
                case .stripes: on = row % 2 == 0
                case .zigzag: on = (dx + row) % 4 < 2
                case .frame: on = row == 0 || row == rows - 1 || col == 0 || col == cols - 1 || (dx <= 1 && dy <= 1)
                case .scatter: on = scatter[row][min(col, cols - 1 - col)]
                case .rings: on = max(dx, Int(dy.rounded())) % 2 == 0
                case .hourglass: on = Double(dx) <= dy * Double(center) / max(mid, 1) + 0.5
                case .arrows: on = (dx + row) % 3 != 2
                }
                if on { out.insert(key(col, row)) }
            }
        }
        return out
    }
}
