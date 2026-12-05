import SwiftUI

/// ホーム：今夜の 3 部屋（扉の札）・本館の灯り（片付けた部屋の数だけランプが灯る）・続けた夜・戻した本。
/// 主なボタン「今夜の返本をはじめる」は下に固定
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack {
            Backdrop(library: 0)
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: 20) {
                    VStack(spacing: 16) {
                        header
                        tonightCard
                        Spacer(minLength: 0)
                        startButton
                    }
                    VStack(spacing: 16) {
                        statsRow
                        lampMap
                        menuRow
                        Spacer(minLength: 0)
                    }
                }
                .padding(20)
            } else {
                VStack(spacing: 10) {
                    // 見出しとメニューはスクロールの外に固定する（Duo の外側の画面で、スクロールの中のボタンが「押せない」と判定されたため）
                    header
                    menuRow
                    ScrollView {
                        VStack(spacing: 14) {
                            tonightCard
                            statsRow
                            lampMap
                        }
                        .padding(.bottom, 12)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .safeAreaInset(edge: .bottom) {
                    startButton
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                        .background(Theme.night.opacity(0.94).ignoresSafeArea())
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                SmallCaps(text: tr("閉館後の図書館", "After closing time"))
                Text(tr("よふけの返本", "After Hours"))
                    .font(Theme.title(32))
                    .kerning(-0.5)
                    .foregroundStyle(Theme.cream)
                Text(tr("返却の台車を押して、本を棚へ", "Push the return carts. Shelve the books."))
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.creamSoft)
            }
            Spacer(minLength: 0)
            ZStack {
                ShelfLamp(lit: model.tonight.done, size: 64)
            }
            .frame(width: 70, height: 70)
        }
        .padding(.top, 6)
    }

    private var tonightCard: some View {
        let rooms = model.tonightRooms
        let rec = model.tonight
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(tr("今夜の 3 部屋", "Tonight's three rooms"))
                    .font(Theme.title(19))
                    .foregroundStyle(Theme.cream)
                Spacer()
                Label(trf("%d 夜つづけて", "%d-night streak", model.save.streak), systemImage: "moon.stars.fill")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.brassLight)
            }
            HStack(spacing: 10) {
                ForEach(Array(rooms.enumerated()), id: \.offset) { i, room in
                    door(room, index: i, result: i < rec.results.count ? rec.results[i] : nil, current: i == rec.played)
                }
            }
            Text(rec.done
                 ? tr("今夜はおしまい。明日の夜は、ちがう 3 部屋が待っています", "All done tonight. Three new rooms tomorrow night")
                 : tr("やさしい・ふつう・むずかしいの 3 部屋。むずかしい部屋は、戻す順番で手数が変わります", "Easy, medium, hard. In the hard room, the order you shelve changes everything"))
                .font(Theme.body(12))
                .foregroundStyle(Theme.creamSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).fill(Theme.nightSoft.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).stroke(Theme.brass.opacity(0.35), lineWidth: 1))
    }

    /// 部屋の扉（アーチ形の札に見取り図）
    private func door(_ room: Room, index: Int, result: RoomResult?, current: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack {
                DoorShape().fill(Theme.woodDeep)
                RoomThumb(room: room, dim: result == nil && !current)
                    .padding(.horizontal, 8)
                    .padding(.top, 14)
                    .padding(.bottom, 8)
                    .clipShape(DoorShape())
                DoorShape().stroke(current ? Theme.brassLight : Theme.brass.opacity(0.5), lineWidth: current ? 2 : 1)
                if result != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.glow)
                        .background(Circle().fill(Theme.night))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(4)
                }
            }
            .aspectRatio(0.82, contentMode: .fit)
            Text([tr("やさしい", "Easy"), tr("ふつう", "Medium"), tr("むずかしい", "Hard")][min(index, 2)])
                .font(Theme.label(12))
                .foregroundStyle(current ? Theme.brassLight : Theme.creamSoft)
            StarRow(stars: result?.stars ?? 0, size: 10)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            stat(value: model.save.booksTotal, label: tr("戻した本", "Books shelved"), icon: "books.vertical.fill")
            stat(value: model.save.roomsTotal, label: tr("片付けた部屋", "Rooms tidied"), icon: "door.left.hand.closed")
            stat(value: model.save.starsTotal, label: tr("星", "Stars"), icon: "star.fill")
        }
    }

    private func stat(value: Int, label: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(Theme.brass)
            Text(verbatim: "\(value)").font(Theme.number(22)).foregroundStyle(Theme.cream)
            Text(label).font(Theme.label(11, .medium)).foregroundStyle(Theme.creamSoft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightSoft.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.brass.opacity(0.25), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// 本館の灯り：40 部屋ぶんのランプ。片付けた部屋が灯る
    private var lampMap: some View {
        let rooms = RoomData.rooms(library: 0)
        let lit = model.save.cleared(0)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("本館の灯り", "Lamps of the Main Hall"))
                    .font(Theme.title(17))
                    .foregroundStyle(Theme.cream)
                Spacer()
                Text(verbatim: "\(lit) / \(rooms.count)").font(Theme.number(15)).foregroundStyle(Theme.brassLight)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 10), spacing: 6) {
                ForEach(rooms, id: \.number) { room in
                    ShelfLamp(lit: model.save.stars(library: 0, number: room.number) > 0, size: 28)
                        .frame(height: 28)
                }
            }
            Text(lit == 0
                 ? tr("1 部屋片付けるごとに、本館のランプが 1 つ灯ります", "Each room you tidy lights one lamp in the Main Hall")
                 : tr("灯った部屋は、書架からいつでも遊び直せます", "Lit rooms can be replayed anytime from the stacks"))
                .font(Theme.body(12))
                .foregroundStyle(Theme.creamSoft)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).fill(Theme.nightSoft.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).stroke(Theme.brass.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(trf("本館の灯り %d / %d", "Main Hall lamps %d of %d", lit, rooms.count))
    }

    private var menuRow: some View {
        HStack(spacing: 10) {
            menuButton(tr("書架", "Stacks"), icon: "books.vertical", id: "main.stacks") { model.activeSheet = .stacks }
            menuButton(tr("夜の記録", "Past nights"), icon: "calendar", id: "main.nights") { model.activeSheet = .nights }
            menuButton(tr("設定", "Settings"), icon: "gearshape", id: "main.settings") { model.activeSheet = .settings }
        }
    }

    private func menuButton(_ title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            model.pressTick += 1
            Sound.play(.tap, on: model.soundOn)
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                Text(title).font(Theme.label(12))
            }
            .foregroundStyle(Theme.cream)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightRaise))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.brass.opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var startButton: some View {
        let rec = model.tonight
        let title: String
        if rec.done {
            title = model.isPro ? tr("書架でもっと遊ぶ", "Play more in the stacks") : tr("今夜はおしまい · もっと遊ぶ", "Done tonight · Play more")
        } else if rec.played == 0 {
            title = tr("今夜の返本をはじめる", "Start tonight's returns")
        } else {
            title = trf("つづき（%d / 3 部屋目）", "Continue (room %d of 3)", rec.played + 1)
        }
        return Button { model.startTonight() } label: {
            Label(title, systemImage: "cart.fill")
        }
        .buttonStyle(BrassButtonStyle(prominent: true))
        .accessibilityIdentifier("main.tonight")
    }
}

/// アーチ形の扉
struct DoorShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = rect.width / 2
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(center: CGPoint(x: rect.midX, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
