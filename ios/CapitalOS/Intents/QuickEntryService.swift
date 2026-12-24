import Foundation
import CapitalCore

/// Добавление операций без формы: Siri, «Команды», ИИ-сканер.
/// Все проверки — те же, что в форме (ядро Ledger.validate), плюс защита от дублей.
@MainActor
enum QuickEntryService {
    struct Draft: Identifiable, Equatable {
        var id = UUID()
        var kind: EntryKind = .expense
        /// Сумма в минимальных единицах валюты операции.
        var amount: Int
        var currency: Currency?
        var title: String = ""
        var category: String = ""
        var date: Date = Date()
        var note: String = ""
    }

    static func defaultAccount(_ book: Book, currency: Currency? = nil) -> Account? {
        if let currency, let same = book.accounts.first(where: { $0.currency == currency }) { return same }
        return book.accounts.first
    }

    /// Сумма из Siri/«Команд» (Double) → минимальные единицы без ошибок округления.
    nonisolated static func minor(_ value: Double) throws -> Int {
        try Money.parseMinor(String(format: "%.2f", abs(value)))
    }

    /// Похожая операция уже есть: та же дата, сумма и описание.
    static func isDuplicate(_ draft: Draft, account: Account, in book: Book) -> Bool {
        let day = Money.localDate(draft.date)
        return book.entries.contains { e in
            e.account == account.id && Ledger.bookedDate(e) == day && (e.original ?? e.amount) == draft.amount
                && e.kind == draft.kind
                && Ledger.title(e).localizedCaseInsensitiveCompare(draft.title.isEmpty ? Ledger.title(e) : draft.title) == .orderedSame
        }
    }

    /// Собрать операцию (с курсом, если валюта отличается от валюты счёта) и сохранить.
    @discardableResult
    static func add(_ draft: Draft, account: Account, target: Account? = nil, received: Int? = nil,
                    store: LedgerStore? = nil, settings: AppSettings? = nil) async throws -> Entry {
        let store = store ?? .shared
        let settings = settings ?? .shared
        let currency = draft.currency ?? account.currency
        let date = min(draft.date, Date())
        let booked = Money.localDate(date)
        var entry = Entry(kind: draft.kind, account: account.id, amount: draft.amount,
                          title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                          category: draft.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              ? settings.tr(draft.kind.label) : draft.category,
                          date: ISODate.string(date), booked: booked, note: draft.note)
        if currency != account.currency && draft.kind != .transfer {
            let quote = try await RateService.fetch(from: currency, to: account.currency, asOf: booked)
            entry.original = draft.amount
            entry.currency = currency
            entry.fx = quote.rate
            entry.fxDate = quote.date
            entry.fxSource = quote.source
            entry.amount = Money.applyRate(draft.amount, quote.rate)
        }
        if draft.kind == .transfer {
            guard let target, target.id != account.id else { throw LedgerError("Проверьте счёт зачисления и сумму перевода") }
            entry.target = target.id
            if target.currency == account.currency {
                entry.received = entry.amount
            } else if let received {
                entry.received = received
            } else {
                let quote = try await RateService.fetch(from: account.currency, to: target.currency, asOf: booked)
                entry.received = Money.applyRate(entry.amount, quote.rate)
            }
        }
        try store.save(entry)
        return entry
    }
}
