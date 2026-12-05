import Foundation

// よふけの返本の決まり（画面から切り離してテストする）。
// 閉館後の図書館。返却された本の台車を押して、同じ色（ジャンル）の棚の前に止めると、その色の本が棚へ戻る。
// - 台車は押せるけど引けない（倉庫番の「押すだけ」）
// - 2 色以上を積んだ台車は重く、押すと止まるまで滑る。1 色だけの台車は 1 マスで止まる
// - 棚の前に止まると、その色の本を下ろす → 軽くなる。空になった台車は片付く（盤から消える）
// - 角や壁ぎわに押し込んで、もう戻せない形になったら詰み（1 手戻す・やり直すで戻れる）
// 試作と部屋づくりは scripts/rooms/（Go）。この Swift の決まりと同じ動きで、すべての部屋の最短手数を出している。

/// ジャンル（棚の色）。物語＝赤・図鑑＝緑・絵本＝黄・歴史＝青
enum Genre: Int, CaseIterable, Codable, Sendable {
    case story = 0, nature, picture, history

    var bit: UInt8 { 1 << UInt8(rawValue) }

    static func from(mask: UInt8) -> [Genre] { allCases.filter { mask & $0.bit != 0 } }

    var name: String {
        switch self {
        case .story: tr("物語", "Stories")
        case .nature: tr("図鑑", "Nature")
        case .picture: tr("絵本", "Picture books")
        case .history: tr("歴史", "History")
        }
    }

    /// 背表紙の記号（文字を書かない。色の見分けがつきにくい人にも分かるように形でも分ける）
    var symbol: String {
        switch self {
        case .story: "moon.stars.fill"
        case .nature: "leaf.fill"
        case .picture: "balloon.fill"
        case .history: "building.columns.fill"
        }
    }
}

enum Dir: Int, CaseIterable, Sendable {
    case up = 0, right, down, left
    var dx: Int { [0, 1, 0, -1][rawValue] }
    var dy: Int { [-1, 0, 1, 0][rawValue] }
}

struct Cart: Hashable, Codable, Sendable {
    /// 盤の上で台車を見分ける番号（動きの見た目のため。解くときは使わない）
    var id: Int
    var pos: Int
    /// 積んでいるジャンルのビット
    var load: UInt8

    var heavy: Bool { load.nonzeroBitCount >= 2 }
    var genres: [Genre] { Genre.from(mask: load) }
}

/// 1 部屋
struct Room: Hashable, Sendable {
    /// 館の中の通し番号（0 から）
    let number: Int
    let library: Int
    let w: Int
    let h: Int
    let walls: [Bool]
    /// 棚の前のマス（そのマスの上＝北が棚）。ジャンルのビット
    let goals: [UInt8]
    let player: Int
    let carts: [Cart]
    /// 最短の手数（歩きと押しの合計）
    let par: Int
    /// 0 やさしい・1 ふつう・2 むずかしい
    let tier: Int
    /// 部屋づくり（Go）が見つけた最短の道（U R D L）
    let path: String

    var pathDirs: [Dir] {
        path.compactMap { ch in
            switch ch {
            case "U": .up
            case "R": .right
            case "D": .down
            case "L": .left
            default: nil
            }
        }
    }

    var cellCount: Int { w * h }
    func x(_ i: Int) -> Int { i % w }
    func y(_ i: Int) -> Int { i / w }
    func isWall(_ i: Int) -> Bool { i < 0 || i >= walls.count || walls[i] }
    func neighbor(_ i: Int, _ d: Dir) -> Int {
        let nx = x(i) + d.dx, ny = y(i) + d.dy
        guard nx >= 0, ny >= 0, nx < w, ny < h else { return -1 }
        return ny * w + nx
    }

    /// 文字の部屋から作る。rows：# 壁・. 床・R G Y B 棚の前（その色）。carts：位置:ビット
    init(number: Int, library: Int, rows: [String], player: Int, carts: [(Int, UInt8)], par: Int, tier: Int, path: String = "") {
        self.number = number
        self.library = library
        self.h = rows.count
        self.w = rows.first?.count ?? 0
        var walls: [Bool] = []
        var goals: [UInt8] = []
        for row in rows {
            for ch in row {
                walls.append(ch == "#")
                switch ch {
                case "R": goals.append(Genre.story.bit)
                case "G": goals.append(Genre.nature.bit)
                case "Y": goals.append(Genre.picture.bit)
                case "B": goals.append(Genre.history.bit)
                default: goals.append(0)
                }
            }
        }
        self.walls = walls
        self.goals = goals
        self.player = player
        self.carts = carts.enumerated().map { Cart(id: $0.offset, pos: $0.element.0, load: $0.element.1) }
        self.par = par
        self.tier = tier
        self.path = path
    }

