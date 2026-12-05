import SwiftUI

/// ななめ上から見た部屋の寸法。床のマスは縦に少しつぶし、壁（書架）は高さを持つ
struct BoardGeo: Equatable {
    let w: Int
    let h: Int
    /// マスの幅
    let s: CGFloat
    /// 床のマスの高さ（ななめに見るので幅より低い）
    var t: CGFloat { s * 0.74 }
    /// 書架の高さ
    var wallH: CGFloat { s * 0.72 }
    var size: CGSize { CGSize(width: CGFloat(w) * s, height: wallH + CGFloat(h) * t) }

    init(w: Int, h: Int, s: CGFloat) {
        self.w = w
        self.h = h
        self.s = s
    }

    /// 横幅と高さに収まるマスの幅
    static func fitting(_ room: Room, in size: CGSize) -> BoardGeo {
        let byW = size.width / CGFloat(room.w)
        let byH = size.height / (0.72 + CGFloat(room.h) * 0.74)
        return BoardGeo(w: room.w, h: room.h, s: max(20, floor(min(byW, byH))))
    }

    func cell(_ i: Int) -> CGRect {
        CGRect(x: CGFloat(i % w) * s, y: wallH + CGFloat(i / w) * t, width: s, height: t)
    }

    func center(_ i: Int) -> CGPoint {
        let r = cell(i)
        return CGPoint(x: r.midX, y: r.midY)
    }

    func index(at p: CGPoint) -> Int? {
        let col = Int(floor(p.x / s))
        let row = Int(floor((p.y - wallH) / t))
        guard col >= 0, row >= 0, col < w, row < h else { return nil }
        return row * w + col
    }
}

/// 部屋の盤（床・書架・台車・司書・ランプ）。動くのは台車と司書だけで、床と書架は変わったときだけ描く
struct BoardView: View {
    @Environment(AppModel.self) private var model
    let geo: BoardGeo

    var body: some View {
        let room = model.room
        let floor = model.floor
        ZStack(alignment: .topLeading) {
            FloorLayer(room: room, geo: geo)
                .equatable()
                .zIndex(-2)
            LampGlowLayer(room: room, geo: geo, lit: litGenres(floor), clearing: model.clearing)
                .zIndex(-1)
            ForEach(0..<room.h, id: \.self) { row in
                WallRow(room: room, geo: geo, row: row)
                    .equatable()
                    .zIndex(Double(row))
            }
            ForEach(room.shelves, id: \.cell) { shelf in
                ShelfLamp(lit: floor.remaining(shelf.genre) == 0 || model.clearing, size: geo.s * 0.62)
                    .position(x: geo.center(shelf.cell).x + geo.s * 0.22, y: geo.cell(shelf.cell).minY - geo.wallH - geo.s * 0.24)
                    .zIndex(Double(room.y(shelf.cell)) - 0.9)
            }
            ForEach(floor.carts, id: \.id) { cart in
                CartArt(cart: cart, s: geo.s, stuck: model.stuck)
                    .frame(width: geo.s, height: geo.s * 1.15)
                    .position(x: geo.center(cart.pos).x, y: geo.cell(cart.pos).maxY - geo.s * 0.6)
                    .zIndex(Double(room.y(cart.pos)) + 0.5)
                    .transition(.asymmetric(insertion: .identity, removal: .scale(scale: 0.4).combined(with: .opacity)))
            }
            LibrarianArt(facing: floor.facing, outfit: Outfit.all[min(model.save.outfit, Outfit.all.count - 1)])
                .frame(width: geo.s * 0.8, height: geo.s * 1.1)
                .position(x: geo.center(floor.player).x, y: geo.cell(floor.player).maxY - geo.s * 0.58)
                .zIndex(Double(room.y(floor.player)) + 0.6)
            if let d = model.hintDir {
                HintArrow(dir: d)
                    .frame(width: geo.s * 0.7, height: geo.s * 0.7)
                    .position(hintPoint(d, floor: floor))
                    .zIndex(100)
            }
            if let c = model.shelvedCell {
                ShelveBurst(color: Theme.glow)
                    .frame(width: geo.s * 1.6, height: geo.s * 1.6)
                    .position(geo.center(c))
                    .zIndex(99)
                    .id(c)
            }
        }
        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
    }

