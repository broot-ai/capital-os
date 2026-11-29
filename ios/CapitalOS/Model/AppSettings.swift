import SwiftUI
import CapitalCore

/// Настройки приложения. Хранятся в UserDefaults; финансовые данные — отдельно (LedgerStore).
@MainActor
@Observable
final class AppSettings {
    /// Один экземпляр на процесс: им пользуются интерфейс, Siri/«Команды» и синхронизация виджетов.
    static let shared = AppSettings()

    enum Language: String, CaseIterable, Identifiable { case system, ru, en; var id: String { rawValue } }
    enum Theme: String, CaseIterable, Identifiable { case system, light, dark; var id: String { rawValue } }
    enum AutoLock: Int, CaseIterable, Identifiable {
        case immediately = 0, oneMinute = 60, fiveMinutes = 300, fifteenMinutes = 900
        var id: Int { rawValue }
        var label: String {
            switch self {
            case .immediately: "Сразу"
            case .oneMinute: "Через 1 минуту"
            case .fiveMinutes: "Через 5 минут"
            case .fifteenMinutes: "Через 15 минут"
            }
        }
    }

    private let defaults: UserDefaults

    var language: Language { didSet { defaults.set(language.rawValue, forKey: "language") } }
    var theme: Theme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    /// Скрыть суммы («••••») — как кнопка «глаз» в веб-версии.
    var maskAmounts: Bool { didSet { defaults.set(maskAmounts, forKey: "maskAmounts") } }
    var biometricLock: Bool { didSet { defaults.set(biometricLock, forKey: "biometricLock") } }
    var autoLock: AutoLock { didSet { defaults.set(autoLock.rawValue, forKey: "autoLock") } }
    /// Размывать экран в переключателе приложений.
    var privacyBlur: Bool { didSet { defaults.set(privacyBlur, forKey: "privacyBlur") } }
    var debtReminders: Bool { didSet { defaults.set(debtReminders, forKey: "debtReminders") } }
    var reminderDaysBefore: Int { didSet { defaults.set(reminderDaysBefore, forKey: "reminderDaysBefore") } }
    var reminderHour: Int { didSet { defaults.set(reminderHour, forKey: "reminderHour") } }
    var haptics: Bool { didSet { defaults.set(haptics, forKey: "haptics") } }
    var colorTheme: ColorTheme {
        didSet {
            defaults.set(colorTheme.rawValue, forKey: "colorTheme")
            ThemeStore.current = colorTheme
        }
    }
    /// Параллакс: карточки и фон слегка смещаются при наклоне телефона.
    var parallax: Bool { didSet { defaults.set(parallax, forKey: "parallax") } }
    /// Перевернуть телефон экраном вниз — скрыть/показать суммы.
    var flipToHide: Bool { didSet { defaults.set(flipToHide, forKey: "flipToHide") } }
    /// Live Activity для ближайших сроков по долгам.
    var liveActivities: Bool { didSet { defaults.set(liveActivities, forKey: "liveActivities") } }
    /// Разделы нижнего меню (порядок важен). «Профиль» обязателен — в нём настройки.
    var tabs: [AppTab] { didSet { defaults.set(tabs.map(\.rawValue).joined(separator: ","), forKey: "tabs") } }

    var baseCurrency: BaseCurrencySetting {
        didSet { defaults.set(try? JSONEncoder().encode(baseCurrency), forKey: "baseCurrency") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .dark
        maskAmounts = defaults.bool(forKey: "maskAmounts")
        biometricLock = defaults.bool(forKey: "biometricLock")
        autoLock = AutoLock(rawValue: defaults.integer(forKey: "autoLock")) ?? .immediately
        privacyBlur = defaults.object(forKey: "privacyBlur") as? Bool ?? true
        debtReminders = defaults.bool(forKey: "debtReminders")
        reminderDaysBefore = defaults.object(forKey: "reminderDaysBefore") as? Int ?? 1
        reminderHour = defaults.object(forKey: "reminderHour") as? Int ?? 9
        haptics = defaults.object(forKey: "haptics") as? Bool ?? true
        colorTheme = ColorTheme(rawValue: defaults.string(forKey: "colorTheme") ?? "") ?? .amethyst
        parallax = defaults.object(forKey: "parallax") as? Bool ?? true
        flipToHide = defaults.object(forKey: "flipToHide") as? Bool ?? true
        liveActivities = defaults.object(forKey: "liveActivities") as? Bool ?? true
        let savedTabs = (defaults.string(forKey: "tabs") ?? "").split(separator: ",").compactMap { AppTab(rawValue: String($0)) }
        tabs = AppTab.normalized(savedTabs.isEmpty ? AppTab.defaultTabs : savedTabs)
        ThemeStore.current = colorTheme
        if let data = defaults.data(forKey: "baseCurrency"),
           let saved = try? JSONDecoder().decode(BaseCurrencySetting.self, from: data), saved.quote.rate > 0 {
            baseCurrency = saved
        } else {
            baseCurrency = BaseCurrencySetting(currency: .EUR, quote: RateQuote(rate: Money.rateOne, date: Money.localDate(), source: "1:1"))
        }
    }

    // MARK: Язык и форматирование

    var isEnglish: Bool {
        switch language {
        case .ru: false
        case .en: true
        case .system: !(Locale.preferredLanguages.first ?? "ru").hasPrefix("ru")
        }
    }

    var locale: Locale { Locale(identifier: isEnglish ? "en_GB" : "ru_RU") }

    var colorScheme: ColorScheme? {
        switch theme {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    /// Перевод строки интерфейса. Ключ — русский текст (как в веб-версии).
    func tr(_ text: String) -> String { L10n.tr(text, english: isEnglish) }

    /// Деньги. Без `currency` сумма в EUR пересчитывается в основную валюту.
    func money(_ minor: Int, _ currency: Currency? = nil, whole: Bool = false) -> String {
        if maskAmounts { return "••••" }
        let code = currency ?? baseCurrency.currency
        let value = currency == nil ? Money.applyRate(minor, baseCurrency.quote.rate) : minor
        let decimal = Decimal(value) / 100
        return decimal.formatted(.currency(code: code.rawValue).locale(locale).precision(.fractionLength(whole ? 0 : 2)))
    }

    func compact(_ minor: Int) -> String {
        if maskAmounts { return "•••" }
        let value = Double(Money.applyRate(minor, baseCurrency.quote.rate)) / 100
        return value.formatted(.number.notation(.compactName).locale(locale))
    }

    func date(_ isoDay: String, _ style: Date.FormatStyle.DateStyle = .abbreviated) -> String {
        guard let d = Self.dayParser.date(from: isoDay) else { return isoDay }
        return d.formatted(Date.FormatStyle(date: style, time: .omitted).locale(locale))
    }

    func dayMonth(_ isoDay: String) -> String {
        guard let d = Self.dayParser.date(from: isoDay) else { return isoDay }
        return d.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    static let dayParser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        f.defaultDate = nil
        return f
    }()
}
