import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// 閉館後の図書館：深い緑の絨毯・濃い木の書架・真鍮・緑のガラスの読書ランプ・窓からの月明かり
enum Theme {
    // 夜の館
    static let night = Color(hex: 0x101814)
    static let nightSoft = Color(hex: 0x18231D)
    static let nightRaise = Color(hex: 0x22302A)
    // 絨毯
    static let carpet = Color(hex: 0x1F4A3A)
    static let carpetDeep = Color(hex: 0x173A2D)
    static let carpetLine = Color(hex: 0x2A5C49)
    // 木
    static let wood = Color(hex: 0x5C3B25)
    static let woodTop = Color(hex: 0x7A5233)
    static let woodDeep = Color(hex: 0x3A2416)
    static let woodEdge = Color(hex: 0x9A6E46)
    // 真鍮
    static let brass = Color(hex: 0xC9A15A)
    static let brassLight = Color(hex: 0xEED9A0)
    static let brassDeep = Color(hex: 0x8C6A32)
    // ランプ
    static let lampGlass = Color(hex: 0x2F8A62)
    static let lampGlassLit = Color(hex: 0x5FCB94)
    static let glow = Color(hex: 0xFFD98A)
    static let moon = Color(hex: 0xC9DAEC)
    // 文字（暗い地の上。小さな灰色の文字は使わない）
    static let cream = Color(hex: 0xF4EAD5)
    static let creamSoft = Color(hex: 0xD9CCB0)
    static let paper = Color(hex: 0xF7EFDD)
    static let ink = Color(hex: 0x2A1E14)
    static let star = Color(hex: 0xF2C35B)
    /// 詰み・警告の小さな印だけ
    static let alert = Color(hex: 0xE07A5F)

    /// ジャンルの色（背表紙・棚の札・床の敷物）
    static func genre(_ g: Genre) -> Color {
        switch g {
        case .story: Color(hex: 0xC8574B)
        case .nature: Color(hex: 0x74AE6A)
        case .picture: Color(hex: 0xE6BC4E)
        case .history: Color(hex: 0x5E8FCB)
        }
    }

    static func genreDeep(_ g: Genre) -> Color {
        switch g {
        case .story: Color(hex: 0x8A3129)
        case .nature: Color(hex: 0x3F7339)
        case .picture: Color(hex: 0xA67C1C)
        case .history: Color(hex: 0x30598C)
        }
    }

    /// 館ごとの色合い（絨毯と壁）
    static func carpet(_ library: Int) -> (Color, Color, Color) {
        switch library {
        case 1: (Color(hex: 0x1E3F52), Color(hex: 0x16303F), Color(hex: 0x2A566E))
        case 2: (Color(hex: 0x4A2630), Color(hex: 0x3A1C25), Color(hex: 0x5E3440))
        case 3: (Color(hex: 0x3D4A2A), Color(hex: 0x2F3A20), Color(hex: 0x4F5E37))
        default: (carpet, carpetDeep, carpetLine)
        }
    }

    // 角丸の段階
    static let radiusS: CGFloat = 6
    static let radiusM: CGFloat = 12
    static let radiusL: CGFloat = 20

    // 書体：見出しと数字はセリフ（古い本の題字）、本文はふつうの書体
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .serif) }
    static func number(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .serif).monospacedDigit() }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight) }
    static func body(_ size: CGFloat = 15) -> Font { .system(size: size, weight: .regular) }
}

/// 真鍮の札のボタン（下に固定する主なボタン）
struct BrassButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(prominent ? 17 : 14, .semibold))
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: prominent ? 54 : 48)
            .background {
                RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous)
                    .fill(prominent ? AnyShapeStyle(LinearGradient(colors: [Theme.brassLight, Theme.brass], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Theme.nightRaise))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous)
                            .stroke(prominent ? Theme.brassDeep : Theme.brass.opacity(0.45), lineWidth: 1)
                    }
                    .shadow(color: prominent ? Theme.brassDeep : Color.black.opacity(0.6), radius: 0, y: configuration.isPressed ? 1 : 3)
            }
            .offset(y: configuration.isPressed ? 2 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 小さな見出しのラベル（字間を開ける）
struct SmallCaps: View {
    let text: String
    var color: Color = Theme.brass
    var body: some View {
        Text(text.uppercased())
            .font(Theme.label(11, .semibold))
            .kerning(1.2)
            .foregroundStyle(color)
    }
}

/// 星の並び
struct StarRow: View {
    let stars: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { k in
                Image(systemName: k < stars ? "star.fill" : "star")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(k < stars ? Theme.star : Theme.creamSoft.opacity(0.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trf("星 %d / 3", "%d of 3 stars", stars))
    }
}
