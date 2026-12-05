import Foundation
import Observation
import SwiftUI

enum Screen: Hashable { case home, play }

enum SheetKind: String, Identifiable {
    case result, stacks, nights, settings, paywall, howto
    var id: String { rawValue }
}

/// いま遊んでいる部屋の種類
enum SessionKind: Hashable {
    /// 今夜の部屋（夜の鍵、何部屋目か）
    case night(String, Int)
    /// 過去の夜（Pro。記録には残すが、続けた夜には数えない）
    case past(String, Int)
    /// 書架から選んだ部屋（館、番号）
    case stacks(Int, Int)
    /// はじめての部屋
    case tutorial
}

/// 部屋の結果（結果のシート）
struct Summary: Equatable {
    var kind: SessionKind
    var room: Room
    var moves: Int
    var stars: Int
    var previousBest: Int
    var books: Int
    var undos: Int
    var nightDone: Bool
    var nightIndex: Int
    var streak: Int
}

@MainActor
@Observable
final class AppModel {
    // MARK: 保存
    let persists: Bool
    var save: SaveData { didSet { if persists { save.store() } } }
    var onboarded: Bool { didSet { if persists { UserDefaults.standard.set(onboarded, forKey: "onboarded") } } }
    var soundOn: Bool { didSet { if persists { UserDefaults.standard.set(soundOn, forKey: "soundOn") } } }
    var hapticsOn: Bool { didSet { if persists { UserDefaults.standard.set(hapticsOn, forKey: "hapticsOn") } } }
    /// Pro：手数を数えない「のんびり」
    var relaxed: Bool { didSet { if persists { UserDefaults.standard.set(relaxed, forKey: "relaxed") } } }

    // MARK: 画面
    var screen: Screen = .home
    var activeSheet: SheetKind?
    var onboardingPage = 0
    var stacksLibrary = 0
    var now: Date
    let calendar = Calendar.current
    /// 撮影の静止画（動きを止める）
    var still = false
    var reduceMotion = false
    var uiTest = false

    // MARK: 課金
    let purchases: PurchaseStore
    var forcePro = false
    var isPro: Bool { forcePro || purchases.entitlements.isPro }
    static let bundleID = Bundle.main.bundleIdentifier ?? "com.enludus.daily.028"
    static let proID = ProductID.pro(bundleID: bundleID)

    // MARK: 遊び
    var session: SessionKind = .tutorial
    var room: Room
    var floor: Floor
    var history: [Floor] = []
    var undos = 0
    var banner: String?
    /// 詰んだ（もう全部は戻せない）
    var stuck = false
    /// ヒントで光らせる向き
    var hintDir: Dir?
    var summary: Summary?
    /// 本を下ろした棚の前のマス（光の輪を出す）
    var shelvedCell: Int?
    /// 片付いたあと、館の灯りを順に灯す
    var clearing = false
    @ObservationIgnored private var walkTask: Task<Void, Never>?
    @ObservationIgnored private var checkTask: Task<Void, Never>?

    // MARK: 手応え（数が変わると振動・音）
    var pressTick = 0
    var stepTick = 0
    var pushTick = 0
    var slideTick = 0
    var shelveTick = 0
    var bumpTick = 0
    var stuckTick = 0
    var clearTick = 0

    init(persists: Bool = true, now: Date = Date()) {
        self.persists = persists
        self.now = now
        let d = UserDefaults.standard
        save = persists ? SaveData.load() : SaveData()
        onboarded = persists ? d.bool(forKey: "onboarded") : false
        soundOn = persists ? (d.object(forKey: "soundOn") as? Bool ?? true) : true
        hapticsOn = persists ? (d.object(forKey: "hapticsOn") as? Bool ?? true) : true
        relaxed = persists ? d.bool(forKey: "relaxed") : false
        purchases = PurchaseStore(productIDs: [Self.proID], proProductIDs: [Self.proID])
        room = Nights.tutorial
        floor = Floor(Nights.tutorial)
        if persists { save.refreshStreak(today: today, yesterday: yesterday) }
    }