    private func litGenres(_ floor: Floor) -> Set<Int> {
        Set(model.room.shelves.filter { floor.remaining($0.genre) == 0 }.map(\.cell))
    }

    private func hintPoint(_ d: Dir, floor: Floor) -> CGPoint {
        let c = geo.center(floor.player)
        return CGPoint(x: c.x + CGFloat(d.dx) * geo.s * 0.62, y: c.y + CGFloat(d.dy) * geo.t * 0.7 - geo.s * 0.2)
    }
}

/// 床：絨毯の菱形の模様・窓からの月明かり・棚の前の敷物
struct FloorLayer: View, Equatable {
    let room: Room
    let geo: BoardGeo

    var body: some View {
        let (carpet, deep, line) = Theme.carpet(room.library)
        Canvas { ctx, size in
            let s = geo.s
            for i in 0..<room.cellCount where !room.isWall(i) {
                let r = geo.cell(i).insetBy(dx: -0.5, dy: -0.5)
                let checker = (room.x(i) + room.y(i)) % 2 == 0
                ctx.fill(Path(r), with: .color(checker ? carpet : deep))
                // 菱形の織り模様
                var p = Path()
                p.move(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.18))
                p.addLine(to: CGPoint(x: r.maxX - s * 0.18, y: r.midY))
                p.addLine(to: CGPoint(x: r.midX, y: r.maxY - r.height * 0.18))
                p.addLine(to: CGPoint(x: r.minX + s * 0.18, y: r.midY))
                p.closeSubpath()
                ctx.stroke(p, with: .color(line), lineWidth: max(1, s * 0.03))
            }
            // 棚の前の敷物（その色の細い縁取り）
            for shelf in room.shelves {
                let r = geo.cell(shelf.cell).insetBy(dx: s * 0.1, dy: geo.t * 0.12)
                let rug = Path(roundedRect: r, cornerRadius: s * 0.08)
                ctx.fill(rug, with: .color(Theme.genre(shelf.genre).opacity(0.28)))
                ctx.stroke(rug, with: .color(Theme.genre(shelf.genre).opacity(0.85)), style: StrokeStyle(lineWidth: max(1.5, s * 0.05), dash: [s * 0.12, s * 0.08]))
            }
            // 窓からの月明かり（左上から右下へ、ななめの光の帯）
            for k in 0..<2 {
                let x0 = size.width * (0.12 + CGFloat(k) * 0.26)
                var beam = Path()
                beam.move(to: CGPoint(x: x0, y: geo.wallH))
                beam.addLine(to: CGPoint(x: x0 + s * 1.1, y: geo.wallH))
                beam.addLine(to: CGPoint(x: x0 + s * 1.1 + size.height * 0.55, y: size.height))
                beam.addLine(to: CGPoint(x: x0 + size.height * 0.55, y: size.height))
                beam.closeSubpath()
                ctx.fill(beam, with: .linearGradient(Gradient(colors: [Theme.moon.opacity(0.16), Theme.moon.opacity(0.0)]),
                                                     startPoint: CGPoint(x: x0, y: geo.wallH), endPoint: CGPoint(x: x0 + size.height * 0.4, y: size.height)))
            }
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .allowsHitTesting(false)
    }
}

