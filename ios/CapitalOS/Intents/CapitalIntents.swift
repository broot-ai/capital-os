import AppIntents
import Foundation
import UniformTypeIdentifiers
import CapitalCore

// Siri, «Команды», Spotlight и связки с другими приложениями.
// Все действия выполняются в процессе приложения с той же книгой и теми же проверками, что и интерфейс.

// MARK: Перечисления

enum EntryKindAppEnum: String, AppEnum {
    case expense, income, transfer
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Тип операции"
    static var caseDisplayRepresentations: [EntryKindAppEnum: DisplayRepresentation] = [
        .expense: DisplayRepresentation(title: "Расход", image: .init(systemName: "minus.circle")),
        .income: DisplayRepresentation(title: "Доход", image: .init(systemName: "plus.circle")),
        .transfer: DisplayRepresentation(title: "Перевод", image: .init(systemName: "arrow.left.arrow.right")),
    ]
    var kind: EntryKind { EntryKind(rawValue: rawValue) ?? .expense }
}

enum CurrencyAppEnum: String, AppEnum {
    case EUR, USD, RUB, AED, CNY, GBP, CHF
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Валюта"
    static var caseDisplayRepresentations: [CurrencyAppEnum: DisplayRepresentation] = [
        .EUR: "EUR — евро", .USD: "USD — доллар США", .RUB: "RUB — рубль", .AED: "AED — дирхам ОАЭ",
        .CNY: "CNY — юань", .GBP: "GBP — фунт", .CHF: "CHF — франк",
    ]
    var currency: Currency { Currency(rawValue: rawValue) ?? .EUR }
}

enum MetricAppEnum: String, AppEnum {
    case balance, netWorth, income, expense, savings, iOwe, owedToMe
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Показатель"
    static var caseDisplayRepresentations: [MetricAppEnum: DisplayRepresentation] = [
        .balance: "Общий баланс", .netWorth: "Чистый капитал", .income: "Доходы за месяц", .expense: "Расходы за месяц",
        .savings: "Норма накоплений", .iOwe: "Я должен", .owedToMe: "Мне должны",
    ]
}

enum DebtDirectionAppEnum: String, AppEnum {
    case iOwe, owedToMe
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Направление долга"
    static var caseDisplayRepresentations: [DebtDirectionAppEnum: DisplayRepresentation] = [
        .iOwe: "Я должен", .owedToMe: "Мне должны",
    ]
}

enum SectionAppEnum: String, AppEnum {
    case overview, transactions, accounts, analytics, debts, profile
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Раздел"
    static var caseDisplayRepresentations: [SectionAppEnum: DisplayRepresentation] = [
        .overview: "Обзор", .transactions: "Операции", .accounts: "Счета", .analytics: "Аналитика", .debts: "Долги", .profile: "Профиль",
    ]
}

// MARK: Долг как сущность

struct LoanEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Долг"
    static var defaultQuery = LoanEntityQuery()
    var id: String
    var title: String
    var detail: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)", subtitle: "\(detail)") }
}

struct LoanEntityQuery: EntityStringQuery {
    @MainActor private func all() -> [LoanEntity] {
        let book = LedgerStore.shared.book
        let settings = AppSettings.shared
        return book.entries.filter { $0.kind.isLoan && Ledger.outstanding($0, in: book) > 0 }.map { l in
            LoanEntity(id: l.id, title: Ledger.title(l),
                       detail: settings.money(Ledger.outstanding(l, in: book), Ledger.entryCurrency(l, in: book))
                           + (l.due.isEmpty ? "" : " · " + settings.date(l.due)))
        }
    }
    func entities(for identifiers: [String]) async throws -> [LoanEntity] { await all().filter { identifiers.contains($0.id) } }
    func entities(matching string: String) async throws -> [LoanEntity] { await all().filter { $0.title.localizedCaseInsensitiveContains(string) } }
    func suggestedEntities() async throws -> [LoanEntity] { await all() }
}

@MainActor
private func resolveAccount(_ entity: AccountEntity?, currency: Currency? = nil) throws -> Account {
    let book = LedgerStore.shared.book
    if let entity, let account = book.account(entity.id) { return account }
    guard let account = QuickEntryService.defaultAccount(book, currency: currency) else { throw LedgerError("Добавьте первый счёт.") }
    return account
}