    /// 部屋にある棚（棚の前のマスとジャンル）
    var shelves: [ShelfSpot] {
        goals.enumerated().compactMap { i, g in
            guard g != 0, let genre = Genre.from(mask: g).first else { return nil }
            return ShelfSpot(cell: i, genre: genre)
        }
    }

    var totalBooks: Int { carts.map { $0.load.nonzeroBitCount }.reduce(0, +) }
}

/// 棚の前のマスとジャンル
struct ShelfSpot: Hashable, Sendable {
    let cell: Int
    let genre: Genre
}

/// 1 手の結果
enum MoveResult: Equatable, Sendable {
    /// 壁・動かない台車にぶつかった
    case blocked
    case walked
    /// 台車を押した。slid は動いたマス数、unloaded は下ろしたジャンル、cleared は台車が空になって片付いた
    case pushed(cartID: Int, from: Int, to: Int, slid: Int, unloaded: UInt8, cleared: Bool)
}

/// 遊んでいる部屋の状態（値。1 手戻すは前の状態を積んでおく）
struct Floor: Hashable, Sendable {
    var player: Int
    var carts: [Cart]
    var moves = 0
    var facing: Dir = .up

    init(_ room: Room) {
        player = room.player
        carts = room.carts
    }

    init(player: Int, carts: [Cart]) {
        self.player = player
        self.carts = carts
    }

    var done: Bool { carts.isEmpty }

    func cart(at cell: Int) -> Int? { carts.firstIndex { $0.pos == cell } }

    /// 1 手動く（押す）
    @discardableResult
    mutating func move(_ d: Dir, in room: Room) -> MoveResult {
        facing = d
        let n = room.neighbor(player, d)
        guard n >= 0, !room.isWall(n) else { return .blocked }
        guard let ci = cart(at: n) else {
            player = n
            moves += 1
            return .walked
        }
        var c = carts[ci]
        var cur = n
        var slid = 0
        while true {
            let t = room.neighbor(cur, d)
            if t < 0 || room.isWall(t) || cart(at: t) != nil { break }
            cur = t
            slid += 1
            if !c.heavy { break }
        }
        guard slid > 0 else { return .blocked }
        let from = c.pos
        c.pos = cur
        var unloaded: UInt8 = 0
        let g = room.goals[cur]
        if g != 0 && c.load & g != 0 {
            unloaded = g
            c.load &= ~g
        }
        let cleared = c.load == 0
        if cleared { carts.remove(at: ci) } else { carts[ci] = c }
        player = n
        moves += 1
        return .pushed(cartID: c.id, from: from, to: cur, slid: slid, unloaded: unloaded, cleared: cleared)
    }

    /// 押さずに歩ける道（タップした床まで）。行けなければ nil
    func path(to target: Int, in room: Room) -> [Dir]? {
        guard target >= 0, target < room.cellCount, !room.isWall(target), cart(at: target) == nil else { return nil }
        if target == player { return [] }
        var prev = [Int](repeating: -1, count: room.cellCount)
        var how = [Int](repeating: -1, count: room.cellCount)
        var queue = [player]
        prev[player] = player
        var head = 0
        while head < queue.count {
            let p = queue[head]
            head += 1
            if p == target { break }
            for d in Dir.allCases {
                let q = room.neighbor(p, d)
                guard q >= 0, !room.isWall(q), prev[q] == -1, cart(at: q) == nil else { continue }
                prev[q] = p
                how[q] = d.rawValue
                queue.append(q)
            }
        }
        guard prev[target] != -1 else { return nil }
        var dirs: [Dir] = []
        var c = target
        while c != player {
            dirs.append(Dir(rawValue: how[c]) ?? .up)
            c = prev[c]
        }
        return dirs.reversed()
    }

    /// まだ下ろしていないジャンルごとの本の数
    func remaining(_ genre: Genre) -> Int { carts.filter { $0.load & genre.bit != 0 }.count }
}

