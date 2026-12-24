import Foundation

// CAPITAL OS — доменная модель (порт src/core/types.ts).
//
// Единицы измерения:
//  • деньги — целые минимальные единицы (центы): 12,34 € → 1234;
//  • курсы — целые миллионные доли: 1,085 → 1_085_000 (Money.rateOne = 1.0);
//  • учётная валюта книги — EUR; Account.rate — EUR за 1 единицу валюты счёта.
// JSON-формат полностью совместим с веб-версией (экспорт/импорт между платформами).

public enum Currency: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case EUR, USD, RUB, AED, CNY, GBP, CHF
    public var id: String { rawValue }
}

public enum EntryKind: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case income, expense, transfer, lend, borrow, repay
    public var id: String { rawValue }

    /// Русское название — оно же ключ локализации.
    public var label: String {
        switch self {
        case .income: "Доход"
        case .expense: "Расход"
        case .transfer: "Перевод"
        case .lend: "Выдача займа"
        case .borrow: "Получение займа"
        case .repay: "Погашение"
        }
    }

    public var isLoan: Bool { self == .lend || self == .borrow }
}

public enum Priority: String, CaseIterable, Sendable, Identifiable {
    case low, medium, high
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .low: "Низкий"
        case .medium: "Средний"
        case .high: "Высокий"
        }
    }
}

public struct Account: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// Финансовое пространство: «Личные», «Бизнес», …
    public var space: String
    public var type: String
    public var currency: Currency
    /// Начальный остаток в минимальных единицах валюты счёта.
    public var opening: Int
    /// EUR за 1 единицу валюты счёта (миллионные доли). Для EUR — Money.rateOne.
    public var rate: Int
    /// Дата начального остатка YYYY-MM-DD.
    public var date: String
    public var rateSource: String?
    public var rateDate: String?

    public init(id: String = UUID().uuidString.lowercased(), name: String, space: String, type: String,
                currency: Currency, opening: Int, rate: Int, date: String,
                rateSource: String? = nil, rateDate: String? = nil) {
        self.id = id; self.name = name; self.space = space; self.type = type; self.currency = currency
        self.opening = opening; self.rate = rate; self.date = date
        self.rateSource = rateSource; self.rateDate = rateDate
    }
}

public struct Entry: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var kind: EntryKind
    public var account: String
    /// Сумма в валюте счёта (минимальные единицы, > 0).
    public var amount: Int
    public var title: String
    public var category: String
    /// Момент операции, ISO 8601 UTC ("2025-03-10T12:00:00.000Z").
    public var date: String
    /// Учётная локальная дата YYYY-MM-DD.
    public var booked: String?
    public var target: String
    public var received: Int
    public var note: String
    public var tags: String
    public var loan: String
    public var due: String

    // Мультивалютная операция
    public var original: Int?
    public var currency: Currency?
    public var fx: Int?
    public var fxDate: String?
    public var fxSource: String?

    // Долг-обязательство (без движения денег)
    public var recognition: String?
    public var counterparty: String?
    public var personNote: String?
    public var priority: String?

    public init(id: String = UUID().uuidString.lowercased(), kind: EntryKind, account: String, amount: Int,
                title: String = "", category: String = "", date: String, booked: String? = nil,
                target: String = "", received: Int = 0, note: String = "", tags: String = "",
                loan: String = "", due: String = "") {
        self.id = id; self.kind = kind; self.account = account; self.amount = amount
        self.title = title; self.category = category; self.date = date; self.booked = booked
        self.target = target; self.received = received; self.note = note; self.tags = tags
        self.loan = loan; self.due = due
    }

    public var isObligation: Bool { recognition == "obligation" }
}

/// Неизменяемая книга. Индексы строятся один раз при создании (O(n)),
/// поэтому поиск счёта, займа и сумм погашений — O(1).
public struct Book: Sendable, Equatable {
    public let accounts: [Account]
    public let entries: [Entry]
    let index: BookIndex

    public init(accounts: [Account] = [], entries: [Entry] = []) {
        self.accounts = accounts
        self.entries = entries
        self.index = BookIndex(accounts: accounts, entries: entries)
    }

    public static let empty = Book()

    public static func == (lhs: Book, rhs: Book) -> Bool {
        lhs.accounts == rhs.accounts && lhs.entries == rhs.entries
    }

    /// Первый счёт с таким id (как Array.find в веб-версии).
    public func account(_ id: String) -> Account? { index.accountByID[id] }
    /// Первая операция с таким id.
    public func entry(_ id: String) -> Entry? { index.entryByID[id] }
}

extension Book: Codable {
    enum CodingKeys: String, CodingKey { case accounts, entries }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(accounts: try c.decode([Account].self, forKey: .accounts),
                  entries: try c.decode([Entry].self, forKey: .entries))
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(accounts, forKey: .accounts)
        try c.encode(entries, forKey: .entries)
    }
}

final class BookIndex: Sendable {
    let accountByID: [String: Account]
    let entryByID: [String: Entry]
    /// Сумма погашений по id займа (в валюте займа).
    let repaid: [String: Int]

    init(accounts: [Account], entries: [Entry]) {
        accountByID = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        entryByID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var repaid: [String: Int] = [:]
        for e in entries where e.kind == .repay { repaid[e.loan, default: 0] += e.original ?? e.amount }
        self.repaid = repaid
    }
}

public struct Summary: Equatable, Sendable {
    public var cash = 0
    public var assets = 0
    public var liabilities = 0
    public var net = 0
    public var income = 0
    public var expense = 0
    public var flow = 0
    /// Норма накоплений, % или nil, если доходов нет.
    public var savings: Double?
    public init() {}
}

public struct RateQuote: Codable, Equatable, Sendable {
    public var rate: Int
    public var date: String
    public var source: String
    public init(rate: Int, date: String, source: String) { self.rate = rate; self.date = date; self.source = source }
}

public struct BaseCurrencySetting: Codable, Equatable, Sendable {
    public var currency: Currency
    /// Курс EUR → основная валюта.
    public var quote: RateQuote
    public init(currency: Currency, quote: RateQuote) { self.currency = currency; self.quote = quote }
}

public struct VersionedBook: Codable, Equatable, Sendable {
    public var version: Int
    public var book: Book
    public init(version: Int, book: Book) { self.version = version; self.book = book }
}

/// Ошибка ядра. `key` — русский текст, он же ключ локализации (как в веб-версии).
public struct LedgerError: Error, Equatable, LocalizedError, Sendable {
    public let key: String
    public init(_ key: String) { self.key = key }
    public var errorDescription: String? { key }
}