    var today: String { Days.key(now, calendar: calendar) }
    var yesterday: String { Days.offset(now, days: -1, calendar: calendar) }
    var tonight: NightRecord { save.nights[today] ?? NightRecord() }
    var tonightRooms: [Room] { Nights.rooms(day: today) }
    var countsMoves: Bool { !(isPro && relaxed) }

    private var hintDay: String {
        switch session {
        case .night(let d, _), .past(let d, _): d
        default: today
        }
    }

    /// ヒントは 1 夜 3 回（Pro の書架ではいくらでも）
    static let hintsPerNight = 3
    var hintsUsed: [String: Int] = [:]
    var hintsLeft: Int {
        if uiTest { return 99 }
        if case .stacks = session, isPro { return 99 }
        if case .tutorial = session { return 99 }
        return max(0, Self.hintsPerNight - (hintsUsed[hintDay] ?? 0))
    }

    // MARK: 始める

    func startTonight() {
        pressTick += 1
        let rec = tonight
        if !save.tutorialDone && rec.played == 0 {
            begin(.tutorial, room: Nights.tutorial)
            return
        }
        if rec.done {
            activeSheet = isPro ? .stacks : .paywall
            return
        }
        begin(.night(today, rec.played), room: tonightRooms[rec.played])
    }

    func startPast(_ day: String) {
        guard isPro else { activeSheet = .paywall; return }
        let played = save.nights[day]?.played ?? 0
        let index = played >= Nights.roomsPerNight ? 0 : played
        activeSheet = nil
        begin(.past(day, index), room: Nights.rooms(day: day)[index])
    }

    /// 書架から選ぶ：本館の片付けたことのある部屋は無料。それ以外は Pro
    func canOpen(_ room: Room) -> Bool {
        isPro || (room.library == 0 && save.stars(library: 0, number: room.number) > 0)
    }

    func startStacks(_ room: Room) {
        guard canOpen(room) else { activeSheet = .paywall; return }
        activeSheet = nil
        begin(.stacks(room.library, room.number), room: room)
    }

    func begin(_ kind: SessionKind, room r: Room) {
        walkTask?.cancel()
        checkTask?.cancel()
        session = kind
        room = r
        floor = Floor(r)
        history = []
        undos = 0
        stuck = false
        hintDir = nil
        shelvedCell = nil
        clearing = false
        summary = nil
        banner = firstBanner
        screen = .play
    }

    private var firstBanner: String? {
        if case .tutorial = session {
            return tr("下の矢印か、盤をスワイプして歩く。台車は押せるけど引けない", "Swipe the floor or tap the arrows. Carts push, never pull")
        }
        return nil
    }

    var title: String {
        switch session {
        case .night(_, let i): trf("今夜 %d / 3 部屋目", "Tonight · room %d of 3", i + 1)
        case .past(let d, let i): trf("%@ の夜 %d / 3", "Night of %@ · %d of 3", String(d.suffix(5)), i + 1)
        case .stacks(let l, let n): "\(Library.all[l].name) · \(trf("%d 号室", "Room %d", n + 1))"
        case .tutorial: tr("はじめての返本", "First return")
        }
    }

    // MARK: 操作

    /// 1 マス動く（押す）
    func move(_ d: Dir) {
        guard screen == .play, !floor.done, !clearing else { return }
        walkTask?.cancel()
        step(d)
    }

    private func step(_ d: Dir) {
        var next = floor
        let before = floor
        let result = next.move(d, in: room)
        hintDir = nil
        switch result {
        case .blocked:
            floor.facing = d
            bumpTick += 1
            Sound.play(.bump, on: soundOn)
            return
        case .walked:
            history.append(before)
            apply(next, duration: 0.11)
            stepTick += 1
            Sound.play(.step, on: soundOn)
            if case .tutorial = session, banner != nil, history.count > 2 { banner = nil }
        case .pushed(_, _, let to, let slid, let unloaded, let cleared):
            history.append(before)
            apply(next, duration: slid > 1 ? 0.07 * Double(slid) + 0.08 : 0.14)
            if slid > 1 {
                slideTick += 1
                Sound.play(.slide, on: soundOn)
            } else {
                pushTick += 1
                Sound.play(.roll, on: soundOn)
            }
            if unloaded != 0 {
                let delay = slid > 1 ? 0.07 * Double(slid) + 0.08 : 0.14
                shelved(at: to, after: delay, cleared: cleared)
            }
            banner = pushBanner(unloaded: unloaded, slid: slid)
            checkStuck()
        }
        if floor.done { roomCleared() }
    }

