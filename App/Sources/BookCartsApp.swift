import SwiftUI
import UIKit

@main
struct BookCartsApp: App {
    private let model = Launch.shared

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}

struct RootView: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        ZStack {
            if !model.onboarded {
                OnboardingView().transition(.opacity)
            } else if model.screen == .play {
                PlayView().transition(.opacity)
            } else {
                HomeView().transition(.opacity)
            }
        }
        // シートが出ている間は、下の画面を読み上げ・UI テストの対象から外す
        .accessibilityHidden(model.activeSheet != nil)
        .animation(Launch.isFreshUITest ? nil : .easeOut(duration: 0.25), value: model.screen)
        .transaction { t in
            if Launch.isFreshUITest {
                t.disablesAnimations = true
                t.animation = nil
            }
        }
        .environment(model)
        // 夜の図書館を自前で描くので、ダークに固定する
        .preferredColorScheme(.dark)
        .sheet(item: $model.activeSheet, onDismiss: {
            if model.summary != nil && model.activeSheet == nil { model.resultClosed() }
        }) { sheet in
            SheetContent(sheet: sheet)
                .environment(model)
                .environment(\.locale, Lang.locale)
                .presentationCornerRadius(Theme.radiusL)
                .presentationDetents([.large])
                .preferredColorScheme(.dark)
        }
        // 手応えの表（README）：押す・歩く・台車を押す・滑る・棚へ戻す・ぶつかる・詰み・片付く
        .sensoryFeedback(trigger: model.pressTick) { _, _ in model.hapticsOn ? .selection : nil }
        .sensoryFeedback(trigger: model.pushTick) { _, _ in model.hapticsOn ? .impact(weight: .light, intensity: 0.6) : nil }
        .sensoryFeedback(trigger: model.slideTick) { _, _ in model.hapticsOn ? .impact(weight: .medium, intensity: 0.8) : nil }
        .sensoryFeedback(trigger: model.shelveTick) { _, _ in model.hapticsOn ? .success : nil }
        .sensoryFeedback(trigger: model.bumpTick) { _, _ in model.hapticsOn ? .impact(flexibility: .rigid, intensity: 0.35) : nil }
        .sensoryFeedback(trigger: model.stuckTick) { _, _ in model.hapticsOn ? .error : nil }
        .sensoryFeedback(trigger: model.clearTick) { _, _ in model.hapticsOn ? .impact(weight: .heavy, intensity: 0.9) : nil }
        .modifier(WideOverride(on: Launch.scene == "wide" || Launch.scene == "widehome"))
        .background(Theme.night.ignoresSafeArea())
        .task { await Launch.run(model) }
        .task {
            await model.purchases.load()
            model.syncPro()
        }
        .onAppear { model.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, v in model.reduceMotion = v }
        .onChange(of: scenePhase) { _, phase in
            guard !model.still, !Launch.isDemo, !Launch.isFreshUITest, phase == .active else { return }
            model.refreshDay()
        }
        .environment(\.locale, Lang.locale)
    }
}

/// 撮影の場面 wide だけ、広い画面の並べ方（size class regular）を強制する（Duo の内側は CI で描かれないため）
struct WideOverride: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            GeometryReader { geo in
                let target: CGFloat = 820
                let scale = geo.size.width / target
                content
                    .environment(\.horizontalSizeClass, .regular)
                    .frame(width: target, height: geo.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
            }
        } else {
            content
        }
    }
}

/// 起動の仕方：ふつう・撮影（-screenshotScene <名前>）・デモ（-demo）・UI テスト（-uiTestFresh）。
/// 撮影とデモは見本のデータで動かし、保存されたデータを書き換えない
@MainActor
enum Launch {
    /// 撮る画面の名前。後ろに _ja を付けると日本語で撮る（CI のシミュレータは英語のため）
    static var scene: String? {
        var value = UserDefaults.standard.string(forKey: "screenshotScene") ?? ""
        if value.hasSuffix("_ja") { value = String(value.dropLast(3)) }
        return value.isEmpty || value == "launch" ? nil : value
    }

    static var forcesJapanese: Bool {
        UserDefaults.standard.string(forKey: "screenshotScene")?.hasSuffix("_ja") ?? false
    }

    static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    static var isFreshUITest: Bool { ProcessInfo.processInfo.arguments.contains("-uiTestFresh") }

    static let shared: AppModel = makeModel()

