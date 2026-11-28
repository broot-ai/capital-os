import SwiftUI
import UIKit

/// Дизайн-система CAPITAL OS для iOS: цвета веб-версии + Liquid Glass (iOS 26).
enum Palette {
    /// Фиолетовый акцент: #b0a1ff (тёмная) / #6046b5 (светлая) — как --accent в веб-версии.
    static let accent = Color(light: 0x6046B5, dark: 0xB0A1FF)
    /// Бирюзовый — линия капитала (#54dfb6) и доходы.
    static let teal = Color(light: 0x16A383, dark: 0x54DFB6)
    static let income = Color(light: 0x16A383, dark: 0x60D8BC)
    static let expense = Color(light: 0x7A68E0, dark: 0x9F91FF)
    static let blue = Color(light: 0x3D7FD6, dark: 0x71A9F3)
    static let gold = Color(light: 0xB7832F, dark: 0xE5BA78)
    static let danger = Color(light: 0xC2413A, dark: 0xFF7B72)
    static let background = Color(light: 0xF4F5F8, dark: 0x0D1014)
    static let chart: [Color] = [expense, income, blue, gold]
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let v = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
}

/// Фон с мягкими цветными пятнами: стеклу нужно, что преломлять.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Palette.background
            Circle().fill(Palette.accent.opacity(0.28)).frame(width: 420).blur(radius: 120).offset(x: -150, y: -330)
            Circle().fill(Palette.teal.opacity(0.20)).frame(width: 380).blur(radius: 120).offset(x: 170, y: -60)
            Circle().fill(Palette.blue.opacity(0.14)).frame(width: 360).blur(radius: 130).offset(x: -120, y: 380)
        }
        .ignoresSafeArea()
    }
}

/// Стеклянная карточка.
struct GlassCard<Content: View>: View {
    var padding: CGFloat = 18
    var radius: CGFloat = 26
    var tint: Color? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.18)) } ?? .regular, in: .rect(cornerRadius: radius))
    }
}

/// Цветная плитка с иконкой (как .tile в веб-версии).
struct IconTile: View {
    let symbol: String
    var color: Color = Palette.accent
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: .rect(cornerRadius: size * 0.32))
    }
}

/// Денежная сумма: моноширинные цифры для ровных колонок, без переноса, со сжатием длинных чисел.
struct AmountText: View {
    let text: String
    var font: Font = .body.weight(.semibold)
    var color: Color = .primary

    var body: some View {
        Text(text)
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .contentTransition(.numericText())
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold))
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(.secondary) }
            Spacer()
        }
    }
}

struct EmptyHint: View {
    let text: String
    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Логотип: три полоски + CAPITAL OS.
struct BrandMark: View {
    var body: some View {
        HStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach([9.0, 14.0, 19.0], id: \.self) { h in
                    Capsule().fill(Palette.accent).frame(width: 4, height: h)
                }
            }
            Text("CAPITAL").font(.headline.weight(.heavy)) + Text(" OS").font(.headline.weight(.heavy)).foregroundColor(Palette.accent)
        }
    }
}
