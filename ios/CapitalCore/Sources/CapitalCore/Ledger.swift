import Foundation

/// Финансовое ядро (порт src/core/ledger.ts). Поведение сверяется с веб-версией тестом
/// CrossPlatformTests на общих JSON-фикстурах, которые генерирует scripts/generate-swift-fixtures.ts.
public enum Ledger {
    public static let clockToleranceSeconds: TimeInterval = 14 * 3600

    // MARK: Вспомогательное

    public static func bookedDate(_ e: Entry) -> String { e.booked.flatMap { $0.isEmpty ? nil : $0 } ?? String(e.date.prefix(10)) }

    /// Остаток долга в валюте займа.
    public static func outstanding(_ loan: Entry, in book: Book) -> Int {
        (loan.original ?? loan.amount) - (book.index.repaid[loan.id] ?? 0)
    }

    public static func entryCurrency(_ e: Entry, in book: Book) -> Currency? {
        e.currency ?? book.account(e.account)?.currency
    }

    /// Остаток долга в учётной валюте (EUR).
    public static func outstandingBase(_ loan: Entry, in book: Book) -> Int {
        guard let account = book.account(loan.account) else { return 0 }
        return Money.applyRate(Money.applyRate(outstanding(loan, in: book), loan.fx ?? Money.rateOne), account.rate)
    }

    public static func title(_ e: Entry) -> String {
        let t = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let c = e.category.trimmingCharacters(in: .whitespacesAndNewlines)
        return c.isEmpty ? e.kind.label : c
    }

    public enum DebtStatus: String, CaseIterable, Sendable {
        case active = "Активная"
        case partial = "Частично погашенная"
        case overdue = "Просроченная"
        case repaid = "Погашенная"
    }

    public static func debtStatus(_ loan: Entry, in book: Book, today: String = Money.localDate()) -> DebtStatus {
        let left = outstanding(loan, in: book)
        if left == 0 { return .repaid }
        if !loan.due.isEmpty && loan.due < today { return .overdue }
        if left < (loan.original ?? loan.amount) { return .partial }
        return .active
    }

    /// Влияние операции на остаток её счёта (в валюте счёта).
    public static func signedAmount(_ e: Entry, in book: Book) -> Int {
        if e.isObligation { return 0 }
        let inflow = e.kind == .income || e.kind == .borrow || (e.kind == .repay && book.entry(e.loan)?.kind == .lend)
        return inflow ? e.amount : -e.amount
    }

    /// Остатки по счетам в валютах счетов.
    public static func balances(_ book: Book) -> [String: Int] {
        var result = Dictionary(book.accounts.map { ($0.id, $0.opening) }, uniquingKeysWith: { _, last in last })
        for e in book.entries {
            result[e.account, default: 0] += signedAmount(e, in: book)
            if e.kind == .transfer { result[e.target, default: 0] += e.received }
        }
        return result
    }

    // MARK: Сводка

    /// Сводка на дату `asOf` для пространства `space` ("" — все). `from` — начало периода
    /// доходов/расходов: nil → начало месяца `asOf`, "" → всё время. Результат в EUR.
    public static func summarize(_ book: Book, space: String = "", asOf: String = Money.localDate(), from: String? = nil) -> Summary {
        let from = from ?? (String(asOf.prefix(7)) + "-01")
        let scoped = Book(accounts: book.accounts.filter { $0.date <= asOf },
                          entries: book.entries.filter { bookedDate($0) <= asOf })
        let balances = balances(scoped)
        var s = Summary()
        for account in scoped.accounts where space.isEmpty || account.space == space {
            let balance = Money.applyRate(balances[account.id] ?? 0, account.rate)
            s.cash += balance
            s.assets += max(balance, 0)
            s.liabilities += max(-balance, 0)
            for e in scoped.entries {
                if e.account == account.id {
                    let base = Money.applyRate(e.amount, account.rate)
                    if e.kind == .lend { s.assets += outstandingBase(e, in: scoped) }
                    if e.kind == .borrow { s.liabilities += outstandingBase(e, in: scoped) }
                    if bookedDate(e) >= from {
                        if e.kind == .income { s.income += base }
                        if e.kind == .expense { s.expense += base }
                        if e.kind != .transfer || (!space.isEmpty && book.account(e.target)?.space != space) {
                            s.flow += Money.applyRate(signedAmount(e, in: scoped), account.rate)
                        }
                    }
                }
                if e.kind == .transfer, e.target == account.id, !space.isEmpty,
                   book.account(e.account)?.space != space, bookedDate(e) >= from {
                    s.flow += Money.applyRate(e.received, account.rate)
                }
            }
        }
        s.net = s.assets - s.liabilities
        s.savings = s.income != 0 ? Double(s.income - s.expense) / Double(s.income) * 100 : nil
        return s
    }

    // MARK: Проверка целостности

    private static func isSafeAmount(_ n: Int?) -> Bool {
        guard let n else { return false }
        return n > 0 && n <= Money.maxAmount
    }