/// 解き手（詰みの判定・部屋の確かめ・テスト）
enum Solver {
    /// 状態の鍵：司書の位置＋台車（位置とビット）を並べ替えて詰める
    static func key(_ player: Int, _ carts: [Cart]) -> UInt64 {
        let parts = carts.map { $0.pos << 4 | Int($0.load) }.sorted()
        var k = UInt64(player)
        for p in parts { k = k << 11 | UInt64(p) }
        return k << 3 | UInt64(carts.count)
    }

    /// 押さずに行ける所と、その中でいちばん小さい番号（状態をまとめるため）
    static func reach(_ room: Room, player: Int, carts: [Cart]) -> (cells: [Bool], min: Int) {
        var seen = [Bool](repeating: false, count: room.cellCount)
        var occ = [Bool](repeating: false, count: room.cellCount)
        for c in carts { occ[c.pos] = true }
        var stack = [player]
        seen[player] = true
        var lowest = player
        while let p = stack.popLast() {
            for d in Dir.allCases {
                let q = room.neighbor(p, d)
                guard q >= 0, !room.isWall(q), !occ[q], !seen[q] else { continue }
                seen[q] = true
                lowest = min(lowest, q)
                stack.append(q)
            }
        }
        return (seen, lowest)
    }

    enum Verdict: Equatable, Sendable { case solvable, stuck, unknown }

    /// 押しの単位で、まだ全部戻せるか。上限に当たったら unknown（詰みとは言わない）
    static func check(_ room: Room, _ floor: Floor, limit: Int = 120_000) -> Verdict {
        if floor.carts.isEmpty { return .solvable }
        let start = reach(room, player: floor.player, carts: floor.carts)
        var seen: Set<UInt64> = [key(start.min, floor.carts)]
        var stack: [Floor] = [Floor(player: floor.player, carts: floor.carts)]
        while let cur = stack.popLast() {
            let r = reach(room, player: cur.player, carts: cur.carts)
            for c in cur.carts {
                for d in Dir.allCases {
                    let stand = room.neighbor(c.pos, Dir(rawValue: (d.rawValue + 2) % 4) ?? .up)
                    guard stand >= 0, r.cells[stand] else { continue }
                    var next = Floor(player: stand, carts: cur.carts)
                    guard case .pushed = next.move(d, in: room) else { continue }
                    if next.carts.isEmpty { return .solvable }
                    let k = key(reach(room, player: next.player, carts: next.carts).min, next.carts)
                    if seen.contains(k) { continue }
                    seen.insert(k)
                    if seen.count > limit { return .unknown }
                    stack.append(next)
                }
            }
        }
        return .stuck
    }

    /// 最短の手数（歩き＋押し）。解けなければ nil
    static func shortest(_ room: Room, from floor: Floor? = nil, limit: Int = 3_000_000) -> Int? {
        let start = floor ?? Floor(room)
        if start.carts.isEmpty { return 0 }
        var seen: Set<UInt64> = [key(start.player, start.carts)]
        var layer: [Floor] = [Floor(player: start.player, carts: start.carts)]
        var depth = 0
        while !layer.isEmpty {
            depth += 1
            var next: [Floor] = []
            for cur in layer {
                for d in Dir.allCases {
                    var f = cur
                    if f.move(d, in: room) == .blocked { continue }
                    if f.carts.isEmpty { return depth }
                    let k = key(f.player, f.carts)
                    if seen.contains(k) { continue }
                    seen.insert(k)
                    if seen.count > limit { return nil }
                    next.append(Floor(player: f.player, carts: f.carts))
                }
            }
            layer = next
        }
        return nil
    }

    /// 最短の道の最初の 1 手（ヒント）。nil は解けない
    static func firstStep(_ room: Room, from floor: Floor, limit: Int = 400_000) -> Dir? {
        if floor.carts.isEmpty { return nil }
        var seen: Set<UInt64> = [key(floor.player, floor.carts)]
        var queue: [(Floor, Dir)] = []
        for d in Dir.allCases {
            var f = Floor(player: floor.player, carts: floor.carts)
            if f.move(d, in: room) == .blocked { continue }
            if f.carts.isEmpty { return d }
            let k = key(f.player, f.carts)
            if seen.insert(k).inserted { queue.append((f, d)) }
        }
        var head = 0
        while head < queue.count {
            let (cur, first) = queue[head]
            head += 1
            for d in Dir.allCases {
                var f = Floor(player: cur.player, carts: cur.carts)
                if f.move(d, in: room) == .blocked { continue }
                if f.carts.isEmpty { return first }
                let k = key(f.player, f.carts)
                if seen.insert(k).inserted {
                    if seen.count > limit { return nil }
                    queue.append((f, first))
                }
            }
        }
        return nil
    }

