import Foundation
import Testing
@testable import BookCarts

/// 小さな部屋：# 壁・. 床・R G Y B 棚の前
private func room(_ rows: [String], player: Int, carts: [(Int, UInt8)]) -> Room {
    Room(number: 0, library: 0, rows: rows, player: player, carts: carts, par: 0, tier: 0)
}

private let R = Genre.story.bit, G = Genre.nature.bit, B = Genre.history.bit

struct MoveRuleTests {
    // 7 x 6 の空の部屋（北の壁に R と G の棚）
    let plain = [
        "#######",
        "#.R.G.#",
        "#.....#",
        "#.....#",
        "#.....#",
        "#######",
    ]

    @Test func lightCartMovesOneTile() {
        let r = room(plain, player: 31, carts: [(24, B)])  // 司書 (3,4)、台車 (3,3)
        var f = Floor(r)
        let result = f.move(.up, in: r)
        #expect(result == .pushed(cartID: 0, from: 24, to: 17, slid: 1, unloaded: 0, cleared: false))
        #expect(f.player == 24)
        #expect(f.moves == 1)
    }

    @Test func heavyCartSlidesUntilItHitsAWall() {
        let r = room(plain, player: 31, carts: [(24, R | B)])
        var f = Floor(r)
        let result = f.move(.up, in: r)
        // (3,3) → (3,1) まで滑る。(3,1) は棚の前ではない
        #expect(result == .pushed(cartID: 0, from: 24, to: 10, slid: 2, unloaded: 0, cleared: false))
        #expect(f.carts.first?.load == R | B)
    }

    @Test func stoppingAtTheShelfReturnsThatColorAndLightensTheCart() {
        let r = room(plain, player: 30, carts: [(23, R | B)])  // (2,3) の台車を上へ → (2,1) の R の前
        var f = Floor(r)
        let result = f.move(.up, in: r)
        #expect(result == .pushed(cartID: 0, from: 23, to: 9, slid: 2, unloaded: R, cleared: false))
        #expect(f.carts.first?.load == B)
        #expect(f.carts.first?.heavy == false)
    }

    @Test func passingOverAShelfWithoutStoppingReturnsNothing() {
        // 横に滑って R の前（(2,1)）を通り過ぎ、右の壁で止まる
        let r = room(plain, player: 8, carts: [(9, R | G)])
        var f = Floor(r)
        let result = f.move(.right, in: r)
        #expect(result == .pushed(cartID: 0, from: 9, to: 12, slid: 3, unloaded: 0, cleared: false))
    }

    @Test func anEmptiedCartIsPutAway() {
        let r = room(plain, player: 30, carts: [(23, R)])
        var f = Floor(r)
        _ = f.move(.up, in: r)  // (2,2)
        let result = f.move(.up, in: r)  // (2,1) R の前
        #expect(result == .pushed(cartID: 0, from: 16, to: 9, slid: 1, unloaded: R, cleared: true))
        #expect(f.carts.isEmpty)
        #expect(f.done)
    }

    @Test func cartsCanBePushedButNeverPulled() {
        let r = room(plain, player: 31, carts: [(24, B)])
        var f = Floor(r)
        _ = f.move(.down, in: r)  // 下は壁
        #expect(f.carts.first?.pos == 24)
        f = Floor(player: 17, carts: [Cart(id: 0, pos: 24, load: B)])
        _ = f.move(.up, in: r)  // 台車から離れる
        #expect(f.carts.first?.pos == 24)
    }

    @Test func aCartAgainstAnotherCartOrAWallDoesNotMove() {
        let r = room(plain, player: 22, carts: [(23, B), (24, G)])
        var f = Floor(r)
        // (2,3) を右へ：隣に台車があって動かない
        #expect(f.move(.right, in: r) == .blocked)
        #expect(f.player == 22)
        #expect(f.moves == 0)
    }

    @Test func walkingPathAvoidsCarts() {
        let r = room(plain, player: 29, carts: [(30, B)])
        let f = Floor(r)
        let path = f.path(to: 31, in: r)
        #expect(path != nil)
        #expect((path?.count ?? 0) == 4)  // 台車をよけて上を回る
        #expect(f.path(to: 30, in: r) == nil)
    }

    @Test func aCartPushedIntoACornerIsStuck() {
        let r = room(plain, player: 30, carts: [(15, B)])  // (1,2) の青い台車。青い棚はない → でも隅に入れると詰み
        let ok = Room(number: 0, library: 0, rows: [
            "#######",
            "#.R.B.#",
            "#.....#",
            "#.....#",
            "#.....#",
            "#######",
        ], player: 17, carts: [(16, B)], par: 0, tier: 0)
        var f = Floor(ok)
        #expect(Solver.check(ok, f) == .solvable)
        _ = f.move(.left, in: ok)  // (2,2) → (1,2)：左の壁ぎわ
        _ = Floor(r)
        f = Floor(player: 16, carts: [Cart(id: 0, pos: 8, load: B)])  // 左上の隅
        #expect(Solver.check(ok, f) == .stuck)
    }

