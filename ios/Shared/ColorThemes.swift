import SwiftUI
import UIKit
import Observation

/// Цветовые темы — системные цвета iOS (как акцентные цвета в настройках iPhone).
/// Значения — официальные systemBlue, systemPurple и т. д. для светлого и тёмного режима.
enum ColorTheme: String, CaseIterable, Identifiable, Codable {
    case blue, purple, pink, red, orange, yellow, green, mint, teal, cyan, indigo, graphite

    var id: String { rawValue }

    /// Тема по сохранённому значению. Старые темы 1.1 (до перехода на цвета iOS) переводятся в ближайшие.
    init(stored: String?) {
        switch stored ?? "" {
        case "amethyst": self = .purple
        case "ocean": self = .blue
        case "sunset": self = .orange
        case "emerald": self = .green
        case "rose": self = .pink
        case "gold": self = .yellow
        case "aurora": self = .teal
        default: self = ColorTheme(rawValue: stored ?? "") ?? .purple
        }
    }

    var title: String {
        switch self {
        case .blue: "Синий"
        case .purple: "Фиолетовый"
        case .pink: "Розовый"
        case .red: "Красный"
        case .orange: "Оранжевый"
        case .yellow: "Жёлтый"
        case .green: "Зелёный"
        case .mint: "Мятный"
        case .teal: "Бирюзовый"
        case .cyan: "Голубой"
        case .indigo: "Индиго"
        case .graphite: "Графит"
        }
    }

    /// Системный цвет iOS (светлый, тёмный).
    private var system: (UInt32, UInt32) {
        switch self {
        case .blue: (0x007AFF, 0x0A84FF)
        case .purple: (0xAF52DE, 0xBF5AF2)
        case .pink: (0xFF2D55, 0xFF375F)
        case .red: (0xFF3B30, 0xFF453A)
        case .orange: (0xFF9500, 0xFF9F0A)
        case .yellow: (0xFFCC00, 0xFFD60A)
        case .green: (0x34C759, 0x30D158)
        case .mint: (0x00C7BE, 0x63E6E2)
        case .teal: (0x30B0C7, 0x40C8E0)
        case .cyan: (0x32ADE6, 0x64D2FF)
        case .indigo: (0x5856D6, 0x5E5CE6)
        case .graphite: (0x8E8E93, 0x98989D)
        }
    }

    /// (светлая, тёмная) для акцента, второго цвета (линия капитала) и третьего цвета графиков.
    /// Второй цвет — системный зелёный (у зелёных тем — синий), чтобы рост капитала читался одинаково.
    var colors: (accent: (UInt32, UInt32), second: (UInt32, UInt32), third: (UInt32, UInt32)) {
        let green: (UInt32, UInt32) = (0x34C759, 0x30D158)
        let blue: (UInt32, UInt32) = (0x007AFF, 0x0A84FF)
        let indigo: (UInt32, UInt32) = (0x5856D6, 0x5E5CE6)
        switch self {
        case .green, .mint, .teal: return (system, blue, indigo)
        case .blue, .cyan, .indigo: return (system, green, (0xFF9500, 0xFF9F0A))
        default: return (system, green, blue)
        }
    }
}

/// Наблюдаемое хранилище темы: экраны, которые читают Palette.accent, перерисовываются сами.
@Observable final class ThemeBox: @unchecked Sendable {
    var value: ColorTheme = .purple
}

/// Текущая цветовая тема процесса (приложение — из настроек, виджет — из снимка).
/// FIX(iOS-темы): раньше смена темы пересоздавала всё приложение (.id), и пользователя
/// выкидывало с экрана выбора темы на «Обзор». Теперь цвета обновляются на месте.
enum ThemeStore {
    nonisolated(unsafe) static let box = ThemeBox()
    static var current: ColorTheme {
        get { box.value }
        set { box.value = newValue }
    }
}

/// Палитра CAPITAL OS. Акцентные цвета зависят от выбранной темы.
enum Palette {
    static var accent: Color { Color(light: ThemeStore.current.colors.accent.0, dark: ThemeStore.current.colors.accent.1) }
    static var teal: Color { Color(light: ThemeStore.current.colors.second.0, dark: ThemeStore.current.colors.second.1) }
    static var blue: Color { Color(light: ThemeStore.current.colors.third.0, dark: ThemeStore.current.colors.third.1) }
    static let income = Color(light: 0x16A383, dark: 0x60D8BC)
    static let expense = Color(light: 0x7A68E0, dark: 0x9F91FF)
    static let gold = Color(light: 0xB7832F, dark: 0xE5BA78)
    static let danger = Color(light: 0xC2413A, dark: 0xFF7B72)
    /// Фон как у системных приложений iOS: светлый systemGroupedBackground и мягкий
    /// тёмный (не чисто чёрный — меньше режет глаза рядом с яркими цифрами).
    static let background = Color(light: 0xF5F5F9, dark: 0x111114)
    static let backgroundBottom = Color(light: 0xEEEEF3, dark: 0x0A0A0C)
    static var chart: [Color] { [accent, income, blue, gold] }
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
