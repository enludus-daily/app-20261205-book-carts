import StoreKit
import SwiftUI

struct SheetContent: View {
    let sheet: SheetKind
    var body: some View {
        ZStack {
            Theme.nightSoft.ignoresSafeArea()
            switch sheet {
            case .result: ResultSheet()
            case .stacks: StacksSheet()
            case .nights: NightsSheet()
            case .settings: SettingsSheet()
            case .paywall: PaywallSheet()
            case .howto: HowtoSheet()
            }
        }
    }
}

/// シートの見出しと閉じる
struct SheetHeader: View {
    @Environment(AppModel.self) private var model
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.title(24)).foregroundStyle(Theme.cream)
                if let detail { Text(detail).font(Theme.body(13)).foregroundStyle(Theme.creamSoft) }
            }
            Spacer()
            Button { model.activeSheet = nil } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.cream)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.nightRaise))
                    .overlay(Circle().stroke(Theme.brass.opacity(0.4), lineWidth: 1))
            }
            .accessibilityLabel(tr("閉じる", "Close"))
            .accessibilityIdentifier("main.close")
        }
    }
}

/// 暗い地の札
struct Plate<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.brass.opacity(0.3), lineWidth: 1))
    }
}

// MARK: - 結果

struct ResultSheet: View {
    @Environment(AppModel.self) private var model
    @State private var lampsOff = 0