    /// 撮影の日（決まった日にして、毎回同じ部屋になるように）
    static func stageDate() -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 22, minute: 0)) ?? Date()
    }

    static func makeModel() -> AppModel {
        Lang.forcedJapanese = forcesJapanese
        if isFreshUITest {
            // シートの出入りの動きを止める（閉じかけのシートの下で、主なボタンが「押せない」と判定されないように）
            UIView.setAnimationsEnabled(false)
            let model = AppModel(persists: false, now: stageDate())
            model.uiTest = true
            model.soundOn = false
            return model
        }
        guard isDemo || scene != nil else { return AppModel() }
        let model = AppModel(persists: false, now: stageDate())
        model.still = scene != nil
        model.soundOn = isDemo
        let name = scene ?? ""
        model.onboarded = !name.hasPrefix("onboarding")
        model.onboardingPage = name == "onboarding2" ? 1 : (name == "onboarding3" ? 2 : 0)
        if name != "empty" && !name.hasPrefix("onboarding") {
            model.save = sampleSave(model)
        }
        return model
    }

    /// 見本：遊んで 6 夜目くらい。今夜は 1 部屋を終えた
    static func sampleSave(_ model: AppModel) -> SaveData {
        var s = SaveData()
        s.tutorialDone = true
        var rng = SeededRandom(seed: 42)
        for back in (1...6).reversed() {
            let day = Days.offset(model.now, days: -back, calendar: model.calendar)
            let yesterday = Days.offset(model.now, days: -back - 1, calendar: model.calendar)
            for room in Nights.rooms(day: day) where back != 4 {
                let moves = room.par + rng.int(8)
                let r = RoomResult(library: 0, number: room.number, moves: moves, par: room.par, stars: Stars.of(moves: moves, par: room.par), books: room.totalBooks)
                s.record(r)
                s.finishNight(day: day, yesterday: yesterday, result: r)
            }
        }
        if let first = model.tonightRooms.first {
            let r = RoomResult(library: 0, number: first.number, moves: first.par, par: first.par, stars: 3, books: first.totalBooks)
            s.record(r)
            s.finishNight(day: model.today, yesterday: model.yesterday, result: r)
        }
        s.undosTotal = 23
        return s
    }

    /// 最短の道を steps 手まで進める（ヒントと同じ手順）
    static func advance(_ model: AppModel, steps: Int) {
        let dirs = model.history.isEmpty && !model.room.path.isEmpty ? model.room.pathDirs : (Solver.solution(model.room, from: model.floor) ?? [])
        for d in dirs.prefix(steps) {
            model.move(d)
        }
        model.banner = nil
    }

    static func run(_ model: AppModel) async {
        if isDemo {
            await Demo.play(model)
            return
        }
        guard let scene else { return }
        if scene.hasPrefix("onboarding") { return }
        let rooms = model.tonightRooms
        switch scene {
        case "tutorial":
            model.save = SaveData()
            model.begin(.tutorial, room: Nights.tutorial)
        case "play", "wide":
            model.begin(.night(model.today, 1), room: rooms[1])
            advance(model, steps: 5)
        case "slide":
            // 重い台車を押して、滑って止まったところ
            model.begin(.night(model.today, 2), room: rooms[2])
            advance(model, steps: max(1, rooms[2].par / 3))
        case "stuck":
            model.begin(.night(model.today, 1), room: rooms[1])
            stuckLayout(model)
        case "hint":
            model.begin(.night(model.today, 2), room: rooms[2])
            advance(model, steps: 3)
            model.hintDir = Solver.firstStep(model.room, from: model.floor)
            model.banner = trf("ヒント：光った矢印の向きへ（今夜あと %d 回）", "Hint: go the glowing way (%d left tonight)", 2)
        case "result":
            model.begin(.night(model.today, 1), room: rooms[1])
            advance(model, steps: 999)
            model.forcePro = false
        case "night":
            // 今夜の 3 部屋目を片付けたところ（夜の終わり）
            if let second = rooms.dropFirst().first {
                var save = model.save
                save.finishNight(day: model.today, yesterday: model.yesterday, result: RoomResult(library: 0, number: second.number, moves: second.par, par: second.par, stars: 3, books: second.totalBooks))
                model.save = save
            }
            model.begin(.night(model.today, 2), room: rooms[2])
            advance(model, steps: 999)
        case "pro":
            model.forcePro = true
            let room = Library.all[2].rooms[12]
            model.begin(.stacks(2, room.number), room: room)
            advance(model, steps: 4)
        case "stacks": model.activeSheet = .stacks
        case "prostacks":
            model.forcePro = true
            model.stacksLibrary = 1
            model.activeSheet = .stacks
        case "nights": model.activeSheet = .nights
        case "settings": model.activeSheet = .settings
        case "paywall": model.activeSheet = .paywall
        case "howto": model.activeSheet = .howto
        default: break
        }
    }

    /// 詰みの見本：最初の押しで詰む手を探して打つ
    static func stuckLayout(_ model: AppModel) {
        let room = model.room
        for c in room.carts {
            for d in Dir.allCases {
                let stand = room.neighbor(c.pos, Dir(rawValue: (d.rawValue + 2) % 4) ?? .up)
                guard stand >= 0, let path = model.floor.path(to: stand, in: room) else { continue }
                var f = model.floor
                for p in path { f.move(p, in: room) }
                guard case .pushed = f.move(d, in: room), !f.carts.isEmpty, Solver.check(room, f) == .stuck else { continue }
                for p in path { model.move(p) }
                model.move(d)
                model.stuck = true
                model.banner = tr("この並びでは、もう全部は戻せません。「1 手戻す」で戻れます", "This layout can't be finished. Tap Undo to step back")
                return
            }
        }
    }
}

/// デモの再生（YouTube の録画用。人の操作なしで約 18 秒）
/// ホームの見本 → 今夜の部屋 → 重い台車が滑って棚の前で止まり、本が戻ってランプが灯る → 片付いて結果
@MainActor
enum Demo {
    static func play(_ model: AppModel) async {
        func wait(_ s: Double) async { try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }
        model.onboarded = true
        await wait(2.4)
        let room = model.tonightRooms[1]
        model.begin(.night(model.today, 1), room: room)
        await wait(1.2)
        let start = Date()
        for d in room.pathDirs {
            guard Date().timeIntervalSince(start) < 13 else { break }
            model.move(d)
            await wait(0.3)
        }
    }
}