/// 1 列ぶんの書架（上の面と、手前の面）。棚の前のマスの上にある書架は、その色の本が並ぶ棚になる
struct WallRow: View, Equatable {
    let room: Room
    let geo: BoardGeo
    let row: Int

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                let s = geo.s
                for col in 0..<room.w {
                    let i = row * room.w + col
                    guard room.isWall(i), touchesFloor(i) else { continue }
                    let foot = geo.cell(i)
                    let top = foot.offsetBy(dx: 0, dy: -geo.wallH)
                    let below = row + 1 < room.h ? i + room.w : -1
                    let facesFloor = below >= 0 && !room.isWall(below)
                    // 上の面（書架の天板）。部屋に面していない外の壁は暗くして、部屋の形を読みやすくする
                    ctx.fill(Path(top), with: .color(facesFloor ? Theme.woodTop : Color(hex: 0x33221A)))
                    ctx.stroke(Path(top.insetBy(dx: 0.5, dy: 0.5)), with: .color(Theme.woodDeep.opacity(0.6)), lineWidth: 1)
                    ctx.fill(Path(CGRect(x: top.minX, y: top.minY, width: top.width, height: max(1, s * 0.04))), with: .color(Theme.woodEdge.opacity(0.7)))
                    // 手前の面
                    let face = CGRect(x: foot.minX, y: foot.maxY - geo.wallH, width: s, height: geo.wallH)
                    guard facesFloor else {
                        ctx.fill(Path(face), with: .color(Theme.woodDeep))
                        continue
                    }
                    ctx.fill(Path(face), with: .color(Theme.wood))
                    let genre = Genre.from(mask: room.goals[below]).first
                    drawShelf(&ctx, face: face, genre: genre, seed: i)
                }
            }
            ForEach(plates, id: \.cell) { plate in
                Image(systemName: plate.genre.symbol)
                    .font(.system(size: geo.s * 0.2, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: geo.s * 0.34, height: geo.s * 0.26)
                    .background(RoundedRectangle(cornerRadius: 2).fill(Theme.brassLight))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Theme.brassDeep, lineWidth: 1))
                    .position(x: geo.center(plate.cell).x, y: geo.cell(plate.cell).minY - geo.wallH * 0.5)
            }
        }
        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// 床に（ななめも含めて）接する壁だけ描く。外の何もない所は夜の地のまま
    private func touchesFloor(_ i: Int) -> Bool {
        let x = room.x(i), y = room.y(i)
        for dy in -1...1 {
            for dx in -1...1 where dx != 0 || dy != 0 {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < room.w, ny < room.h else { continue }
                if !room.isWall(ny * room.w + nx) { return true }
            }
        }
        return false
    }

    private var plates: [ShelfSpot] {
        room.shelves.filter { room.y($0.cell) - 1 == row }
    }

    /// 書架の手前の面：2 段の棚に背表紙。ジャンルの棚はその色、ほかは落ち着いた色
    private func drawShelf(_ ctx: inout GraphicsContext, face: CGRect, genre: Genre?, seed: Int) {
        let s = geo.s
        let inner = face.insetBy(dx: s * 0.07, dy: s * 0.05)
        ctx.fill(Path(inner), with: .color(Theme.woodDeep))
        let tiers = 2
        let tierH = inner.height / CGFloat(tiers)
        var rng = SeededRandom(seed: UInt64(seed * 31 + 7))
        let muted: [Color] = [Color(hex: 0x6B5A48), Color(hex: 0x4E5B4C), Color(hex: 0x7A6A55), Color(hex: 0x5A4A5E), Color(hex: 0x8A7A62)]
        for k in 0..<tiers {
            let y0 = inner.minY + CGFloat(k) * tierH
            var x = inner.minX + 1
            while x < inner.maxX - 2 {
                let bw = s * (0.07 + rng.double() * 0.05)
                let bh = tierH * (0.62 + rng.double() * 0.3)
                let color: Color
                if let genre {
                    color = rng.int(4) == 0 ? Theme.genreDeep(genre) : Theme.genre(genre)
                } else {
                    color = muted[rng.int(muted.count)]
                }
                let r = CGRect(x: x, y: y0 + tierH - bh - 1, width: min(bw, inner.maxX - 1 - x), height: bh)
                ctx.fill(Path(r), with: .color(color))
                if genre != nil {
                    ctx.fill(Path(CGRect(x: r.minX, y: r.minY + bh * 0.2, width: r.width, height: max(1, s * 0.02))), with: .color(Theme.brassLight.opacity(0.7)))
                }
                x += bw + 1
            }
            // 棚板
            ctx.fill(Path(CGRect(x: face.minX, y: y0 + tierH - 1, width: face.width, height: max(2, s * 0.05))), with: .color(Theme.woodEdge))
        }
        if genre != nil {
            ctx.stroke(Path(face.insetBy(dx: 1, dy: 1)), with: .color(Theme.brass.opacity(0.8)), lineWidth: max(1, s * 0.03))
        }
    }
}

