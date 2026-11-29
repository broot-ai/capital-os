import Foundation

/// Готовые цифры для виджетов, Live Activity и сущностей Siri.
/// Приложение считает их через CapitalCore и записывает в общую папку после каждого изменения,
/// поэтому расширению не нужно ядро и оно не может «посчитать иначе».
/// Итоговые суммы — в минимальных единицах ОСНОВНОЙ валюты (уже пересчитаны из EUR).
struct WidgetSnapshot: Codable, Equatable {
    struct AccountItem: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var space: String
        var currency: String
        /// Остаток в валюте счёта.
        var balance: Int
    }

    struct PaymentItem: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var counterparty: String
        /// true — я должен; false — мне должны.
        var isBorrow: Bool
        /// Остаток в валюте займа.
        var remaining: Int
        var total: Int
        var currency: String
        /// YYYY-MM-DD
        var due: String
    }

    struct RecentItem: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var kind: String
        var amount: Int
        var currency: String
        var date: String
    }

    var generatedAt: Date
    var currency: String
    var english: Bool
    var masked: Bool
    var themeID: String
    var balance: Int
    var net: Int
    var income: Int
    var expense: Int
    /// Изменение капитала за 30 дней.
    var netChange: Int
    var savings: Double?
    /// Капитал за последние 30 дней (16 точек).
    var series: [Int]
    var iOwe: Int
    var owedToMe: Int
    var accounts: [AccountItem]
    var payments: [PaymentItem]
    var recent: [RecentItem]

    var localeID: String { english ? "en_GB" : "ru_RU" }
    var locale: Locale { Locale(identifier: localeID) }

    func tr(_ text: String) -> String { L10n.tr(text, english: english) }

    /// Деньги в основной валюте (или в указанной).
    func money(_ minor: Int, _ code: String? = nil, whole: Bool = false) -> String {
        if masked { return "••••" }
        return MoneyFormat.string(minor, code ?? currency, locale: locale, whole: whole)
    }

    /// Ближайший незакрытый платёж (просроченные — первыми).
    var nextPayment: PaymentItem? { payments.first }

    /// Дней до срока (отрицательное — просрочено).
    static func daysUntil(_ isoDay: String, from now: Date = Date()) -> Int? {
        guard let due = DayFormat.parse(isoDay) else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day
    }

    func dueText(_ isoDay: String, now: Date = Date()) -> String {
        guard let days = Self.daysUntil(isoDay, from: now) else { return isoDay }
        switch days {
        case ..<0: return tr("Просрочен") + " · " + DayFormat.short(isoDay, locale: locale)
        case 0: return tr("Сегодня")
        case 1: return tr("Завтра")
        default: return tr("Через") + " \(days) " + tr(days % 10 == 1 && days % 100 != 11 ? "день" : (2...4).contains(days % 10) && !(12...14).contains(days % 100) ? "дня" : "дней")
        }
    }

    static let placeholder = WidgetSnapshot(
        generatedAt: Date(), currency: "EUR", english: false, masked: false, themeID: ColorTheme.amethyst.rawValue,
        balance: 9_282_600, net: 9_042_600, income: 1_125_000, expense: 293_400, netChange: 1_240_000, savings: 73.9,
        series: [7_800_000, 7_850_000, 7_900_000, 7_880_000, 8_000_000, 8_050_000, 8_100_000, 8_150_000, 8_200_000,
                 8_280_000, 8_300_000, 8_400_000, 8_500_000, 8_600_000, 8_900_000, 9_042_600],
        iOwe: 240_000, owedToMe: 0,
        accounts: [
            AccountItem(id: "main", name: "Основной счёт", space: "Личные", currency: "EUR", balance: 1_760_510),
            AccountItem(id: "reserve", name: "Резерв", space: "Личные", currency: "EUR", balance: 3_665_000),
            AccountItem(id: "studio", name: "Studio North", space: "Бизнес", currency: "EUR", balance: 3_772_090),
            AccountItem(id: "cash", name: "Наличные", space: "Личные", currency: "EUR", balance: 85_000),
        ],
        payments: [PaymentItem(id: "demo", title: "Оборудование студии", counterparty: "", isBorrow: true, remaining: 240_000,
                               total: 240_000, currency: "EUR", due: DayFormat.string(Calendar.current.date(byAdding: .day, value: 2, to: Date())!))],
        recent: [
            RecentItem(id: "r1", title: "Дизайн-консалтинг", kind: "income", amount: 245_000, currency: "EUR", date: DayFormat.string(Date())),
            RecentItem(id: "r2", title: "REWE", kind: "expense", amount: 8_490, currency: "EUR", date: DayFormat.string(Date())),
        ])
}

enum MoneyFormat {
    static func string(_ minor: Int, _ code: String, locale: Locale, whole: Bool = false) -> String {
        (Decimal(minor) / 100).formatted(.currency(code: code).locale(locale).precision(.fractionLength(whole ? 0 : 2)))
    }

    static func compact(_ minor: Int, locale: Locale) -> String {
        (Double(minor) / 100).formatted(.number.notation(.compactName).locale(locale))
    }
}

enum DayFormat {
    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        return f
    }()

    static func parse(_ s: String) -> Date? { parser.date(from: s) }
    static func string(_ d: Date) -> String { parser.string(from: d) }
    static func short(_ s: String, locale: Locale) -> String {
        parse(s)?.formatted(.dateTime.day().month(.abbreviated).locale(locale)) ?? s
    }
}
