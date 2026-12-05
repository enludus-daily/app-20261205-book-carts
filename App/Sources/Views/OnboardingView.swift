import SwiftUI

/// 案内 3 ページ（絵つき）：閉館後の図書館 → 押せるけど引けない → 本が多い台車は滑る・戻すと軽くなる
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ZStack {
            Backdrop(library: 0)
            VStack(spacing: 0) {
                TabView(selection: $model.onboardingPage) {
                    page(art: AnyView(art1), kicker: tr("閉館のあと", "After closing"),
                         title: tr("返却された本を、棚へ戻そう", "Return the books to their shelves"),
                         text: tr("台車の本の色（ジャンル）と同じ色の棚の前に台車を止めると、本が棚へ戻って読書ランプが灯ります。", "Stop a cart in front of the shelf with the same color, and its books go home. The reading lamp lights up."))
                        .tag(0)
                    page(art: AnyView(art2), kicker: tr("決まり 1", "Rule 1"),
                         title: tr("押せるけど、引けない", "Push, never pull"),
                         text: tr("角や壁ぎわに押し込むと、もう動かせません。困ったら「1 手戻す」。何回でも戻せます。", "Push a cart into a corner and it's stuck. Undo as often as you like."))
                        .tag(1)
                    page(art: AnyView(art3), kicker: tr("決まり 2", "Rule 2"),
                         title: tr("本が多い台車は、止まるまで滑る", "Heavy carts slide until they stop"),
                         text: tr("2 色積んだ台車は重く、押すと壁やほかの台車まで滑ります。1 色下ろすと軽くなり、1 マスずつ動きます。戻す順番が鍵です。", "Two-color carts are heavy and slide until they hit something. Shelve one color and they turn light. Order is everything."))
                        .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                Group {
                    if model.onboardingPage < 2 {
                        Button {
                            model.pressTick += 1
                            withAnimation(model.uiTest ? nil : .easeOut(duration: 0.25)) { model.onboardingPage += 1 }
                        } label: { Text(tr("次へ", "Next")) }
                        .buttonStyle(BrassButtonStyle(prominent: true))
                        .accessibilityIdentifier("main.onboardNext")
                    } else {
                        Button { model.finishOnboarding() } label: { Text(tr("図書館に入る", "Enter the library")) }
                            .buttonStyle(BrassButtonStyle(prominent: true))
                            .accessibilityIdentifier("main.onboardStart")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
    }

    private func page(art: AnyView, kicker: String, title: String, text: String) -> some View {
        VStack(spacing: 18) {
            Spacer(minLength: 10)
            art
                .frame(width: 280, height: 240)
                .background(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).fill(Theme.carpetDeep))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).stroke(Theme.brass.opacity(0.45), lineWidth: 1))
            SmallCaps(text: kicker)
            Text(title)
                .font(Theme.title(25))
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
            Text(text)
                .font(Theme.body(15))
                .foregroundStyle(Theme.creamSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
            Spacer(minLength: 40)
        }
    }

    /// 1：棚とランプと台車と司書
    private var art1: some View {
        ZStack {
            ShelfFront(genre: .story).frame(width: 150, height: 70).offset(y: -62)
            ShelfLamp(lit: true, size: 50).offset(x: 52, y: -112)
            CartArt(cart: Cart(id: 0, pos: 0, load: Genre.story.bit), s: 70).frame(width: 70, height: 80).offset(x: -10, y: 20)
            LibrarianArt(facing: .up, outfit: Outfit.all[0]).frame(width: 50, height: 70).offset(x: -10, y: 82)
        }
    }

    /// 2：角に押し込まれた台車
    private var art2: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 40, y: 30)); p.addLine(to: CGPoint(x: 240, y: 30))
                p.move(to: CGPoint(x: 40, y: 30)); p.addLine(to: CGPoint(x: 40, y: 210))
            }
            .stroke(Theme.woodTop, style: StrokeStyle(lineWidth: 14, lineCap: .square))
            CartArt(cart: Cart(id: 0, pos: 0, load: Genre.nature.bit), s: 64).frame(width: 64, height: 74).position(x: 82, y: 76)
            Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundStyle(Theme.alert).position(x: 120, y: 48)
            LibrarianArt(facing: .left, outfit: Outfit.all[0]).frame(width: 46, height: 64).position(x: 170, y: 140)
            Image(systemName: "arrow.uturn.backward.circle.fill").font(.system(size: 34)).foregroundStyle(Theme.brassLight).position(x: 220, y: 190)
        }
    }

    /// 3：重い台車が滑る
    private var art3: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { k in
                Capsule().fill(Theme.cream.opacity(0.25 - Double(k) * 0.06)).frame(width: 30 - CGFloat(k) * 6, height: 4).offset(x: -78 - CGFloat(k) * 18, y: -40 + CGFloat(k) * 10)
            }
            CartArt(cart: Cart(id: 0, pos: 0, load: Genre.story.bit | Genre.history.bit), s: 80).frame(width: 80, height: 92).offset(x: 0, y: -40)
            Image(systemName: "arrow.right").font(.system(size: 28, weight: .bold)).foregroundStyle(Theme.brassLight).offset(x: 72, y: -40)
            CartArt(cart: Cart(id: 1, pos: 0, load: Genre.history.bit), s: 60).frame(width: 60, height: 70).offset(x: -40, y: 62)
            Text(tr("1 マス", "1 tile")).font(Theme.label(13)).foregroundStyle(Theme.cream).offset(x: 40, y: 62)
        }
    }
}

/// 案内の絵に使う、1 つだけの棚
struct ShelfFront: View {
    let genre: Genre
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.wood))
            let inner = CGRect(origin: .zero, size: size).insetBy(dx: 6, dy: 5)
            ctx.fill(Path(inner), with: .color(Theme.woodDeep))
            for tier in 0..<2 {
                let th = inner.height / 2
                var x = inner.minX + 2
                var n = 0
                while x < inner.maxX - 6 {
                    let bh = th * (n % 2 == 0 ? 0.85 : 0.7)
                    ctx.fill(Path(CGRect(x: x, y: inner.minY + CGFloat(tier) * th + th - bh - 1, width: 8, height: bh)), with: .color(n % 4 == 3 ? Theme.genreDeep(genre) : Theme.genre(genre)))
                    x += 9
                    n += 1
                }
                ctx.fill(Path(CGRect(x: 0, y: inner.minY + CGFloat(tier + 1) * th - 1, width: size.width, height: 3)), with: .color(Theme.woodEdge))
            }
            ctx.stroke(Path(CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)), with: .color(Theme.brass), lineWidth: 2)
        }
        .accessibilityHidden(true)
    }
}