    private func apply(_ next: Floor, duration: Double) {
        if still || uiTest || reduceMotion {
            floor = next
        } else {
            withAnimation(.easeOut(duration: duration)) { floor = next }
        }
    }

    private func pushBanner(unloaded: UInt8, slid: Int) -> String? {
        if case .tutorial = session {
            if unloaded != 0 && !floor.done {
                return tr("赤い本が棚へ。1 色になった台車は軽く、1 マスずつ動く", "Red books shelved. A one-color cart is light: it moves one tile")
            }
            if slid > 1 { return tr("2 色の台車は重い。止まるまで滑る", "Two-color carts are heavy. They slide until they hit something") }
        }
        return stuck ? banner : nil
    }

    private func shelved(at cell: Int, after delay: Double, cleared: Bool) {
        let wait = (still || uiTest || reduceMotion) ? 0 : delay
        Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .milliseconds(Int(wait * 1000))) }
            guard let self else { return }
            self.shelveTick += 1
            Sound.play(.shelve, on: self.soundOn)
            self.shelvedCell = cell
            try? await Task.sleep(for: .milliseconds(900))
            if self.shelvedCell == cell { self.shelvedCell = nil }
        }
    }

    /// 押したあと、まだ全部戻せるかを裏で確かめる（重い計算を画面の外で）
    private func checkStuck() {
        checkTask?.cancel()
        let r = room, f = floor
        guard !f.done else { stuck = false; return }
        checkTask = Task { [weak self] in
            let verdict = await Task.detached(priority: .userInitiated) { Solver.check(r, f) }.value
            guard let self, !Task.isCancelled, self.floor == f else { return }
            let now = verdict == .stuck
            if now && !self.stuck {
                self.stuckTick += 1
                Sound.play(.stuck, on: self.soundOn)
                self.banner = tr("この並びでは、もう全部は戻せません。「1 手戻す」で戻れます", "This layout can't be finished. Tap Undo to step back")
            }
            if !now && self.stuck { self.banner = nil }
            self.stuck = now
        }
    }

    /// 床をタップ：押さずに歩いて行ける所まで歩く
    func walk(to cell: Int) {
        guard screen == .play, !floor.done, !clearing else { return }
        if room.isWall(cell) || floor.cart(at: cell) != nil {
            // 台車の隣をタップしたら、その向きに押す
            for d in Dir.allCases where room.neighbor(floor.player, d) == cell {
                move(d)
                return
            }
            bumpTick += 1
            return
        }
        guard let path = floor.path(to: cell, in: room), !path.isEmpty else { return }
        walkTask?.cancel()
        if still || uiTest || reduceMotion {
            for d in path { step(d) }
            return
        }
        walkTask = Task { [weak self] in
            for d in path {
                guard let self, !Task.isCancelled else { return }
                self.step(d)
                try? await Task.sleep(for: .milliseconds(95))
            }
        }
    }

    func undo() {
        walkTask?.cancel()
        guard let last = history.popLast(), !clearing else { return }
        pressTick += 1
        undos += 1
        apply(last, duration: 0.12)
        stuck = false
        hintDir = nil
        banner = nil
        Sound.play(.undo, on: soundOn)
        checkStuck()
    }

    func restart() {
        walkTask?.cancel()
        guard !history.isEmpty, !clearing else { return }
        pressTick += 1
        history.append(floor)
        var fresh = Floor(room)
        fresh.moves = floor.moves
        apply(fresh, duration: 0.2)
        stuck = false
        hintDir = nil
        banner = tr("部屋をはじめの並びに戻しました（手数はそのまま）", "Room reset (your move count stays)")
        Sound.play(.undo, on: soundOn)
    }

    /// ヒント：最短の道の次の 1 手の向きを光らせる
    func hint() {
        guard hintsLeft > 0 else {
            bumpTick += 1
            banner = tr("今夜のヒントは使いきりました", "No hints left tonight")
            return
        }
        if stuck {
            banner = tr("まず「1 手戻す」で、戻せる並びにしよう", "Undo first to get back to a solvable layout")
            return
        }
        pressTick += 1
        let r = room, f = floor
        Task { [weak self] in
            let d = await Task.detached(priority: .userInitiated) { Solver.firstStep(r, from: f) }.value
            guard let self, self.floor == f else { return }
            guard let d else {
                self.banner = tr("ヒントが見つかりません。1 手戻してみよう", "No hint found. Try undoing a move")
                return
            }
            self.hintDir = d
            if !self.uiTest { self.hintsUsed[self.hintDay, default: 0] += 1 }
            self.banner = trf("ヒント：光った矢印の向きへ（今夜あと %d 回）", "Hint: go the glowing way (%d left tonight)", self.hintsLeft)
        }
    }

    // MARK: 片付いた

    private func roomCleared() {
        clearing = true
        banner = nil
        let wait = (still || uiTest || reduceMotion) ? 0 : 1100
        Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .milliseconds(wait)) }
            self?.finish()
        }
    }

    func finish() {
        let moves = floor.moves
        let stars = countsMoves ? Stars.of(moves: moves, par: room.par) : 1
        let prevBest = save.stars(library: room.library, number: room.number)
        let result = RoomResult(library: room.library, number: room.number, moves: moves, par: room.par, stars: stars, books: room.totalBooks)
        var s = save
        s.record(result)
        s.undosTotal += undos
        s.tutorialDone = true
        var nightDone = false
        var index = 0
        switch session {
        case .night(let d, let i):
            s.finishNight(day: d, yesterday: yesterday, result: result)
            nightDone = s.nights[d]?.done ?? false
            index = i
        case .past(let d, let i):
            s.finishPast(day: d, result: result)
            nightDone = s.nights[d]?.done ?? false
            index = i
        default: break
        }
        if !still { save = s }
        clearTick += 1
        Sound.play(nightDone ? .night : .clear, on: soundOn)
        summary = Summary(kind: session, room: room, moves: moves, stars: stars, previousBest: prevBest, books: room.totalBooks,
                          undos: undos, nightDone: nightDone, nightIndex: index, streak: s.streak)
        activeSheet = .result
    }

    /// 結果のあと、次の部屋へ
    func next() {
        guard let summary else { activeSheet = nil; return }
        activeSheet = nil
        self.summary = nil
        // シートが閉じきってから次の部屋を出す（閉じかけのシートの下で、ボタンが押せない間をなくす）
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            self?.continueAfter(summary)
        }
    }

    private func continueAfter(_ summary: Summary) {
        switch summary.kind {
        case .night, .tutorial:
            if tonight.done { screen = .home } else { startTonight() }
        case .past(let d, _):
            let played = save.nights[d]?.played ?? 0
            if played >= Nights.roomsPerNight { screen = .home } else { begin(.past(d, played), room: Nights.rooms(day: d)[played]) }
        case .stacks(let l, let n):
            let rooms = RoomData.rooms(library: l)
            if let nextRoom = rooms.first(where: { $0.number == n + 1 }), canOpen(nextRoom) { begin(.stacks(l, n + 1), room: nextRoom) } else { screen = .home }
        }
    }

    func resultClosed() {
        summary = nil
        screen = .home
    }

    func quit() {
        walkTask?.cancel()
        pressTick += 1
        screen = .home
        banner = nil
    }

    func refreshDay() {
        now = Date()
        save.refreshStreak(today: today, yesterday: yesterday)
    }

    func syncPro() {
        if !isPro, case .stacks(let l, _) = session, l != 0, screen == .play { screen = .home }
    }

    func finishOnboarding() {
        pressTick += 1
        onboarded = true
    }

    func setOutfit(_ id: Int) {
        guard id == 0 || isPro else { activeSheet = .paywall; return }
        pressTick += 1
        save.outfit = id
    }

    /// 過去 30 夜（今夜を除く）
    var pastNights: [String] {
        (1...30).map { Days.offset(now, days: -$0, calendar: calendar) }
    }
}
