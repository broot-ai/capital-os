import Foundation
import FoundationModels
import CapitalCore

/// Описание результата для встроенной модели Apple Intelligence (генерация строго по структуре).
@Generable
struct AIScannedOperations {
    @Guide(description: "Все финансовые операции, найденные в тексте. Пустой список, если операций нет.", .maximumCount(40))
    var operations: [AIScannedOperation]
}

@Generable
struct AIScannedOperation {
    @Guide(description: "income — деньги пришли (зачисление, пополнение, зарплата, возврат); expense — деньги ушли (покупка, списание, оплата, перевод другому человеку)",
           .anyOf(["income", "expense"]))
    var kind: String
    @Guide(description: "Сумма операции без знака и без валюты, например 1234.56")
    var amount: Double
    @Guide(description: "Код валюты ISO 4217: EUR, USD, RUB, AED, CNY, GBP или CHF. Если не указана — пустая строка")
    var currency: String
    @Guide(description: "Магазин, контрагент или назначение платежа, коротко")
    var title: String
    @Guide(description: "Категория: Продукты, Кафе, Транспорт, Подписки, Услуги, Зарплата, Здоровье, Дом, Развлечения, Переводы или Другое")
    var category: String
    @Guide(description: "Дата операции в формате YYYY-MM-DD, если она есть в тексте, иначе пустая строка")
    var date: String
}

/// Извлечение операций из распознанного текста (экран банка, чек, SMS, выписка).
/// 1) Apple Intelligence на устройстве (Foundation Models) — если доступна;
/// 2) иначе — разбор по шаблонам (суммы с валютой, знак, даты).
/// Данные никуда не отправляются: обе ветки работают только на iPhone.
enum TransactionExtractor {
    enum Engine { case appleIntelligence, patterns }

    static var engine: Engine {
        if case .available = SystemLanguageModel.default.availability { return .appleIntelligence }
        return .patterns
    }

    static func extract(from text: String, defaultCurrency: Currency, now: Date = Date()) async -> [QuickEntryService.Draft] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if engine == .appleIntelligence, let ai = try? await extractWithModel(String(trimmed.prefix(6_000)), defaultCurrency: defaultCurrency, now: now), !ai.isEmpty {
            return ai
        }
        return extractWithPatterns(trimmed, defaultCurrency: defaultCurrency, now: now)
    }

    // MARK: Apple Intelligence

    private static func extractWithModel(_ text: String, defaultCurrency: Currency, now: Date) async throws -> [QuickEntryService.Draft] {
        let session = LanguageModelSession(instructions: """
            Ты разбираешь текст, распознанный с экрана банковского приложения, чека, SMS или выписки.
            Найди только реальные финансовые операции (покупки, списания, зачисления, переводы).
            Не считай операциями остатки на счёте, лимиты, кэшбэк-баллы, номера карт, телефоны и даты без суммы.
            Сегодня \(Money.localDate(now)).
            """)
        let response = try await session.respond(to: text, generating: AIScannedOperations.self)
        return response.content.operations.compactMap { op in
            guard op.amount > 0, let amount = try? QuickEntryService.minor(op.amount) else { return nil }
            return QuickEntryService.Draft(
                kind: op.kind == "income" ? .income : .expense, amount: amount,
                currency: Currency(rawValue: op.currency.uppercased()) ?? defaultCurrency,
                title: op.title, category: op.category,
                date: DayFormat.parse(op.date).map { min($0, now) } ?? now)
        }
    }

    // MARK: Шаблоны

    private static let currencySymbols: [(String, Currency)] = [
        ("€", .EUR), ("EUR", .EUR), ("евро", .EUR), ("$", .USD), ("USD", .USD), ("₽", .RUB), ("RUB", .RUB), ("руб", .RUB),
        ("р.", .RUB), ("AED", .AED), ("дирх", .AED), ("¥", .CNY), ("CNY", .CNY), ("юан", .CNY), ("£", .GBP), ("GBP", .GBP),
        ("CHF", .CHF),
    ]

    static func extractWithPatterns(_ text: String, defaultCurrency: Currency, now: Date) -> [QuickEntryService.Draft] {
        let amountPattern = #"([+\-−–]?)\s?(\d{1,3}(?:[   .,]\d{3})+|\d+)(?:[.,](\d{1,2}))?\s?(€|\$|₽|£|¥|EUR|USD|RUB|GBP|CHF|AED|CNY|руб\.?|р\.|евро)?"#
        guard let regex = try? NSRegularExpression(pattern: amountPattern, options: [.caseInsensitive]) else { return [] }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var result: [QuickEntryService.Draft] = []
        var lastDate: Date?
        for (i, line) in lines.enumerated() {
            if let d = parseDate(line, now: now) { lastDate = d }
            let ns = line as NSString
            for m in regex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                let sign = ns.substring(with: m.range(at: 1))
                let wholeRaw = ns.substring(with: m.range(at: 2))
                let fraction = m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)) : ""
                let symbol = m.range(at: 4).location != NSNotFound ? ns.substring(with: m.range(at: 4)) : ""
                // Сумма без валюты и без знака — скорее всего не деньги (номер, время, количество).
                guard !symbol.isEmpty || !sign.isEmpty else { continue }
                let whole = wholeRaw.filter(\.isNumber)
                guard let value = try? Money.parseMinor(whole + (fraction.isEmpty ? "" : "." + fraction)), value > 0 else { continue }
                let currency = currencySymbols.first { symbol.lowercased().hasPrefix($0.0.lowercased()) }?.1 ?? defaultCurrency
                let lower = line.lowercased()
                let incomeWords = ["зачисл", "пополн", "поступ", "зарплат", "возврат", "получен", "income", "received", "refund", "salary"]
                let isIncome = sign == "+" || incomeWords.contains { lower.contains($0) }
                var title = ns.replacingCharacters(in: m.range, with: "").trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                if title.count < 2, i > 0 { title = lines[i - 1] }
                result.append(QuickEntryService.Draft(kind: isIncome ? .income : .expense, amount: value, currency: currency,
                                                      title: String(title.prefix(80)), category: "", date: lastDate ?? now))
            }
        }
        return result
    }

    private static func parseDate(_ line: String, now: Date) -> Date? {
        let pattern = #"(\d{1,2})[./](\d{1,2})[./](\d{2,4})"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) else { return nil }
        let ns = line as NSString
        guard let day = Int(ns.substring(with: m.range(at: 1))), let month = Int(ns.substring(with: m.range(at: 2))),
              var year = Int(ns.substring(with: m.range(at: 3))) else { return nil }
        if year < 100 { year += 2000 }
        let date = Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
        return date.map { min($0, now) }
    }
}
