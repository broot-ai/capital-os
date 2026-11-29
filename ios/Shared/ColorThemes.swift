import SwiftUI
import UIKit

/// Цветовые темы. «Аметист» — фирменная тема (цвета веб-версии 1.1).
enum ColorTheme: String, CaseIterable, Identifiable, Codable {
    case amethyst, mint, ocean, sunset, emerald, rose, gold, graphite, aurora

    var id: String { rawValue }

    var title: String {
        switch self {
        case .amethyst: "Аметист"
        case .mint: "Мята"
        case .ocean: "Океан"
        case .sunset: "Закат"
        case .emerald: "Изумруд"
        case .rose: "Роза"
        case .gold: "Золото"
        case .graphite: "Графит"
        case .aurora: "Северное сияние"
        }
    }

    /// (светлая, тёмная) для акцента, второго цвета (линия капитала) и третьего пятна фона.
    var colors: (accent: (UInt32, UInt32), second: (UInt32, UInt32), third: (UInt32, UInt32)) {
        switch self {
        case .amethyst: ((0x6046B5, 0xB0A1FF), (0x16A383, 0x54DFB6), (0x3D7FD6, 0x71A9F3))
        case .mint: ((0x0E8F73, 0x5EE6C0), (0x3D7FD6, 0x7CC4FF), (0x7A68E0, 0xA99BFF))
        case .ocean: ((0x1F6FD1, 0x6FB2FF), (0x0E9AA7, 0x4FE0E8), (0x4B4FD9, 0x8C8FFF))
        case .sunset: ((0xD1552B, 0xFF9A6B), (0xC23A74, 0xFF7EB3), (0xB7832F, 0xF2C46D))
        case .emerald: ((0x13804F, 0x4CD98F), (0x2F7D9C, 0x6CCBEA), (0x8C9A1F, 0xD3E36A))
        case .rose: ((0xC0397B, 0xFF8CC6), (0x8A4BD1, 0xC9A2FF), (0xD1615A, 0xFF9E96))
        case .gold: ((0xA5731C, 0xF0C467), (0x6E8B3D, 0xB8D981), (0xB5532F, 0xF09A73))
        case .graphite: ((0x3B4250, 0xC7CDD8), (0x5C6B80, 0x9AA9BD), (0x6A6F78, 0x8E949E))
        case .aurora: ((0x2C8C7A, 0x72F0D3), (0x6A4BD1, 0xB59BFF), (0x2D7AC7, 0x7FC1FF))
        }
    }
}

/// Текущая цветовая тема процесса (приложение — из настроек, виджет — из снимка).
enum ThemeStore {
    nonisolated(unsafe) static var current: ColorTheme = .amethyst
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
    static let background = Color(light: 0xF4F5F8, dark: 0x0D1014)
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
