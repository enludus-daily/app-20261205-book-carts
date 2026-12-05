import Foundation

/// 日付の鍵（端末の暦で yyyy-MM-dd）
enum Days {
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func offset(_ date: Date, days: Int, calendar: Calendar = .current) -> String {
        key(calendar.date(byAdding: .day, value: days, to: date) ?? date, calendar: calendar)
    }
}

/// 館（本館は無料。ほかの 3 館は Pro）
struct Library: Identifiable, Sendable {
    let id: Int
    let nameJA: String
    let nameEN: String
    let noteJA: String
    let noteEN: String
    var name: String { tr(nameJA, nameEN) }
    var note: String { tr(noteJA, noteEN) }
    var pro: Bool { id != 0 }
    var rooms: [Room] { RoomData.rooms(library: id) }

    static let all: [Library] = [
        Library(id: 0, nameJA: "本館", nameEN: "Main Hall", noteJA: "毎夜の 3 部屋はここから", noteEN: "Tonight's three rooms come from here"),
        Library(id: 1, nameJA: "港の図書館", nameEN: "Harbor Library", noteJA: "霧と灯台の光。広い閲覧室", noteEN: "Fog and lighthouse beams. Wide reading rooms"),
        Library(id: 2, nameJA: "塔の書庫", nameEN: "Tower Stacks", noteJA: "らせん階段の上。書架が入り組む", noteEN: "Up the spiral stairs. Tangled stacks"),
        Library(id: 3, nameJA: "移動図書館のバス", nameEN: "Bookmobile", noteJA: "細い通路に台車がぎっしり", noteEN: "Narrow aisles packed with carts"),
    ]
}

/// 毎夜の 3 部屋（日付の種で本館から選ぶ。やさしい・ふつう・むずかしいを 1 つずつ）
enum Nights {
    static let roomsPerNight = 3

    static func seed(_ day: String) -> UInt64 {
        var h: UInt64 = 1_469_598_103_934_665_603
        for b in day.utf8 { h = (h ^ UInt64(b)) &* 1_099_511_628_211 }
        return h
    }

    static func rooms(day: String) -> [Room] {
        var rng = SeededRandom(seed: seed(day))
        let main = RoomData.rooms(library: 0)
        return (0..<roomsPerNight).compactMap { tier in
            let pool = main.filter { $0.tier == tier }
            guard !pool.isEmpty else { return main.first }
            return pool[rng.int(pool.count)]
        }
    }

    /// はじめての人の 1 部屋目（手で作った短い部屋。重い台車を 1 回押すと滑って赤い棚の前で止まり、軽くなる）
    static let tutorial = Room(number: -1, library: 0, rows: [
        "#######",
        "#.R.G.#",
        "#.....#",
        "#.....#",
        "#.....#",
        "#.....#",
        "#######",
    ], player: 37, carts: [(30, Genre.story.bit | Genre.nature.bit)], par: 7, tier: 0)
}

/// 1 部屋の結果
struct RoomResult: Codable, Hashable, Sendable {
    var library: Int
    var number: Int
    var moves: Int
    var par: Int
    var stars: Int
    var books: Int
}

/// 1 夜の記録
struct NightRecord: Codable, Hashable, Sendable {
    var results: [RoomResult] = []
    var played: Int { results.count }
    var done: Bool { played >= Nights.roomsPerNight }
    var stars: Int { results.map(\.stars).reduce(0, +) }
}

/// 保存するもの（端末の中だけ。UserDefaults に JSON で。保存は 1 部屋ごと）
struct SaveData: Codable, Equatable, Sendable {
    var tutorialDone = false
    var streak = 0
    var bestStreak = 0
    /// 最後に 3 部屋を終えた夜
    var lastNight: String?
    var nights: [String: NightRecord] = [:]
    /// 部屋ごとのいちばんよい星（鍵 "館-番号"）
    var best: [String: Int] = [:]
    var bestMoves: [String: Int] = [:]
    var booksTotal = 0
    var roomsTotal = 0
    var undosTotal = 0
    /// 司書の服（0 は無料の緑のカーディガン）
    var outfit = 0

    static func roomKey(_ library: Int, _ number: Int) -> String { "\(library)-\(number)" }

    func stars(library: Int, number: Int) -> Int { best[Self.roomKey(library, number)] ?? 0 }
    func cleared(_ library: Int) -> Int { best.keys.filter { $0.hasPrefix("\(library)-") }.count }
    var starsTotal: Int { best.values.reduce(0, +) }

    /// 部屋を片付けた（どの遊び方でも）。いちばんよい記録を残す
    mutating func record(_ r: RoomResult) {
        let k = Self.roomKey(r.library, r.number)
        if r.number >= 0 {
            best[k] = max(best[k] ?? 0, r.stars)
            bestMoves[k] = min(bestMoves[k] ?? Int.max, r.moves)
        }
        booksTotal += r.books
        roomsTotal += 1
    }

    /// 毎夜の部屋を 1 つ終えた
    mutating func finishNight(day: String, yesterday: String, result: RoomResult) {
        var rec = nights[day] ?? NightRecord()
        guard !rec.done else { return }
        rec.results.append(result)
        nights[day] = rec
        if rec.done && lastNight != day {
            streak = lastNight == yesterday ? streak + 1 : 1
            bestStreak = max(bestStreak, streak)
            lastNight = day
        }
    }

    /// 過去の夜（Pro）は記録だけ。続けた夜には数えない
    mutating func finishPast(day: String, result: RoomResult) {
        var rec = nights[day] ?? NightRecord()
        guard !rec.done else { return }
        rec.results.append(result)
        nights[day] = rec
    }

    /// 起動したとき：昨夜も今夜も終えていなければ、続けた夜を 0 にする
    mutating func refreshStreak(today: String, yesterday: String) {
        if let last = lastNight, last != today, last != yesterday { streak = 0 }
    }

    static let key = "save.v1"

    static func load(_ defaults: UserDefaults = .standard) -> SaveData {
        guard let data = defaults.data(forKey: key), let s = try? JSONDecoder().decode(SaveData.self, from: data) else { return SaveData() }
        return s
    }

    func store(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// 司書の服（Pro で 5 着）
struct Outfit: Identifiable, Sendable {
    let id: Int
    let nameJA: String
    let nameEN: String
    let coat: UInt32
    let trim: UInt32
    var name: String { tr(nameJA, nameEN) }

    static let all: [Outfit] = [
        Outfit(id: 0, nameJA: "緑のカーディガン", nameEN: "Green cardigan", coat: 0x3F6B4E, trim: 0xD8C08A),
        Outfit(id: 1, nameJA: "えんじのベスト", nameEN: "Maroon vest", coat: 0x7A3340, trim: 0xE3CFA4),
        Outfit(id: 2, nameJA: "紺の上着", nameEN: "Navy jacket", coat: 0x2E3F66, trim: 0xC9A15A),
        Outfit(id: 3, nameJA: "からし色のセーター", nameEN: "Mustard sweater", coat: 0xB8892E, trim: 0x4A3324),
        Outfit(id: 4, nameJA: "夜明けの外套", nameEN: "Dawn coat", coat: 0x8C7BA8, trim: 0xF2E3C2),
    ]
}