    var body: some View {
        if let s = model.summary {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 14) {
                        heading(s)
                        shelfArt(s)
                        numbers(s)
                        nightProgress(s)
                        if !model.isPro { proCard }
                    }
                    .padding(20)
                }
                .scrollBounceBehavior(.basedOnSize)
                buttons(s)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
        } else {
            Color.clear
        }
    }

    private func heading(_ s: Summary) -> some View {
        VStack(spacing: 6) {
            SmallCaps(text: s.nightDone ? tr("今夜の返本おしまい", "Tonight's returns: done") : tr("部屋が片付きました", "Room tidied"))
            Text(headline(s))
                .font(Theme.title(28))
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
            if model.countsMoves { StarRow(stars: s.stars, size: 22) }
        }
        .padding(.top, 8)
    }

    private func headline(_ s: Summary) -> String {
        if !model.countsMoves { return tr("のんびり、片付きました", "Tidied, at your own pace") }
        switch s.stars {
        case 3: return tr("最短の手数で、ぴったり", "Perfect: par or better")
        case 2: return tr("あと少しで最短", "Close to par")
        default: return tr("片付いた。次は順番を変えてみよう", "Tidied. Try a different order next time")
        }
    }

    /// 戻った本が並ぶ棚（戻した数だけ背表紙が灯る）
    private func shelfArt(_ s: Summary) -> some View {
        let genres = s.room.shelves.map(\.genre)
        return HStack(spacing: 8) {
            ForEach(genres, id: \.self) { g in
                VStack(spacing: 4) {
                    ShelfLamp(lit: true, size: 34)
                    ShelfFront(genre: g).frame(height: 64)
                    Image(systemName: g.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.genre(g))
                    Text(g.name).font(Theme.label(11)).foregroundStyle(Theme.creamSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).fill(Theme.carpetDeep))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).stroke(Theme.brass.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trf("%d 冊が棚へ戻りました", "%d books back on the shelves", s.books))
    }

    private func numbers(_ s: Summary) -> some View {
        HStack(spacing: 10) {
            if model.countsMoves {
                cell(value: "\(s.moves)", label: tr("手数", "Moves"))
                cell(value: "\(s.room.par)", label: tr("目安（最短）", "Par (best)"))
            }
            cell(value: "\(s.books)", label: tr("戻した本", "Books shelved"))
            cell(value: "\(s.undos)", label: tr("戻した手", "Undos"))
        }
    }

    private func cell(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: value).font(Theme.number(22)).foregroundStyle(Theme.cream)
            Text(label).font(Theme.label(11, .medium)).foregroundStyle(Theme.creamSoft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
        .accessibilityElement(children: .combine)
    }

    /// 今夜の進み（3 つのランプ）。夜が終わると、館の灯りが 1 つずつ消えていく
    @ViewBuilder private func nightProgress(_ s: Summary) -> some View {
        switch s.kind {
        case .night, .past:
            let played = s.nightDone ? 3 : s.nightIndex + 1
            Plate {
                VStack(spacing: 10) {
                    HStack(spacing: 18) {
                        ForEach(0..<3, id: \.self) { k in
                            VStack(spacing: 2) {
                                ShelfLamp(lit: k < played && !(s.nightDone && k < lampsOff), size: 40)
                                Text([tr("やさしい", "Easy"), tr("ふつう", "Medium"), tr("むずかしい", "Hard")][k]).font(Theme.label(11)).foregroundStyle(Theme.creamSoft)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    if s.nightDone {
                        Text(trf("館の灯りを消して、おやすみなさい。%d 夜つづけています", "Lights out. Good night. %d-night streak", s.streak))
                            .font(Theme.label(14)).foregroundStyle(Theme.cream).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                        Text(tr("明日の夜は、ちがう 3 部屋に台車が待っています", "Tomorrow night, three new rooms of carts await"))
                            .font(Theme.body(12)).foregroundStyle(Theme.creamSoft).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    } else {
                        Text(trf("今夜 %d / 3 部屋", "Tonight: %d of 3 rooms", played))
                            .font(Theme.label(13)).foregroundStyle(Theme.creamSoft)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .task {
                guard s.nightDone, !model.still, !model.uiTest, !model.reduceMotion else { return }
                for k in 1...3 {
                    try? await Task.sleep(for: .milliseconds(700))
                    withAnimation(.easeOut(duration: 0.4)) { lampsOff = k }
                }
            }
        default:
            EmptyView()
        }
    }

    private var proCard: some View {
        Button { model.activeSheet = .paywall } label: {
            HStack(spacing: 12) {
                Image(systemName: "building.columns.fill").font(.system(size: 22)).foregroundStyle(Theme.brassLight)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("もっと部屋を：港・塔・バスの 3 館", "More rooms: Harbor, Tower, Bookmobile"))
                        .font(Theme.label(14)).foregroundStyle(Theme.cream)
                    Text(tr("Pro で 100 部屋・過去 30 夜・司書の服", "Pro: 100 rooms, 30 past nights, outfits"))
                        .font(Theme.body(12)).foregroundStyle(Theme.creamSoft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.brass)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.brass.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("result.pro")
    }

    private func buttons(_ s: Summary) -> some View {
        let nextTitle: String
        switch s.kind {
        case .night, .tutorial:
            nextTitle = model.tonight.done ? tr("ホームへ", "Home") : tr("次の部屋へ", "Next room")
        case .past:
            nextTitle = s.nightDone ? tr("ホームへ", "Home") : tr("次の部屋へ", "Next room")
        case .stacks:
            nextTitle = tr("次の部屋へ", "Next room")
        }
        return Button { model.next() } label: { Text(nextTitle) }
            .buttonStyle(BrassButtonStyle(prominent: true))
            .accessibilityIdentifier("main.next")
    }
}

// MARK: - 書架（部屋の一覧）

struct StacksSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            SheetHeader(title: tr("書架", "Stacks"), detail: tr("片付けた部屋は、いつでも遊び直せます", "Replay any room you've tidied"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Library.all) { lib in
                        Button { model.stacksLibrary = lib.id } label: {
                            HStack(spacing: 4) {
                                if lib.pro && !model.isPro { Image(systemName: "lock.fill").font(.system(size: 10)) }
                                Text(lib.name).font(Theme.label(13))
                            }
                            .foregroundStyle(model.stacksLibrary == lib.id ? Theme.ink : Theme.cream)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(Capsule().fill(model.stacksLibrary == lib.id ? Theme.brass : Theme.nightRaise))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            let lib = Library.all[min(model.stacksLibrary, Library.all.count - 1)]
            Text(trf("%@ · %d 部屋 · 片付けた %d", "%@ · %d rooms · %d tidied", lib.note, lib.rooms.count, model.save.cleared(lib.id)))
                .font(Theme.body(12)).foregroundStyle(Theme.creamSoft)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(lib.rooms, id: \.number) { room in
                        roomTile(room)
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .padding(20)
    }

    private func roomTile(_ room: Room) -> some View {
        let open = model.canOpen(room)
        let stars = model.save.stars(library: room.library, number: room.number)
        return Button { model.startStacks(room) } label: {
            VStack(spacing: 4) {
                RoomThumb(room: room, dim: !open)
                    .frame(height: 70)
                    .overlay {
                        if !open {
                            Image(systemName: room.library == 0 ? "moon.zzz.fill" : "lock.fill")
                                .font(.system(size: 16)).foregroundStyle(Theme.cream)
                        }
                    }
                Text(trf("%d 号室", "Room %d", room.number + 1)).font(Theme.label(12)).foregroundStyle(Theme.cream)
                StarRow(stars: stars, size: 9)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(stars > 0 ? Theme.brass.opacity(0.6) : Theme.brass.opacity(0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(trf("%d 号室、星 %d", "Room %d, %d stars", room.number + 1, stars))
    }
}

// MARK: - 過去の夜（Pro）

struct NightsSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetHeader(title: tr("夜の記録", "Past nights"), detail: model.isPro ? tr("過去 30 夜の 3 部屋を、あとから遊べます", "Play the last 30 nights' rooms") : tr("記録は無料。過去の夜を遊ぶのは Pro", "History is free. Playing past nights is Pro"))
            HStack(spacing: 10) {
                summaryCell("\(model.save.streak)", tr("つづけた夜", "Streak"))
                summaryCell("\(model.save.bestStreak)", tr("いちばん長く", "Best"))
                summaryCell("\(model.save.nights.values.filter(\.done).count)", tr("終えた夜", "Nights done"))
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(model.pastNights, id: \.self) { day in
                        nightRow(day)
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .padding(20)
    }

    private func summaryCell(_ v: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: v).font(Theme.number(22)).foregroundStyle(Theme.cream)
            Text(label).font(Theme.label(11, .medium)).foregroundStyle(Theme.creamSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
    }

    private func nightRow(_ day: String) -> some View {
        let rec = model.save.nights[day]
        return Button { model.startPast(day) } label: {
            HStack(spacing: 12) {
                Text(verbatim: String(day.suffix(5)).replacingOccurrences(of: "-", with: "/"))
                    .font(Theme.number(16)).foregroundStyle(Theme.cream).frame(width: 56, alignment: .leading)
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { k in
                        ShelfLamp(lit: (rec?.played ?? 0) > k, size: 26)
                    }
                }
                Spacer()
                if let rec, rec.played > 0 {
                    Text(trf("星 %d", "%d ★", rec.stars)).font(Theme.label(13)).foregroundStyle(Theme.star)
                } else {
                    Text(tr("まだ", "Not played")).font(Theme.label(12)).foregroundStyle(Theme.creamSoft)
                }
                Image(systemName: model.isPro ? "chevron.right" : "lock.fill").font(.system(size: 12)).foregroundStyle(Theme.brass)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 設定

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            SheetHeader(title: tr("設定", "Settings"))
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Plate {
                        VStack(spacing: 6) {
                            Toggle(tr("効果音", "Sound effects"), isOn: $model.soundOn)
                            Toggle(tr("振動", "Haptics"), isOn: $model.hapticsOn)
                            Toggle(isOn: Binding(get: { model.relaxed && model.isPro }, set: { v in
                                if model.isPro { model.relaxed = v } else { model.activeSheet = .paywall }
                            })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tr("のんびり（手数を数えない）", "Relaxed (no move count)"))
                                    Text(model.isPro ? tr("星の代わりに、片付いたことだけ残します", "Keeps only that you tidied, no stars") : tr("Pro で使えます", "Available with Pro"))
                                        .font(Theme.body(12)).foregroundStyle(Theme.creamSoft)
                                }
                            }
                        }
                        .font(Theme.label(15, .medium))
                        .foregroundStyle(Theme.cream)
                        .tint(Theme.brass)
                    }
                    SmallCaps(text: tr("司書の服", "Librarian's outfit"))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Outfit.all) { o in
                                Button { model.setOutfit(o.id) } label: {
                                    VStack(spacing: 4) {
                                        LibrarianArt(facing: .down, outfit: o).frame(width: 48, height: 66)
                                        Text(o.name).font(Theme.label(10)).foregroundStyle(Theme.cream).lineLimit(2).multilineTextAlignment(.center)
                                        if o.id != 0 && !model.isPro { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Theme.brass) }
                                    }
                                    .frame(width: 84, height: 120)
                                    .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
                                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(model.save.outfit == o.id ? Theme.brassLight : Theme.brass.opacity(0.25), lineWidth: model.save.outfit == o.id ? 2 : 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Button { model.activeSheet = .howto } label: { Label(tr("遊び方", "How to play"), systemImage: "questionmark.circle") }
                        .buttonStyle(BrassButtonStyle())
                    Button { model.activeSheet = .paywall } label: { Label(model.isPro ? tr("Pro（購入済み）", "Pro (purchased)") : tr("Pro を見る", "See Pro"), systemImage: "building.columns") }
                        .buttonStyle(BrassButtonStyle())
                        .accessibilityIdentifier("main.seePro")
                    Text(tr("記録はこの端末の中だけに保存します。集めて送ることはありません。", "Your progress stays on this device. Nothing is collected or sent."))
                        .font(Theme.body(12)).foregroundStyle(Theme.creamSoft)
                }
                .padding(.bottom, 20)
            }
        }
        .padding(20)
    }
}

// MARK: - Pro

struct PaywallSheet: View {
    @Environment(AppModel.self) private var model
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetHeader(title: tr("よふけの返本 Pro", "After Hours Pro"), detail: tr("1 回の買い切り。広告もサブスクもありません", "One purchase. No ads, no subscription"))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    perk(AnyView(libraryArt), tr("部屋が 40 → 100（3 館が増える）", "40 → 100 rooms in 3 new libraries"), tr("港の図書館・塔の書庫・移動図書館のバス。どの部屋も必ず片付く", "Harbor Library, Tower Stacks, the Bookmobile. Every room is solvable"))
                    perk(AnyView(calendarArt), tr("過去 30 夜の 3 部屋", "The last 30 nights"), tr("忙しかった夜のぶんも、あとから遊べる", "Catch up on nights you missed"))
                    perk(AnyView(LibrarianArt(facing: .down, outfit: Outfit.all[2])), tr("司書の服 4 着", "4 librarian outfits"), tr("えんじのベスト・紺の上着・からし色・夜明けの外套", "Maroon vest, navy jacket, mustard, dawn coat"))
                    perk(AnyView(Image(systemName: "cup.and.saucer.fill").font(.system(size: 26)).foregroundStyle(Theme.brassLight)), tr("のんびりモードとヒント無制限（書架）", "Relaxed mode + unlimited hints in the stacks"), tr("手数を数えずに、ゆっくり片付ける夜もある", "Some nights, you just want to tidy slowly"))
                    Text(tr("今夜の 3 部屋・続けた夜・本館の灯り・片付けた部屋の遊び直しは、ずっと無料です。", "Tonight's three rooms, your streak, the Main Hall lamps and replays stay free forever."))
                        .font(Theme.body(12)).foregroundStyle(Theme.creamSoft)
                }
            }
            if let message { Text(message).font(Theme.body(13)).foregroundStyle(Theme.brassLight) }
            buyButton
            Button(tr("購入を復元", "Restore purchases")) {
                Task {
                    busy = true
                    await model.purchases.restore()
                    model.syncPro()
                    busy = false
                    message = model.isPro ? tr("復元しました", "Restored") : tr("復元できる購入はありませんでした", "No purchases to restore")
                }
            }
            .font(Theme.label(14))
            .foregroundStyle(Theme.cream)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("paywall.restore")
        }
        .padding(20)
    }

    @ViewBuilder private var buyButton: some View {
        if model.isPro {
            Text(tr("Pro をお使いいただき、ありがとうございます", "Thanks for supporting After Hours"))
                .font(Theme.label(15)).foregroundStyle(Theme.brassLight).frame(maxWidth: .infinity)
        } else if let product = model.purchases.products.first {
            Button {
                Task {
                    busy = true
                    let r = await model.purchases.purchase(product)
                    busy = false
                    switch r {
                    case .purchased: message = tr("ありがとうございます！", "Thank you!"); model.syncPro()
                    case .pending: message = tr("承認を待っています", "Waiting for approval")
                    case .failed: message = tr("購入できませんでした。時間をおいてもう一度", "Purchase failed. Please try again later")
                    case .cancelled: break
                    }
                }
            } label: {
                Text(trf("%@ で Pro にする", "Get Pro for %@", product.displayPrice))
            }
            .buttonStyle(BrassButtonStyle(prominent: true))
            .disabled(busy)
            .accessibilityIdentifier("paywall.buy")
        } else {
            VStack(spacing: 4) {
                Text(model.purchases.loadState == .loading ? tr("読み込み中…", "Loading…") : tr("いまは購入できません", "Purchases aren't available right now"))
                    .font(Theme.label(14)).foregroundStyle(Theme.cream)
                Text(tr("通信のよい所で、あとで開き直してください。今夜の 3 部屋はそのまま遊べます", "Try again later with a connection. Tonight's rooms are still free to play"))
                    .font(Theme.body(12)).foregroundStyle(Theme.creamSoft).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
        }
    }

    private var libraryArt: some View {
        HStack(spacing: 3) {
            ForEach(1..<4, id: \.self) { lib in
                RoundedRectangle(cornerRadius: 3).fill(Theme.carpet(lib).0)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.brass.opacity(0.6), lineWidth: 1))
            }
        }
        .padding(.vertical, 6)
    }

    private var calendarArt: some View {
        Canvas { ctx, size in
            for k in 0..<12 {
                let x = CGFloat(k % 4) * size.width / 4 + 3, y = CGFloat(k / 4) * size.height / 3 + 3
                let r = CGRect(x: x, y: y, width: size.width / 4 - 6, height: size.height / 3 - 6)
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(k % 3 == 0 ? Theme.glow.opacity(0.8) : Theme.nightSoft))
            }
        }
    }

    private func perk(_ art: AnyView, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            art.frame(width: 56, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.label(14)).foregroundStyle(Theme.cream).fixedSize(horizontal: false, vertical: true)
                Text(detail).font(Theme.body(12)).foregroundStyle(Theme.creamSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.brass.opacity(0.3), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 遊び方

struct HowtoSheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetHeader(title: tr("遊び方", "How to play"))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    row("hand.draw", tr("スワイプか矢印で 1 マス歩く。床をタップすると、そこまで歩く", "Swipe or tap an arrow to step. Tap the floor to walk there"))
                    row("cart", tr("台車は押せるけど、引けない。角に押し込むと動かせなくなる", "Carts push but never pull. Corners are traps"))
                    row("books.vertical", tr("同じ色の棚の前で止まると、その色の本が棚へ戻る", "Stop in front of the matching shelf to return those books"))
                    row("wind", tr("2 色積んだ台車は重く、止まるまで滑る。1 色下ろすと軽くなる", "Two-color carts are heavy and slide. Shelve one color to lighten them"))
                    row("arrow.uturn.backward", tr("1 手戻す・やり直すは何回でも。詰んだら、そう教えます", "Undo and restart are unlimited. We'll tell you when it's stuck"))
                    row("star", tr("最短の手数（目安）以内で ★3、1.3 倍以内で ★2", "★3 at par, ★2 within 1.3× par"))
                    row("moon.stars", tr("毎夜 3 部屋。3 部屋終えると、続けた夜が 1 つ増える", "Three rooms a night. Finish them to grow your streak"))
                }
            }
        }
        .padding(20)
    }

    private func row(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Theme.brass).frame(width: 28)
            Text(text).font(Theme.body(15)).foregroundStyle(Theme.cream).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
    }
}
