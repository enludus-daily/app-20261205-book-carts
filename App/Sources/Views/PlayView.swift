import SwiftUI

/// 遊ぶ画面：上に部屋の名前と手数、まん中に部屋、下に「1 手戻す・やり直す」と矢印（下に固定）。
/// 広い画面（Duo の内側・size class regular）では、左に部屋、右に台車の行き先の一覧と残りの手数
struct PlayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack {
            Backdrop(library: model.room.library)
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 10) {
                        topBar
                        bannerView
                        board
                    }
                    VStack(spacing: 14) {
                        DestinationList(detailed: true)
                        controls
                        Spacer(minLength: 0)
                    }
                    .frame(width: 300)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            } else {
                VStack(spacing: 8) {
                    topBar
                    bannerView
                    board
                    DestinationList(detailed: false)
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .safeAreaInset(edge: .bottom) {
                    controls
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                        .background(Theme.night.opacity(0.92).ignoresSafeArea())
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { model.quit() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.nightRaise))
                    .overlay(Circle().stroke(Theme.brass.opacity(0.4), lineWidth: 1))
            }
            .accessibilityLabel(tr("ホームへ戻る", "Back to home"))
            .accessibilityIdentifier("main.quit")
            VStack(alignment: .leading, spacing: 2) {
                SmallCaps(text: Library.all[model.room.library].name)
                Text(model.title)
                    .font(Theme.title(17))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            if model.countsMoves {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(verbatim: "\(model.floor.moves)")
                        .font(Theme.number(24))
                        .foregroundStyle(model.floor.moves > model.room.par ? Theme.creamSoft : Theme.brassLight)
                        .contentTransition(.numericText())
                    Text(trf("手数 · 目安 %d", "moves · par %d", model.room.par))
                        .font(Theme.label(11, .medium))
                        .foregroundStyle(Theme.creamSoft)
                }
                .accessibilityElement(children: .combine)
            } else {
                Label(tr("のんびり", "Relaxed"), systemImage: "cup.and.saucer.fill")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.brassLight)
            }
            Button { model.hint() } label: {
                VStack(spacing: 1) {
                    Image(systemName: "lightbulb.max.fill").font(.system(size: 15, weight: .semibold))
                    Text(verbatim: model.hintsLeft > 9 ? "∞" : "\(model.hintsLeft)").font(Theme.label(10, .bold))
                }
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.brass))
            }
            .accessibilityLabel(tr("ヒント", "Hint"))
            .accessibilityIdentifier("main.hint")
        }
    }

    private var bannerView: some View {
        Text(model.banner ?? " ")
            .font(Theme.body(13))
            .foregroundStyle(model.stuck ? Theme.alert : Theme.cream)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 36)
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous).fill(model.banner == nil ? Color.clear : Theme.nightRaise.opacity(0.9)))
            .animation(model.still || model.uiTest ? nil : .easeOut(duration: 0.2), value: model.banner)
    }

    private var board: some View {
        GeometryReader { box in
            let geo = BoardGeo.fitting(model.room, in: box.size)
            BoardView(geo: geo)
                .saturation(model.stuck ? 0.55 : 1)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { v in
                            let t = v.translation
                            if hypot(t.width, t.height) < 14 {
                                if let i = geo.index(at: v.location) { model.walk(to: i) }
                            } else if abs(t.width) > abs(t.height) {
                                model.move(t.width > 0 ? .right : .left)
                            } else {
                                model.move(t.height > 0 ? .down : .up)
                            }
                        }
                )
                .frame(width: box.size.width, height: box.size.height, alignment: sizeClass == .regular ? .top : .center)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(boardLabel)
                .accessibilityIdentifier("board")
        }
    }

    private var boardLabel: String {
        let left = model.floor.carts.map { $0.genres.map(\.name).joined(separator: tr("と", " and ")) }.joined(separator: tr("、", ", "))
        return trf("部屋。残りの台車：%@。下の矢印で動けます", "Room. Carts left: %@. Use the arrows below to move", left.isEmpty ? tr("なし", "none") : left)
    }

    private var controls: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 10) {
                Button { model.undo() } label: {
                    Label(tr("1 手戻す", "Undo"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(BrassButtonStyle(prominent: model.stuck))
                .accessibilityIdentifier("main.undo")
                Button { model.restart() } label: {
                    Label(tr("やり直す", "Restart"), systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(BrassButtonStyle())
                .accessibilityIdentifier("main.restart")
            }
            .frame(minWidth: 120, maxWidth: .infinity)
            DPad()
        }
    }
}

/// 矢印（押して 1 マス）。スワイプの代わりにも、読み上げでも使える
struct DPad: View {
    @Environment(AppModel.self) private var model
    private let size: CGFloat = 46

    var body: some View {
        VStack(spacing: 4) {
            key(.up)
            HStack(spacing: 4) {
                key(.left)
                Circle().fill(Theme.nightRaise).frame(width: size * 0.6, height: size * 0.6)
                    .overlay(Circle().stroke(Theme.brass.opacity(0.4), lineWidth: 1))
                    .frame(width: size, height: size)
                key(.right)
            }
            key(.down)
        }
    }

    private func key(_ d: Dir) -> some View {
        let glow = model.hintDir == d
        return Button { model.move(d) } label: {
            Image(systemName: ["arrowtriangle.up.fill", "arrowtriangle.right.fill", "arrowtriangle.down.fill", "arrowtriangle.left.fill"][d.rawValue])
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(glow ? Theme.ink : Theme.brassLight)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(glow ? Theme.glow : Theme.nightRaise))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.brass.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel([tr("上へ", "Up"), tr("右へ", "Right"), tr("下へ", "Down"), tr("左へ", "Left")][d.rawValue])
        .accessibilityIdentifier(["pad.up", "pad.right", "pad.down", "pad.left"][d.rawValue])
    }
}

/// 台車の行き先（どの色をどの棚へ。残りの数）
struct DestinationList: View {
    @Environment(AppModel.self) private var model
    let detailed: Bool

    var body: some View {
        let shelves = model.room.shelves
        if detailed {
            VStack(alignment: .leading, spacing: 10) {
                SmallCaps(text: tr("台車の行き先", "Where the carts go"))
                ForEach(model.floor.carts, id: \.id) { cart in
                    HStack(spacing: 10) {
                        CartArt(cart: cart, s: 44).frame(width: 44, height: 50)
                        Image(systemName: "arrow.right").foregroundStyle(Theme.brass)
                        ForEach(cart.genres, id: \.self) { g in genreChip(g, count: nil) }
                        Spacer(minLength: 0)
                        Text(cart.heavy ? tr("重い・滑る", "Heavy · slides") : tr("軽い", "Light"))
                            .font(Theme.label(12))
                            .foregroundStyle(cart.heavy ? Theme.brassLight : Theme.creamSoft)
                    }
                }
                if model.floor.carts.isEmpty {
                    Text(tr("すべて棚へ戻りました", "Everything is back on the shelves"))
                        .font(Theme.body(14)).foregroundStyle(Theme.cream)
                }
                Divider().overlay(Theme.brass.opacity(0.3))
                if model.countsMoves {
                    HStack {
                        Text(tr("目安まで", "Moves to par")).font(Theme.label(13)).foregroundStyle(Theme.creamSoft)
                        Spacer()
                        Text(verbatim: "\(max(0, model.room.par - model.floor.moves))").font(Theme.number(22)).foregroundStyle(Theme.brassLight)
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).fill(Theme.nightSoft.opacity(0.92)))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).stroke(Theme.brass.opacity(0.3), lineWidth: 1))
        } else {
            HStack(spacing: 8) {
                ForEach(shelves, id: \.cell) { s in
                    genreChip(s.genre, count: model.floor.remaining(s.genre))
                }
                Spacer(minLength: 0)
                Text(tr("2 色の台車は滑る", "Two colors = slides"))
                    .font(Theme.label(11, .medium))
                    .foregroundStyle(Theme.creamSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(minHeight: 30)
        }
    }

    private func genreChip(_ g: Genre, count: Int?) -> some View {
        let done = count == 0
        return HStack(spacing: 4) {
            Image(systemName: done ? "checkmark" : g.symbol).font(.system(size: 11, weight: .bold))
            if let count, count > 0 { Text(verbatim: "\(count)").font(Theme.number(12)) }
        }
        .foregroundStyle(done ? Theme.ink : Theme.paper)
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(Capsule().fill(done ? Theme.glow : Theme.genreDeep(g)))
        .overlay(Capsule().stroke(Theme.genre(g), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == nil ? g.name : trf("%@ の棚：残り %d 台", "%@ shelf: %d carts left", g.name, count ?? 0))
    }
}

/// 背景：夜の閲覧室（高い書架の影と、上のアーチ窓の月明かり）。変わらないので 1 回だけ描く
struct Backdrop: View, Equatable {
    let library: Int

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Theme.nightSoft, Theme.night]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            // 奥の高い書架（影）
            let colW: CGFloat = 46
            var x: CGFloat = -10
            var k = 0
            while x < size.width {
                let r = CGRect(x: x, y: size.height * 0.04, width: colW - 6, height: size.height * 0.96)
                ctx.fill(Path(r), with: .color(Color.black.opacity(0.18)))
                var y = r.minY + 30
                while y < r.maxY {
                    ctx.fill(Path(CGRect(x: r.minX, y: y, width: r.width, height: 2)), with: .color(Theme.woodDeep.opacity(0.35)))
                    y += 38 + CGFloat(k % 3) * 4
                }
                x += colW
                k += 1
            }
            // アーチ窓の月明かり
            let wx = size.width * 0.72, ww: CGFloat = 70
            var arch = Path()
            arch.move(to: CGPoint(x: wx, y: 120))
            arch.addLine(to: CGPoint(x: wx, y: 40))
            arch.addArc(center: CGPoint(x: wx + ww / 2, y: 40), radius: ww / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            arch.addLine(to: CGPoint(x: wx + ww, y: 120))
            arch.closeSubpath()
            ctx.fill(arch, with: .color(Theme.moon.opacity(0.10)))
            ctx.fill(Path(ellipseIn: CGRect(x: wx + ww * 0.55, y: 18, width: 16, height: 16)), with: .color(Theme.moon.opacity(0.35)))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