    @Test func stars() {
        #expect(Stars.of(moves: 20, par: 20) == 3)
        #expect(Stars.of(moves: 26, par: 20) == 2)
        #expect(Stars.of(moves: 27, par: 20) == 1)
    }
}

struct TutorialTests {
    @Test func tutorialIsShortAndTeachesTheSlide() {
        let r = Nights.tutorial
        #expect(Solver.shortest(r) == r.par)
        var f = Floor(r)
        // UI テストの手順と同じ：上（滑って赤い棚の前で止まり、軽くなる）→ 左・上・上・上 → 右・右
        let first = f.move(.up, in: r)
        guard case .pushed(_, _, _, let slid, let unloaded, _) = first else {
            Issue.record("台車を押せていない")
            return
        }
        #expect(slid == 3)
        #expect(unloaded == R)
        for d in [Dir.left, .up, .up, .up, .right, .right] { _ = f.move(d, in: r) }
        #expect(f.done)
        #expect(f.moves == r.par)
    }
}

struct RoomDataTests {
    @Test func libraryCounts() {
        #expect(RoomData.all.count == 100)
        let main = RoomData.rooms(library: 0)
        #expect(main.count == 40)
        #expect(main.filter { $0.tier == 0 }.count == 13)
        #expect(main.filter { $0.tier == 1 }.count == 14)
        #expect(main.filter { $0.tier == 2 }.count == 13)
        for lib in 1...3 { #expect(RoomData.rooms(library: lib).count == 20) }
    }

    @Test func everyRoomIsWellFormed() {
        for r in RoomData.all {
            #expect(r.walls.count == r.w * r.h)
            #expect(!r.isWall(r.player))
            #expect(r.carts.contains { $0.heavy }, "部屋 \(r.library)-\(r.number) に重い台車がない")
            for c in r.carts {
                #expect(!r.isWall(c.pos))
                #expect(r.goals[c.pos] == 0)
                for g in c.genres { #expect(r.shelves.contains { $0.genre == g }, "棚のない色の本") }
            }
        }
    }

    /// すべての部屋が片付く：部屋づくり（Go）の最短の道を Swift の決まりでたどると、目安の手数ちょうどで全部戻る
    @Test func everyRoomReplaysItsShortestPathAtPar() {
        for r in RoomData.all {
            let dirs = r.pathDirs
            #expect(dirs.count == r.par, "部屋 \(r.library)-\(r.number)")
            var f = Floor(r)
            for d in dirs { _ = f.move(d, in: r) }
            #expect(f.done, "部屋 \(r.library)-\(r.number) が片付かない")
        }
    }

    /// 目安が本当に最短か（Swift の解き手で、状態の少ない部屋を選んで確かめる。Go と Swift の決まりが同じ）
    @Test func parIsTheShortestOnSmallRooms() {
        for r in RoomData.rooms(library: 0).filter({ $0.tier == 0 }).prefix(5) {
            #expect(Solver.shortest(r, limit: 200_000) == r.par, "部屋 \(r.number)")
        }
    }

    @Test func solutionPathReplaysToTheEnd() {
        for r in RoomData.rooms(library: 0).prefix(6) {
            guard let path = Solver.solution(r, limit: 400_000) else {
                Issue.record("解けない \(r.number)")
                continue
            }
            var f = Floor(r)
            for d in path { _ = f.move(d, in: r) }
            #expect(f.done)
            #expect(path.count == r.par)
        }
    }
}

/// うれしい・惜しい・怖いを数字で（監督の指示 #78）
struct TensionTests {
    let days: [String] = (0..<60).map { Days.offset(Date(timeIntervalSince1970: 1_764_900_000), days: $0) }

    @Test func eachNightHasEasyMediumHard() {
        for d in days {
            let rooms = Nights.rooms(day: d)
            #expect(rooms.map(\.tier) == [0, 1, 2])
        }
        #expect(Nights.rooms(day: "2026-12-05") == Nights.rooms(day: "2026-12-05"))
    }

    /// うれしい：毎夜のむずかしい部屋は、順番を考えないと手数が 30% 以上ふえる
    /// （重い順・近い順の解き手のどちらかが最短より 30% 以上多い、2 つの差が 30% 以上、または片方が片付けられない）
    @Test func orderMattersInEveryHardRoom() {
        for r in RoomData.rooms(library: 0) where r.tier == 2 {
            let heavy = Solver.greedy(r, heavyFirst: true)
            let near = Solver.greedy(r, heavyFirst: false)
            guard let h = heavy, let n = near else { continue }  // 片方が詰む＝順番がものを言う
            let worst = Double(max(h, n)) / Double(r.par)
            let gap = Double(abs(h - n)) / Double(min(h, n))
            #expect(worst >= 1.3 || gap >= 0.3, "部屋 \(r.number)：重い順 \(h)・近い順 \(n)・最短 \(r.par)")
            #expect(min(h, n) >= r.par)
        }
    }

    /// 惜しい：重い台車を最初にうっかり押すと詰む部屋が、毎夜 3 部屋のうち 1 つ以上
    @Test func pushingAHeavyCartFirstCanStrandIt() {
        func strands(_ r: Room) -> Bool {
            let reach = Solver.reach(r, player: r.player, carts: r.carts).cells
            for c in r.carts where c.heavy {
                for d in Dir.allCases {
                    let stand = r.neighbor(c.pos, Dir(rawValue: (d.rawValue + 2) % 4) ?? .up)
                    guard stand >= 0, reach[stand] else { continue }
                    var f = Floor(player: stand, carts: r.carts)
                    if case .pushed = f.move(d, in: r), !f.carts.isEmpty, Solver.check(r, f, limit: 200_000) == .stuck { return true }
                }
            }
            return false
        }
        var memo: [Int: Bool] = [:]
        for d in days.prefix(20) {
            let count = Nights.rooms(day: d).filter { r in
                if let v = memo[r.number] { return v }
                let v = strands(r)
                memo[r.number] = v
                return v
            }.count
            #expect(count >= 1, "\(d) の夜")
        }
    }

    /// 怖い：でたらめに押すと、30 手以内に詰む割合が 5〜7 割（本館の 40 部屋 × 25 回）
    @Test func randomPushingStrandsHalfToSeventyPercent() {
        var stuck = 0, trials = 0
        for r in RoomData.rooms(library: 0) {
            var rng = SeededRandom(seed: UInt64(r.number) &* 7_919 &+ 3)
            var memo: [UInt64: Bool] = [:]
            for _ in 0..<25 {
                trials += 1
                var f = Floor(r)
                for _ in 0..<30 {
                    let result = f.move(Dir(rawValue: rng.int(4)) ?? .up, in: r)
                    if f.done { break }
                    guard case .pushed = result else { continue }
                    let k = Solver.key(Solver.reach(r, player: f.player, carts: f.carts).min, f.carts)
                    let dead: Bool
                    if let v = memo[k] { dead = v } else {
                        dead = Solver.check(r, f, limit: 100_000) == .stuck
                        memo[k] = dead
                    }
                    if dead {
                        stuck += 1
                        break
                    }
                }
            }
        }
        let rate = Double(stuck) / Double(trials)
        #expect(rate >= 0.5 && rate <= 0.7, "でたらめに押して詰む割合 \(rate)")
    }
}

struct SaveTests {
    @Test func streakGrowsOnlyWhenAllThreeRoomsAreDone() {
        var s = SaveData()
        let r = RoomResult(library: 0, number: 1, moves: 20, par: 20, stars: 3, books: 4)
        s.finishNight(day: "2026-12-04", yesterday: "2026-12-03", result: r)
        s.finishNight(day: "2026-12-04", yesterday: "2026-12-03", result: r)
        #expect(s.streak == 0)
        s.finishNight(day: "2026-12-04", yesterday: "2026-12-03", result: r)
        #expect(s.streak == 1)
        for _ in 0..<3 { s.finishNight(day: "2026-12-05", yesterday: "2026-12-04", result: r) }
        #expect(s.streak == 2)
        #expect(s.bestStreak == 2)
        // 1 夜あけると 0 に戻る
        s.refreshStreak(today: "2026-12-07", yesterday: "2026-12-06")
        #expect(s.streak == 0)
        #expect(s.bestStreak == 2)
    }

    @Test func recordKeepsTheBest() {
        var s = SaveData()
        s.record(RoomResult(library: 0, number: 3, moves: 30, par: 20, stars: 1, books: 3))
        s.record(RoomResult(library: 0, number: 3, moves: 20, par: 20, stars: 3, books: 3))
        s.record(RoomResult(library: 0, number: 3, moves: 25, par: 20, stars: 2, books: 3))
        #expect(s.stars(library: 0, number: 3) == 3)
        #expect(s.bestMoves["0-3"] == 20)
        #expect(s.booksTotal == 9)
        #expect(s.cleared(0) == 1)
        // はじめての部屋（番号 -1）は書架の記録に入れない
        s.record(RoomResult(library: 0, number: -1, moves: 7, par: 7, stars: 3, books: 2))
        #expect(s.cleared(0) == 1)
    }

    @Test func saveRoundTrips() throws {
        var s = SaveData()
        s.streak = 4
        s.outfit = 2
        s.record(RoomResult(library: 2, number: 5, moves: 12, par: 10, stars: 2, books: 3))
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(SaveData.self, from: data) == s)
    }
}
