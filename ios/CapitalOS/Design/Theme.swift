import SwiftUI
import UIKit

/// Дизайн-система CAPITAL OS для iOS. Палитра и цветовые темы — Shared/ColorThemes.swift.

/// Спокойный фон в стиле iOS: системный серый с едва заметным вертикальным переходом
/// и одним мягким отсветом цвета темы сверху — стеклу есть что преломлять, но глаза не устают.
struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.background, Palette.backgroundBottom], startPoint: .top, endPoint: .bottom)
            Ellipse()
                .fill(Palette.accent.opacity(scheme == .dark ? 0.12 : 0.05))
                .frame(width: 520, height: 360)
                .blur(radius: 140)
                .offset(y: -360)
                .parallax(-14)
        }
        .ignoresSafeArea()
    }
}

/// Параллакс: смещение по наклону телефона. depth > 0 — элемент «ближе» (движется по наклону),
/// depth < 0 — «дальше» (против наклона). Отключается настройкой и «Уменьшением движения».
struct ParallaxModifier: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let depth: CGFloat
    let tilt: Bool

    func body(content: Content) -> some View {
        if settings.parallax && !reduceMotion {
            let m = MotionManager.shared
            content
                .offset(x: CGFloat(m.x) * depth, y: CGFloat(m.y) * depth * 0.6)
                .rotation3DEffect(.degrees(tilt ? m.x * 4 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .rotation3DEffect(.degrees(tilt ? -m.y * 3 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
        } else {
            content
        }
    }
}

extension EnvironmentValues {
    /// Высота нижнего меню с запасом: столько места оставляет внизу прокрутка разделов.
    @Entry var tabBarClearance: CGFloat = 0
}

/// Отступ снизу у прокрутки раздела, чтобы последний элемент поднимался выше нижнего меню.
struct TabBarClearance: ViewModifier {
    @Environment(\.tabBarClearance) private var clearance
    func body(content: Content) -> some View {
        content
            .contentMargins(.bottom, clearance, for: .scrollContent)
            .contentMargins(.bottom, clearance, for: .scrollIndicators)
    }
}

extension View {
    func tabBarClearance() -> some View { modifier(TabBarClearance()) }

    func parallax(_ depth: CGFloat, tilt: Bool = false) -> some View { modifier(ParallaxModifier(depth: depth, tilt: tilt)) }

    /// Шторка по высоте содержимого: открывается ровно настолько, сколько занимает контент
    /// (но не выше экрана), и может быть растянута до полной высоты.
    func fittedSheet(minHeight: CGFloat = 220) -> some View { modifier(FittedSheet(minHeight: minHeight)) }
}

struct FittedSheet: ViewModifier {
    let minHeight: CGFloat
    @State private var height: CGFloat = 420
    @State private var detent: PresentationDetent = .height(420)

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                geo.contentSize.height + geo.contentInsets.top + geo.contentInsets.bottom
            } action: { _, new in
                let fitted = max(minHeight, ceil(new))
                guard abs(fitted - height) > 1 else { return }
                let wasFitted = detent != .large
                height = fitted
                if wasFitted { detent = .height(fitted) }
            }
            .presentationDetents([.height(height), .large], selection: $detent)
            .presentationDragIndicator(.visible)
    }
}

/// Стеклянная карточка.
struct GlassCard<Content: View>: View {
    var padding: CGFloat = 18
    var radius: CGFloat = 26
    var tint: Color? = nil
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lightSurface(radius: radius)
            .glassEffect(tint.map { Glass.regular.tint($0.opacity(scheme == .dark ? 0.18 : 0.08)) } ?? .regular,
                         in: .rect(cornerRadius: radius))
    }
}

/// В светлом виде стекло на светло-сером фоне выглядит мутным, поэтому под ним — почти белая
/// подложка и мягкая тень, как у карточек системных приложений iOS. В тёмном виде ничего не меняется.
struct LightSurface: ViewModifier {
    var radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        if scheme == .light {
            content.background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.white.opacity(0.78))
                    .shadow(color: .black.opacity(0.05), radius: 14, y: 5)
            }
        } else {
            content
        }
    }
}

extension View {
    func lightSurface(radius: CGFloat) -> some View { modifier(LightSurface(radius: radius)) }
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
            Text("CAPITAL \(Text("OS").foregroundStyle(Palette.accent))").font(.headline.weight(.heavy))
        }
    }
}