/// 灯ったランプの光（床に落ちる丸い光）。片付くと館じゅうが暖かくなる
struct LampGlowLayer: View {
    let room: Room
    let geo: BoardGeo
    let lit: Set<Int>
    let clearing: Bool

    var body: some View {
        Canvas { ctx, size in
            for shelf in room.shelves where lit.contains(shelf.cell) || clearing {
                let c = geo.center(shelf.cell)
                let r = geo.s * 1.6
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.75, width: r * 2, height: r * 1.5)),
                         with: .radialGradient(Gradient(colors: [Theme.glow.opacity(0.42), Theme.glow.opacity(0)]), center: c, startRadius: 0, endRadius: r))
            }
            if clearing {
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.glow.opacity(0.08)))
            }
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.5), value: lit)
    }
}

/// 緑のガラスの読書ランプ（真鍮の脚）
struct ShelfLamp: View {
    let lit: Bool
    let size: CGFloat

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width, h = sz.height
            if lit {
                ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.2, y: h * 0.1, width: w * 1.4, height: h * 1.1)),
                         with: .radialGradient(Gradient(colors: [Theme.glow.opacity(0.55), Theme.glow.opacity(0)]), center: CGPoint(x: w / 2, y: h * 0.6), startRadius: 0, endRadius: w * 0.7))
            }
            // 脚と台
            ctx.fill(Path(CGRect(x: w * 0.46, y: h * 0.45, width: w * 0.08, height: h * 0.4)), with: .color(Theme.brass))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.26, y: h * 0.8, width: w * 0.48, height: h * 0.14)), with: .color(Theme.brassDeep))
            // かさ（半円）
            var shade = Path()
            shade.move(to: CGPoint(x: w * 0.12, y: h * 0.5))
            shade.addQuadCurve(to: CGPoint(x: w * 0.88, y: h * 0.5), control: CGPoint(x: w * 0.5, y: h * 0.02))
            shade.closeSubpath()
            ctx.fill(shade, with: .color(lit ? Theme.lampGlassLit : Theme.lampGlass.opacity(0.75)))
            ctx.stroke(shade, with: .color(Theme.brassDeep), lineWidth: 1)
            if lit {
                ctx.fill(Path(CGRect(x: w * 0.16, y: h * 0.48, width: w * 0.68, height: h * 0.05)), with: .color(Theme.glow))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 返却の台車：木の台と真鍮の取っ手、車輪 4 つ。1 色ごとに 1 段の本。2 段（重い）は止まるまで滑る
struct CartArt: View {
    let cart: Cart
    let s: CGFloat
    var stuck = false

    var body: some View {
        let genres = cart.genres
        ZStack {
            Canvas { ctx, size in
                let w = size.width, h = size.height
                // 影
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.1, y: h * 0.82, width: w * 0.8, height: h * 0.14)), with: .color(Color.black.opacity(0.35)))
                // 車輪
                for x in [0.2, 0.72] {
                    ctx.fill(Path(ellipseIn: CGRect(x: w * x, y: h * 0.8, width: w * 0.1, height: w * 0.1)), with: .color(Color(hex: 0x1E1A16)))
                    ctx.fill(Path(ellipseIn: CGRect(x: w * x + w * 0.03, y: h * 0.8 + w * 0.03, width: w * 0.04, height: w * 0.04)), with: .color(Theme.brass))
                }
                // 取っ手（真鍮のパイプ）
                var handle = Path()
                handle.move(to: CGPoint(x: w * 0.12, y: h * 0.78))
                handle.addLine(to: CGPoint(x: w * 0.12, y: h * 0.16))
                handle.addLine(to: CGPoint(x: w * 0.24, y: h * 0.16))
                ctx.stroke(handle, with: .color(Theme.brass), style: StrokeStyle(lineWidth: max(2, w * 0.05), lineCap: .round, lineJoin: .round))
                // 台
                let base = CGRect(x: w * 0.14, y: h * 0.7, width: w * 0.74, height: h * 0.11)
                ctx.fill(Path(roundedRect: base, cornerRadius: 2), with: .color(Theme.woodTop))
                ctx.fill(Path(CGRect(x: base.minX, y: base.maxY - 2, width: base.width, height: 2)), with: .color(Theme.woodDeep))
                // 本の段（下から）
                let tierH = h * 0.24
                for (k, g) in genres.enumerated() {
                    let y0 = base.minY - CGFloat(k + 1) * tierH
                    // 段の板
                    ctx.fill(Path(CGRect(x: base.minX, y: y0 + tierH - 2, width: base.width, height: 3)), with: .color(Theme.wood))
                    var x = base.minX + w * 0.04
                    var n = 0
                    while x < base.maxX - w * 0.05 {
                        let bw = w * (n % 3 == 1 ? 0.1 : 0.12)
                        let bh = tierH * (n % 2 == 0 ? 0.86 : 0.74)
                        let r = CGRect(x: x, y: y0 + tierH - 2 - bh, width: bw, height: bh)
                        ctx.fill(Path(r), with: .color(n % 4 == 3 ? Theme.genreDeep(g) : Theme.genre(g)))
                        ctx.fill(Path(CGRect(x: r.minX, y: r.minY + bh * 0.22, width: bw, height: max(1, h * 0.015))), with: .color(Theme.brassLight.opacity(0.75)))
                        x += bw + max(1, w * 0.012)
                        n += 1
                    }
                }
            }
            // ジャンルの記号（色だけに頼らない）
            VStack(spacing: 1) {
                ForEach(genres.reversed(), id: \.self) { g in
                    Image(systemName: g.symbol)
                        .font(.system(size: s * 0.16, weight: .bold))
                        .foregroundStyle(Theme.paper)
                        .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                        .frame(height: s * 1.15 * 0.24)
                }
            }
            .offset(x: s * 0.05, y: s * 1.15 * (0.2 - 0.12 * CGFloat(genres.count)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cart.heavy
            ? trf("重い台車：%@", "Heavy cart: %@", genres.map(\.name).joined(separator: tr("と", " and ")))
            : trf("軽い台車：%@", "Light cart: %@", genres.map(\.name).joined()))
    }
}