@MainActor
private func tr(_ s: String) -> String { AppSettings.shared.tr(s) }

// MARK: Добавить операцию

struct AddTransactionIntent: AppIntent {
    static var title: LocalizedStringResource = "Добавить операцию"
    static var description = IntentDescription("Добавляет доход, расход или перевод. Сумма проверяется так же, как в форме приложения.")

    @Parameter(title: "Тип", default: .expense) var kind: EntryKindAppEnum
    @Parameter(title: "Сумма", inclusiveRange: (0.01, 10_000_000_000)) var amount: Double
    @Parameter(title: "Валюта") var currency: CurrencyAppEnum?
    @Parameter(title: "Счёт") var account: AccountEntity?
    @Parameter(title: "Куда перевести") var target: AccountEntity?
    @Parameter(title: "Описание") var details: String?
    @Parameter(title: "Категория") var category: String?
    @Parameter(title: "Дата") var date: Date?
    @Parameter(title: "Комментарий") var comment: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Добавить \(\.$kind) \(\.$amount) \(\.$currency) на \(\.$account)") {
            \.$details
            \.$category
            \.$target
            \.$date
            \.$comment
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let cur = currency?.currency
        let acc = try resolveAccount(account, currency: cur)
        let tgt = try target.map { try resolveAccount($0) }
        let draft = QuickEntryService.Draft(kind: kind.kind, amount: try QuickEntryService.minor(amount), currency: cur,
                                            title: details ?? "", category: category ?? "", date: date ?? Date(), note: comment ?? "")
        let entry = try await QuickEntryService.add(draft, account: acc, target: tgt)
        let s = AppSettings.shared
        let text = tr(entry.kind.label) + " " + s.money(entry.original ?? entry.amount, Ledger.entryCurrency(entry, in: LedgerStore.shared.book))
            + " · " + acc.name
        return .result(value: entry.id, dialog: IntentDialog(stringLiteral: tr("Готово") + ": " + text))
    }
}

// MARK: Показатели

struct GetFinanceSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Финансовый показатель"
    static var description = IntentDescription("Возвращает баланс, капитал, доходы, расходы, норму накоплений или долги в основной валюте.")

    @Parameter(title: "Показатель", default: .balance) var metric: MetricAppEnum

    static var parameterSummary: some ParameterSummary { Summary("Получить \(\.$metric)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let book = LedgerStore.shared.book
        let s = AppSettings.shared
        let summary = Ledger.summarize(book)
        let debts: (EntryKind) -> Int = { k in book.entries.filter { $0.kind == k }.reduce(0) { $0 + Ledger.outstandingBase($1, in: book) } }
        let eur: Int
        switch metric {
        case .balance: eur = summary.cash
        case .netWorth: eur = summary.net
        case .income: eur = summary.income
        case .expense: eur = summary.expense
        case .iOwe: eur = debts(.borrow)
        case .owedToMe: eur = debts(.lend)
        case .savings:
            let value = summary.savings ?? 0
            return .result(value: value, dialog: IntentDialog(stringLiteral: tr("Норма накоплений") + ": "
                + value.formatted(.number.precision(.fractionLength(0...1)).locale(s.locale)) + "%"))
        }
        let inBase = Money.applyRate(eur, s.baseCurrency.quote.rate)
        let label = MetricAppEnum.caseDisplayRepresentations[metric].map { String(localized: $0.title) } ?? ""
        let amountText = MoneyFormat.string(inBase, s.baseCurrency.currency.rawValue, locale: s.locale)
        return .result(value: Double(inBase) / 100, dialog: IntentDialog(stringLiteral: tr(label) + ": " + amountText))
    }
}

struct UpcomingPaymentsIntent: AppIntent {
    static var title: LocalizedStringResource = "Ближайшие платежи"
    static var description = IntentDescription("Список незакрытых долгов со сроком, ближайшие — первыми.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog {
        let book = LedgerStore.shared.book
        let s = AppSettings.shared
        let lines = book.entries.filter { $0.kind.isLoan && !$0.due.isEmpty && Ledger.outstanding($0, in: book) > 0 }
            .sorted { $0.due < $1.due }
            .map { l in "\(Ledger.title(l)) — \(s.money(Ledger.outstanding(l, in: book), Ledger.entryCurrency(l, in: book))), \(s.date(l.due))" }
        let dialog = lines.isEmpty ? tr("Платежей со сроком пока нет.") : lines.prefix(3).joined(separator: "\n")
        return .result(value: lines, dialog: IntentDialog(stringLiteral: dialog))
    }
}