    /// 最短の道（向きの並び）。解けなければ nil。撮影・デモ・テストで使う
    static func solution(_ room: Room, from floor: Floor? = nil, limit: Int = 3_000_000) -> [Dir]? {
        let start = floor ?? Floor(room)
        if start.carts.isEmpty { return [] }
        var nodes: [(Floor, Int, Dir)] = [(Floor(player: start.player, carts: start.carts), -1, .up)]
        var seen: Set<UInt64> = [key(start.player, start.carts)]
        var head = 0
        while head < nodes.count {
            let cur = nodes[head].0
            for d in Dir.allCases {
                var f = cur
                if f.move(d, in: room) == .blocked { continue }
                if f.carts.isEmpty {
                    var dirs = [d]
                    var i = head
                    while i > 0 {
                        dirs.append(nodes[i].2)
                        i = nodes[i].1
                    }
                    return dirs.reversed()
                }
                let k = key(f.player, f.carts)
                if seen.insert(k).inserted {
                    if seen.count > limit { return nil }
                    nodes.append((Floor(player: f.player, carts: f.carts), head, d))
                }
            }
            head += 1
        }
        return nil
    }

    /// 1 台ずつ下ろす解き手（順番の決め方を比べる）。heavyFirst：重い台車から／false：近い台車から。失敗は nil
    static func greedy(_ room: Room, heavyFirst: Bool) -> Int? {
        var floor = Floor(room)
        var total = 0
        for _ in 0..<16 {
            if floor.carts.isEmpty { return total }
            let p = floor.player
            func dist(_ c: Cart) -> Int { abs(room.x(c.pos) - room.x(p)) + abs(room.y(c.pos) - room.y(p)) }
            let order = floor.carts.indices.sorted { a, b in
                let ca = floor.carts[a], cb = floor.carts[b]
                let ha = ca.load.nonzeroBitCount, hb = cb.load.nonzeroBitCount
                let da = dist(ca), db = dist(cb)
                if heavyFirst {
                    if ha != hb { return ha > hb }
                    if da != db { return da < db }
                } else {
                    if da != db { return da < db }
                    if ha != hb { return ha > hb }
                }
                return a < b
            }
            guard let target = order.first else { return nil }
            let targetID = floor.carts[target].id
            let targetLoad = floor.carts[target].load
            // 目当ての台車の本が 1 色減るまでの最短（詰む形には入らない）
            var seen: Set<UInt64> = [key(floor.player, floor.carts)]
            var layer: [Floor] = [Floor(player: floor.player, carts: floor.carts)]
            var depth = 0
            var found: Floor?
            search: while !layer.isEmpty && depth < 120 && seen.count < 400_000 {
                depth += 1
                var next: [Floor] = []
                for cur in layer {
                    for d in Dir.allCases {
                        var f = cur
                        let r = f.move(d, in: room)
                        if r == .blocked { continue }
                        if case .pushed(let id, _, _, _, let unloaded, _) = r, id == targetID, unloaded & targetLoad != 0 {
                            if !f.carts.isEmpty && check(room, f, limit: 60_000) == .stuck { continue }
                            found = f
                            break search
                        }
                        let k = key(f.player, f.carts)
                        if seen.insert(k).inserted { next.append(f) }
                    }
                }
                layer = next
            }
            guard let f = found else { return nil }
            total += depth
            floor = Floor(player: f.player, carts: f.carts)
        }
        return floor.carts.isEmpty ? total : nil
    }
}

/// 星：最短の手数以内で ★3、1.3 倍以内で ★2、それより多くても片付けば ★1
enum Stars {
    static func of(moves: Int, par: Int) -> Int {
        if moves <= par { return 3 }
        if Double(moves) <= Double(par) * 1.3 { return 2 }
        return 1
    }
}

/// 日付の種で決まる乱数（毎晩の部屋を選ぶ）
struct SeededRandom: Sendable {
    var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
    mutating func double() -> Double { Double(next() >> 11) * 0x1.0p-53 }
}
