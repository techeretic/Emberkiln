import XCTest
@testable import Emberkiln

final class LevelGeneratorTests: XCTestCase {
    func testSameNumberGivesSameLevel() {
        for number in [1, 7, 42, 999] {
            XCTAssertEqual(LevelGenerator.make(number), LevelGenerator.make(number))
        }
    }

    func testEveryLevelCanBeWon() {
        for field in [Field.tall, .wide] { check(field) }
    }

    private func check(_ field: Field) {
        for number in 1...500 {
            let level = LevelGenerator.make(number, field: field)
            XCTAssertGreaterThanOrEqual(level.breakableCount, 10, "level \(number)")
            XCTAssertLessThanOrEqual(level.rows, field.maxRows)
            let steel = level.bricks.filter { $0.kind == .steel }
            for a in steel {
                for b in steel where a != b {
                    XCTAssertFalse(abs(a.col - b.col) <= 1 && abs(a.row - b.row) <= 1,
                                   "level \(number): steel bricks touch, so a brick could be walled in")
                }
            }
            for brick in level.bricks {
                XCTAssertTrue((0..<field.cols).contains(brick.col) && (0..<level.rows).contains(brick.row))
                if case .normal(let hp) = brick.kind { XCTAssertTrue((1...3).contains(hp)) }
            }
            XCTAssertEqual(Set(level.bricks.map { LevelGenerator.key($0.col, $0.row) }).count, level.bricks.count)
        }
    }

    func testWideFieldIsWiderAndShorter() {
        XCTAssertEqual(LevelGenerator.make(7, field: .wide), LevelGenerator.make(7, field: .wide))
        XCTAssertNotEqual(LevelGenerator.make(7, field: .wide), LevelGenerator.make(7))
        let wide = LevelGenerator.make(40, field: .wide), tall = LevelGenerator.make(40)
        XCTAssertEqual(wide.bricks.map(\.col).max(), 14)
        XCTAssertEqual(tall.bricks.map(\.col).max(), 8)
        XCTAssertLessThan(wide.rows, tall.rows)
    }

    func testFirstLevelIsGentle() {
        let level = LevelGenerator.make(1)
        XCTAssertFalse(level.bricks.contains { $0.kind == .steel || $0.kind == .bomb })
    }

    func testLevelsMirrorLeftToRight() {
        for field in [Field.tall, .wide] {
            for number in 1...60 {
                let level = LevelGenerator.make(number, field: field)
                let cells = Set(level.bricks.map { LevelGenerator.key($0.col, $0.row) })
                for brick in level.bricks {
                    XCTAssertTrue(cells.contains(LevelGenerator.key(field.cols - 1 - brick.col, brick.row)))
                }
            }
        }
    }
}

final class ScoreStoreTests: XCTestCase {
    private func store() -> ScoreStore {
        let name = "tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return ScoreStore(defaults: defaults)
    }

    func testKeepsTheTenBestInOrder() {
        let scores = store()
        for value in [50, 300, 100, 20, 900, 10, 70, 80, 60, 40, 30, 500] { scores.submit(score: value, level: 1) }
        XCTAssertEqual(scores.entries.map(\.score), [900, 500, 300, 100, 80, 70, 60, 50, 40, 30])
        XCTAssertEqual(scores.best, 900)
    }

    func testRank() {
        let scores = store()
        XCTAssertEqual(scores.submit(score: 100, level: 2), 1)
        XCTAssertEqual(scores.submit(score: 50, level: 1), 2)
        XCTAssertEqual(scores.submit(score: 200, level: 3), 1)
        XCTAssertNil(scores.submit(score: 0, level: 1))
    }

    func testScoresSurviveARestart() {
        let name = "tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        ScoreStore(defaults: defaults).submit(score: 1234, level: 5)
        XCTAssertEqual(ScoreStore(defaults: defaults).entries.first?.score, 1234)
    }
}
