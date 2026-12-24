import Foundation

/// Демонстрационная книга — та же, что в веб-версии (src/core/demo.ts).
public enum DemoBook {
    public static func make(now: Date = Date(), timeZone: TimeZone = .current) -> Book {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now) ?? now }

        let opened = Money.localDate(daysAgo(366), timeZone: timeZone)
        let accounts: [Account] = [
            ("main", "Основной счёт", "Личные", "Банк", 1_834_000),
            ("reserve", "Резерв", "Личные", "Накопления", 3_600_000),
            ("studio", "Studio North", "Бизнес", "Банк", 1_280_000),
            ("cash", "Наличные", "Личные", "Кошелёк", 85_000),
        ].map { Account(id: $0.0, name: $0.1, space: $0.2, type: $0.3, currency: .EUR, opening: $0.4, rate: Money.rateOne, date: opened) }

        var entries: [Entry] = []
        func add(_ days: Int, _ kind: EntryKind, _ amount: Int, _ title: String, _ category: String,
                 _ account: String = "main", target: String = "", received: Int = 0, due: String = "") {
            let day = daysAgo(days)
            let at = calendar.date(bySettingHour: days != 0 ? 14 : 0, minute: 0, second: 0, of: day) ?? day
            entries.append(Entry(id: "demo-\(entries.count)", kind: kind, account: account, amount: amount,
                                 title: title, category: category, date: ISODate.string(at),
                                 booked: Money.localDate(at, timeZone: timeZone), target: target, received: received, due: due))
        }

        var i = 180
        while i > 4 {
            add(i, .income, 68_000 + (i % 7) * 16_000, "Studio North", "Услуги", "studio")
            add(i - 2, .expense, 38_000 + (i % 5) * 12_000, "Поставщик", "Материалы", "studio")
            i -= 6
        }
        add(14, .borrow, 240_000, "Оборудование студии", "Заём", "studio", due: Money.localDate(daysAgo(-8), timeZone: timeZone))
        add(4, .income, 320_000, "Studio North", "Оплата проекта", "studio")
        add(3, .expense, 12_900, "Adobe Creative Cloud", "Подписки", "studio")
        add(2, .transfer, 65_000, "В резерв", "Перевод", "main", target: "reserve", received: 65_000)
        add(1, .expense, 8_490, "REWE", "Продукты")
        add(0, .income, 245_000, "Дизайн-консалтинг", "Услуги", "studio")
        return Book(accounts: accounts, entries: entries)
    }
}

/// Файл экспорта — совместим с веб-версией (src/data/exportData.ts), можно переносить данные в обе стороны.
public struct CapitalExport: Codable, Sendable {
    public var format = "capital-os.export"
    public var formatVersion = 1
    public var exportedAt: String
    public var bookVersion: Int
    public var baseCurrency: BaseCurrencySetting
    public var book: Book

    public init(book: Book, bookVersion: Int, baseCurrency: BaseCurrencySetting, now: Date = Date()) {
        self.exportedAt = ISODate.string(now)
        self.bookVersion = bookVersion
        self.baseCurrency = baseCurrency
        self.book = book
    }

    /// Разбор файла экспорта с проверкой формата и целостности книги.
    public static func decode(_ data: Data, now: Date = Date()) throws -> CapitalExport {
        let decoded: CapitalExport
        do { decoded = try JSONDecoder().decode(CapitalExport.self, from: data) } catch {
            throw LedgerError("Файл не распознан")
        }
        guard decoded.format == "capital-os.export", decoded.formatVersion == 1 else { throw LedgerError("Файл не распознан") }
        try Ledger.validate(decoded.book, now: now)
        return decoded
    }
}