// MARK: Долги

struct RecordDebtPaymentIntent: AppIntent {
    static var title: LocalizedStringResource = "Внести платёж по долгу"
    static var description = IntentDescription("Частичное или полное погашение. Переплата невозможна — ядро её отклонит.")

    @Parameter(title: "Долг") var loan: LoanEntity
    @Parameter(title: "Сумма (пусто — весь остаток)") var amount: Double?

    static var parameterSummary: some ParameterSummary { Summary("Внести платёж по \(\.$loan) \(\.$amount)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = LedgerStore.shared
        guard let l = store.book.entry(loan.id), let account = store.book.account(l.account) else { throw LedgerError("Выберите заём") }
        let left = Ledger.outstanding(l, in: store.book)
        let value = try amount.map(QuickEntryService.minor) ?? left
        var draft = QuickEntryService.Draft(kind: .repay, amount: value, currency: Ledger.entryCurrency(l, in: store.book),
                                            title: Ledger.title(l), category: tr("Погашение"))
        draft.date = max(Date(), ISODate.parse(l.date) ?? Date())
        var entry = Entry(kind: .repay, account: account.id, amount: value, title: draft.title, category: draft.category,
                          date: ISODate.string(Date()), booked: Money.localDate(), loan: l.id)
        if let fx = l.fx, let cur = l.currency {
            entry.original = value
            entry.currency = cur
            entry.fx = fx
            entry.fxDate = l.fxDate
            entry.fxSource = l.fxSource
            entry.amount = Money.applyRate(value, fx)
        }
        try store.save(entry)
        let remaining = Ledger.outstanding(l, in: store.book)
        let s = AppSettings.shared
        return .result(dialog: IntentDialog(stringLiteral: tr("Остаток") + ": " + s.money(remaining, Ledger.entryCurrency(l, in: store.book))))
    }
}

struct AddDebtIntent: AppIntent {
    static var title: LocalizedStringResource = "Добавить долг"
    static var description = IntentDescription("Записывает долг (я должен / мне должны) со сроком. По умолчанию — без движения денег.")

    @Parameter(title: "Направление", default: .iOwe) var direction: DebtDirectionAppEnum
    @Parameter(title: "Кто", default: "") var counterparty: String
    @Parameter(title: "Сумма") var amount: Double
    @Parameter(title: "Срок") var due: Date
    @Parameter(title: "Название") var details: String?
    @Parameter(title: "Счёт") var account: AccountEntity?
    @Parameter(title: "Деньги прошли через счёт", default: false) var moneyMoved: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$direction) \(\.$counterparty) \(\.$amount) до \(\.$due)") {
            \.$details
            \.$account
            \.$moneyMoved
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let acc = try resolveAccount(account)
        let value = try QuickEntryService.minor(amount)
        let who = counterparty.trimmingCharacters(in: .whitespaces)
        var entry = Entry(kind: direction == .iOwe ? .borrow : .lend, account: acc.id, amount: value,
                          title: (details?.isEmpty == false ? details! : who), category: tr("Заём"),
                          date: ISODate.string(Date()), booked: Money.localDate(), due: Money.localDate(due))
        entry.counterparty = who
        entry.priority = "medium"
        if !moneyMoved { entry.recognition = "obligation" }
        try LedgerStore.shared.save(entry)
        return .result(dialog: IntentDialog(stringLiteral: tr("Готово") + ": " + Ledger.title(entry) + " · " + AppSettings.shared.money(value, acc.currency)))
    }
}

// MARK: Распознать операции из текста (связка с SMS, уведомлениями банков, буфером обмена)

struct AddFromTextIntent: AppIntent {
    static var title: LocalizedStringResource = "Распознать операции из текста"
    static var description = IntentDescription("Находит в тексте (SMS банка, уведомление, выписка) суммы и добавляет операции. Повторы пропускаются.")

    @Parameter(title: "Текст", inputOptions: String.IntentInputOptions(multiline: true)) var text: String
    @Parameter(title: "Счёт") var account: AccountEntity?