    private static func isBlank(_ s: String?) -> Bool {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func isISODay(_ s: String?) -> Bool {
        guard let s, s.count == 10 else { return false }
        let chars = Array(s.unicodeScalars)
        for (i, c) in chars.enumerated() {
            if i == 4 || i == 7 { if c != "-" { return false } } else if !(c.value >= 48 && c.value <= 57) { return false }
        }
        return true
    }

    /// Полная проверка книги. Тексты ошибок совпадают с веб-версией.
    public static func validate(_ book: Book, now: Date = Date(), timeZone: TimeZone = .current) throws {
        var ids = Set<String>()
        var turnover = Decimal(0)
        let turnoverLimit = Decimal(9_007_199_254_740_991) * Decimal(1_000_000)
        func track(_ amount: Int, _ rate: Int) throws {
            turnover += Decimal(abs(amount)) * Decimal(max(Money.rateOne, rate))
            if turnover > turnoverLimit { throw LedgerError("Общий оборот книги превышает точный диапазон учёта") }
        }
        let latestAccountDate = Money.localDate(now.addingTimeInterval(clockToleranceSeconds), timeZone: timeZone)

        for a in book.accounts {
            if ids.contains(a.id) || isBlank(a.name) || isBlank(a.space) || abs(a.opening) > Money.maxAmount
                || a.rate < 1 || a.rate > 100_000_000 || (a.currency == .EUR && a.rate != Money.rateOne)
                || a.date.isEmpty || a.date > latestAccountDate {
                throw LedgerError("Проверьте параметры счёта")
            }
            if let rateDate = a.rateDate, !rateDate.isEmpty, rateDate > a.date || (a.rateSource ?? "").isEmpty {
                throw LedgerError("Проверьте курс и дату курса")
            }
            try track(a.opening, a.rate)
            ids.insert(a.id)
        }

        let nowMs = now.timeIntervalSince1970
        for e in book.entries {
            let account = book.account(e.account)
            let target = book.account(e.target)
            if ids.contains(e.id) { throw LedgerError("Идентификатор уже используется") }
            guard let account else { throw LedgerError("Выберите существующий счёт") }
            if isBlank(e.title) && (!(e.kind == .income || e.kind == .expense) || isBlank(e.category)) {
                throw LedgerError("Введите описание операции")
            }
            if !isSafeAmount(e.amount) { throw LedgerError("Введите положительную сумму в пределах лимита") }
            let moment = ISODate.parse(e.date)
            let booked = bookedDate(e)
            if moment == nil || booked < account.date { throw LedgerError("Дата операции раньше открытия счёта") }
            if let moment, moment.timeIntervalSince1970 > nowMs + 60 { throw LedgerError("Дата операции находится в будущем") }
            if e.original != nil || e.currency != nil || e.fx != nil {
                let valid: Bool = {
                    guard let currency = e.currency, isSafeAmount(e.original), isSafeAmount(e.fx),
                          let original = e.original, let fx = e.fx else { return false }
                    if Money.applyRate(original, fx) != e.amount { return false }
                    if currency == account.currency && fx != Money.rateOne { return false }
                    if isBlank(e.fxSource) || !isISODay(e.fxDate) { return false }
                    return (e.fxDate ?? "") <= booked
                }()
                if !valid { throw LedgerError("Проверьте курс и дату курса") }
            }
            if let recognition = e.recognition, !recognition.isEmpty,
               !e.kind.isLoan || recognition != "obligation" || isBlank(e.counterparty)
                || !["low", "medium", "high"].contains(e.priority ?? "") || e.due.isEmpty {
                throw LedgerError("Проверьте параметры долга")
            }
            ids.insert(e.id)
            if e.kind != .transfer && (e.target != "" || e.received != 0) { throw LedgerError("Лишние параметры перевода") }
            if e.kind != .repay && e.loan != "" { throw LedgerError("Лишняя ссылка на заём") }
            if !e.due.isEmpty && e.due < booked { throw LedgerError("Срок погашения раньше выдачи займа") }
            if e.kind == .transfer {
                guard let target, target.id != account.id, booked >= target.date, isSafeAmount(e.received),
                      !(account.currency == target.currency && e.amount != e.received)
                else { throw LedgerError("Проверьте счёт зачисления и сумму перевода") }
            }
            try track(e.amount, account.rate)
            if e.kind == .transfer, let target { try track(e.received, target.rate) }
            if e.kind == .repay {
                guard let loan = book.entry(e.loan), loan.kind.isLoan,
                      let loanCurrency = entryCurrency(loan, in: book), loanCurrency == entryCurrency(e, in: book),
                      loan.date <= e.date
                else { throw LedgerError("Платёж должен соответствовать займу и его дате") }
            }
            if e.kind.isLoan && outstanding(e, in: book) < 0 { throw LedgerError("Сумма платежей превышает долг") }
        }
    }

    // MARK: Изменения (книга неизменяема — возвращается новая)

    public static func upserting(_ account: Account, in book: Book, now: Date = Date()) throws -> Book {
        let next = Book(accounts: book.accounts.filter { $0.id != account.id } + [account], entries: book.entries)
        try validate(next, now: now)
        return next
    }

    public static func upserting(_ entry: Entry, in book: Book, now: Date = Date()) throws -> Book {
        let next = Book(accounts: book.accounts, entries: book.entries.filter { $0.id != entry.id } + [entry])
        try validate(next, now: now)
        return next
    }

    public static func removingEntry(_ id: String, from book: Book, now: Date = Date()) throws -> Book {
        if book.entries.contains(where: { $0.loan == id }) { throw LedgerError("Сначала удалите связанные платежи") }
        let next = Book(accounts: book.accounts, entries: book.entries.filter { $0.id != id })
        try validate(next, now: now)
        return next
    }
}