/// 司書（自分）。向きで顔か後ろ姿
struct LibrarianArt: View {
    let facing: Dir
    let outfit: Outfit

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let back = facing == .up
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.18, y: h * 0.86, width: w * 0.64, height: h * 0.12)), with: .color(Color.black.opacity(0.35)))
            // 足
            ctx.fill(Path(roundedRect: CGRect(x: w * 0.34, y: h * 0.74, width: w * 0.12, height: h * 0.16), cornerRadius: 2), with: .color(Color(hex: 0x2B2420)))
            ctx.fill(Path(roundedRect: CGRect(x: w * 0.54, y: h * 0.74, width: w * 0.12, height: h * 0.16), cornerRadius: 2), with: .color(Color(hex: 0x2B2420)))
            // 体（カーディガン）
            let body = Path(roundedRect: CGRect(x: w * 0.22, y: h * 0.42, width: w * 0.56, height: h * 0.38), cornerRadius: w * 0.14)
            ctx.fill(body, with: .color(Color(hex: outfit.coat)))
            if !back {
                ctx.fill(Path(CGRect(x: w * 0.48, y: h * 0.44, width: w * 0.04, height: h * 0.34)), with: .color(Color(hex: outfit.trim)))
                for k in 0..<3 {
                    ctx.fill(Path(ellipseIn: CGRect(x: w * 0.535, y: h * (0.5 + Double(k) * 0.08), width: w * 0.05, height: w * 0.05)), with: .color(Color(hex: outfit.trim)))
                }
            }
            // 頭
            let head = CGRect(x: w * 0.27, y: h * 0.1, width: w * 0.46, height: w * 0.46)
            ctx.fill(Path(ellipseIn: head), with: .color(back ? Color(hex: 0x3B2A20) : Color(hex: 0xE9C7A2)))
            // 髪（おだんご）
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.4, y: h * 0.02, width: w * 0.2, height: w * 0.2)), with: .color(Color(hex: 0x3B2A20)))
            if !back {
                var hair = Path()
                hair.addArc(center: CGPoint(x: head.midX, y: head.midY), radius: head.width / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                hair.closeSubpath()
                ctx.fill(hair, with: .color(Color(hex: 0x3B2A20)))
                // 丸めがね（真鍮）
                let gy = head.midY + head.height * 0.08
                let dx: CGFloat = facing == .left ? -w * 0.05 : (facing == .right ? w * 0.05 : 0)
                for gx in [head.midX - w * 0.1 + dx, head.midX + w * 0.1 + dx] {
                    ctx.stroke(Path(ellipseIn: CGRect(x: gx - w * 0.07, y: gy - w * 0.07, width: w * 0.14, height: w * 0.14)), with: .color(Theme.brass), lineWidth: max(1, w * 0.03))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// ヒントの矢印（光る）
struct HintArrow: View {
    let dir: Dir
    var body: some View {
        Image(systemName: "arrowshape.up.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(Theme.glow)
            .shadow(color: Theme.glow.opacity(0.8), radius: 6)
            .rotationEffect(.degrees(Double(dir.rawValue) * 90))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 本が棚へ戻ったときの光の輪
struct ShelveBurst: View {
    let color: Color
    @State private var on = false
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(on ? 0 : 0.9), lineWidth: 3).scaleEffect(on ? 1.0 : 0.3)
            Image(systemName: "book.closed.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(color)
                .offset(y: on ? -30 : 0)
                .opacity(on ? 0 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { on = true } }
    }
}

/// 小さな見取り図（ホームの部屋の札・書架の一覧）。真上から
struct RoomThumb: View {
    let room: Room
    var dim = false

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / CGFloat(room.w), size.height / CGFloat(room.h))
            let ox = (size.width - s * CGFloat(room.w)) / 2, oy = (size.height - s * CGFloat(room.h)) / 2
            let (carpet, _, _) = Theme.carpet(room.library)
            for i in 0..<room.cellCount {
                let r = CGRect(x: ox + CGFloat(room.x(i)) * s, y: oy + CGFloat(room.y(i)) * s, width: s, height: s)
                if room.isWall(i) {
                    ctx.fill(Path(r), with: .color(Theme.woodTop))
                } else {
                    ctx.fill(Path(r.insetBy(dx: -0.3, dy: -0.3)), with: .color(carpet))
                    if let g = Genre.from(mask: room.goals[i]).first {
                        ctx.fill(Path(r.insetBy(dx: s * 0.15, dy: s * 0.15)), with: .color(Theme.genre(g).opacity(0.5)))
                    }
                }
            }
            for c in room.carts {
                let r = CGRect(x: ox + CGFloat(room.x(c.pos)) * s, y: oy + CGFloat(room.y(c.pos)) * s, width: s, height: s).insetBy(dx: s * 0.14, dy: s * 0.14)
                let gs = c.genres
                for (k, g) in gs.enumerated() {
                    let part = CGRect(x: r.minX, y: r.minY + r.height * CGFloat(k) / CGFloat(gs.count), width: r.width, height: r.height / CGFloat(gs.count))
                    ctx.fill(Path(part), with: .color(Theme.genre(g)))
                }
            }
            let p = CGRect(x: ox + CGFloat(room.x(room.player)) * s, y: oy + CGFloat(room.y(room.player)) * s, width: s, height: s).insetBy(dx: s * 0.25, dy: s * 0.25)
            ctx.fill(Path(ellipseIn: p), with: .color(Theme.cream))
        }
        .opacity(dim ? 0.45 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