    static var parameterSummary: some ParameterSummary { Summary("Распознать операции в \(\.$text) на \(\.$account)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let acc = try resolveAccount(account)
        let drafts = await TransactionExtractor.extract(from: text, defaultCurrency: acc.currency)
        var added = 0
        for d in drafts where !QuickEntryService.isDuplicate(d, account: acc, in: LedgerStore.shared.book) {
            if (try? await QuickEntryService.add(d, account: acc)) != nil { added += 1 }
        }
        return .result(value: added, dialog: IntentDialog(stringLiteral: tr("Добавлено операций") + ": \(added)"))
    }
}

// MARK: Экспорт, навигация, приватность

struct ExportDataIntent: AppIntent {
    static var title: LocalizedStringResource = "Экспорт данных"
    static var description = IntentDescription("Файл JSON со всеми счетами и операциями (совместим с веб-версией).")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let data = try LedgerStore.shared.exportData(base: AppSettings.shared.baseCurrency)
        return .result(value: IntentFile(data: data, filename: "capital-os-\(Money.localDate()).json", type: .json))
    }
}

struct OpenSectionIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть раздел"
    static var openAppWhenRun: Bool = true
    @Parameter(title: "Раздел", default: .overview) var section: SectionAppEnum

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingAction.post(DeepLink.tab(section.rawValue))
        return .result()
    }
}

struct ToggleHideAmountsIntent: AppIntent {
    static var title: LocalizedStringResource = "Скрыть или показать суммы"
    @Parameter(title: "Скрыть", default: true) var hide: Bool

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        AppSettings.shared.maskAmounts = hide
        WidgetSync.update(book: LedgerStore.shared.book, settings: AppSettings.shared)
        return .result(dialog: IntentDialog(stringLiteral: tr(hide ? "Суммы скрыты" : "Суммы показаны")))
    }
}

// MARK: Фразы Siri

struct CapitalShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTransactionIntent(), phrases: [
            "Добавь \(\.$kind) в \(.applicationName)",
            "Запиши операцию в \(.applicationName)",
            "Новая операция в \(.applicationName)",
        ], shortTitle: "Добавить операцию", systemImageName: "plus.circle")
        AppShortcut(intent: GetFinanceSummaryIntent(), phrases: [
            "Сколько у меня денег в \(.applicationName)",
            "Покажи \(\.$metric) в \(.applicationName)",
        ], shortTitle: "Финансовый показатель", systemImageName: "chart.line.uptrend.xyaxis")
        AppShortcut(intent: UpcomingPaymentsIntent(), phrases: [
            "Какие платежи в \(.applicationName)",
            "Ближайшие платежи в \(.applicationName)",
        ], shortTitle: "Ближайшие платежи", systemImageName: "calendar")
        AppShortcut(intent: RecordDebtPaymentIntent(), phrases: [
            "Внеси платёж по долгу в \(.applicationName)",
        ], shortTitle: "Внести платёж", systemImageName: "hand.raised.fingers.spread")
        AppShortcut(intent: AddDebtIntent(), phrases: [
            "Добавь долг в \(.applicationName)",
        ], shortTitle: "Добавить долг", systemImageName: "person.2")
        AppShortcut(intent: AddFromTextIntent(), phrases: [
            "Распознай операции в \(.applicationName)",
        ], shortTitle: "Распознать из текста", systemImageName: "text.magnifyingglass")
        AppShortcut(intent: OpenScannerIntent(), phrases: [
            "Сканируй операции в \(.applicationName)",
        ], shortTitle: "Сканер", systemImageName: "text.viewfinder")
        AppShortcut(intent: ExportDataIntent(), phrases: [
            "Экспортируй данные \(.applicationName)",
        ], shortTitle: "Экспорт", systemImageName: "square.and.arrow.up")
        AppShortcut(intent: ToggleHideAmountsIntent(), phrases: [
            "Скрой суммы в \(.applicationName)",
        ], shortTitle: "Скрыть суммы", systemImageName: "eye.slash")
        AppShortcut(intent: OpenSectionIntent(), phrases: [
            "Открой \(\.$section) в \(.applicationName)",
        ], shortTitle: "Открыть раздел", systemImageName: "square.grid.2x2")
    }

    static var shortcutTileColor: ShortcutTileColor = .purple
}
