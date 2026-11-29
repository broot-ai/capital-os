import SwiftUI
import CapitalCore

/// Новая операция / редактирование. Поля и правила — как в веб-форме (EntryForm.tsx).
struct EntryFormView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let original: Entry?
    let loanForPayment: Entry?
    let obligationMode: Bool

    @State private var kind: EntryKind
    @State private var accountID: String
    @State private var targetID: String
    @State private var loanID: String
    @State private var chosenCurrency: Currency?
    @State private var amount: String
    @State private var received: String
    @State private var date: Date
    @State private var title: String
    @State private var category: String
    @State private var counterparty: String
    @State private var priority: Priority
    @State private var personNote: String
    @State private var hasDue: Bool
    @State private var due: Date
    @State private var note: String
    @State private var tags: String
    @State private var rate = RateInput()
    @State private var error: String?
    @FocusState private var amountFocused: Bool

    init(kind: EntryKind? = nil, loan: Entry? = nil, obligation: Bool = false, entry: Entry? = nil) {
        original = entry
        loanForPayment = loan
        obligationMode = obligation || entry?.isObligation == true
        _kind = State(initialValue: kind ?? entry?.kind ?? (obligation ? .borrow : .expense))
        _accountID = State(initialValue: loan?.account ?? entry?.account ?? "")
        _targetID = State(initialValue: entry?.target ?? "")
        _loanID = State(initialValue: loan?.id ?? entry?.loan ?? "")
        _chosenCurrency = State(initialValue: entry?.currency)
        _amount = State(initialValue: entry.map { Money.editableString($0.original ?? $0.amount) } ?? "")
        _received = State(initialValue: entry.map { $0.kind == .transfer ? Money.editableString($0.received) : "" } ?? "")
        _date = State(initialValue: entry.flatMap { ISODate.parse($0.date) } ?? Date())
        _title = State(initialValue: entry?.title ?? loan?.title ?? "")
        _category = State(initialValue: entry?.category ?? "")
        _counterparty = State(initialValue: entry?.counterparty ?? "")
        _priority = State(initialValue: entry?.priority.flatMap(Priority.init(rawValue:)) ?? .medium)
        _personNote = State(initialValue: entry?.personNote ?? "")
        _hasDue = State(initialValue: !(entry?.due.isEmpty ?? true) || obligation)
        _due = State(initialValue: entry.flatMap { AppSettings.dayParser.date(from: $0.due) } ?? Calendar.current.date(byAdding: .month, value: 1, to: Date())!)
        _note = State(initialValue: entry?.note ?? "")
        _tags = State(initialValue: entry?.tags ?? "")
        if let entry, let fx = entry.fx {
            _rate = State(initialValue: RateInput(rate: Money.editableString(fx, decimals: 6), date: AppSettings.dayParser.date(from: entry.fxDate ?? "") ?? Date(), source: entry.fxSource ?? "Manual"))
        }
    }

    // MARK: Производные

    private var book: Book { store.book }
    private var account: Account? { book.account(accountID) ?? book.accounts.first }
    private var target: Account? { book.account(targetID) ?? book.accounts.first { $0.id != account?.id } }
    private var openLoans: [Entry] {
        book.entries.filter { $0.kind.isLoan && (Ledger.outstanding($0, in: book) > 0 || original?.loan == $0.id) }
    }
    private var loan: Entry? { openLoans.first { $0.id == loanID } }
    private var isLoanKind: Bool { kind.isLoan }
    private var isObligation: Bool { isLoanKind && obligationMode }
    private var currency: Currency? {
        if kind == .repay, let loan { return Ledger.entryCurrency(loan, in: book) }
        if kind == .transfer { return account?.currency }
        return chosenCurrency ?? account?.currency
    }
    private var foreign: Bool { account != nil && currency != nil && currency != account?.currency }
    private var bookedDay: String { Money.localDate(date) }
    private var kinds: [EntryKind] { obligationMode ? [.borrow, .lend] : EntryKind.allCases }
    private var categories: [String] {
        var seen = Set<String>()
        return (["Продукты", "Услуги", "Зарплата", "Транспорт", "Подписки"].map(settings.tr) + book.entries.map(\.category))
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(settings.tr("Тип операции"), selection: $kind) {
                        ForEach(kinds) { k in
                            Text(settings.tr(isObligation ? (k == .borrow ? "Я должен" : "Мне должны") : k.label)).tag(k)
                        }
                    }
                    if kind == .repay {
                        Picker(settings.tr("Заём"), selection: $loanID) {
                            Text(settings.tr("Выберите заём")).tag("")
                            ForEach(openLoans) { l in
                                Text(l.title + " · " + settings.money(Ledger.outstanding(l, in: book), Ledger.entryCurrency(l, in: book))).tag(l.id)
                            }
                        }
                        .onChange(of: loanID) { _, id in
                            if let l = book.entry(id) { accountID = l.account; amount = Money.editableString(Ledger.outstanding(l, in: book)) }
                        }
                    }
                    Picker(settings.tr("Счёт"), selection: Binding(get: { account?.id ?? "" }, set: { accountID = $0 })) {
                        ForEach(book.accounts) { Text("\($0.name) · \($0.currency.rawValue)").tag($0.id) }
                    }
                    if kind == .transfer {
                        Picker(settings.tr("Куда перевести"), selection: Binding(get: { target?.id ?? "" }, set: { targetID = $0 })) {
                            ForEach(book.accounts.filter { $0.id != account?.id }) { Text("\($0.name) · \($0.currency.rawValue)").tag($0.id) }
                        }
                    }
                }

                Section {
                    HStack {
                        TextField("0,00", text: $amount)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .focused($amountFocused)
                        if kind != .transfer && kind != .repay {
                            Picker("", selection: Binding(get: { currency ?? .EUR }, set: { chosenCurrency = $0 })) {
                                ForEach(Currency.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .labelsHidden()
                            .accessibilityLabel(settings.tr("Валюта операции"))
                        } else {
                            Text(currency?.rawValue ?? "").font(.headline).foregroundStyle(.secondary)
                        }
                    }
                    if kind == .transfer, let account, let target, account.currency != target.currency {
                        LabeledContent(settings.tr("Зачислено ·") + " " + target.currency.rawValue) {
                            TextField("0,00", text: $received).keyboardType(.decimalPad).multilineTextAlignment(.trailing).monospacedDigit()
                        }
                    }
                    DatePicker(settings.tr("Дата и время"), selection: $date, in: ...Date())
                } header: {
                    Text(settings.tr("Сумма ·") + " " + (currency?.rawValue ?? ""))
                } footer: {
                    if kind == .transfer, let account, let target, account.currency != target.currency {
                        Text(settings.tr("Курс сделки определяется по двум введённым суммам."))
                    }
                }

                if foreign, let currency, let account {
                    RateSection(from: currency, to: account.currency, asOf: bookedDay, input: $rate)
                }

                Section {
                    TextField(titlePrompt, text: $title)
                    HStack {
                        TextField(settings.tr("Категория"), text: $category)
                        Menu {
                            ForEach(categories, id: \.self) { c in Button(c) { category = c } }
                        } label: { Image(systemName: "list.bullet.circle") }
                    }
                }

                if isLoanKind {
                    Section {
                        TextField(settings.tr(kind == .borrow ? "Кому я должен" : "Кто мне должен"), text: $counterparty)
                        Picker(settings.tr("Приоритет"), selection: $priority) {
                            ForEach(Priority.allCases) { Text(settings.tr($0.label)).tag($0) }
                        }
                        TextField(settings.tr("Сведения о человеке или организации"), text: $personNote, axis: .vertical)
                        if !isObligation { Toggle(settings.tr("Срок погашения"), isOn: $hasDue) }
                        if hasDue || isObligation {
                            DatePicker(settings.tr("Срок погашения"), selection: $due, displayedComponents: .date)
                        }
                    }
                }

                Section(settings.tr("Комментарий и теги")) {
                    TextField(settings.tr("Комментарий"), text: $note, axis: .vertical)
                    TextField(settings.tr("Теги"), text: $tags)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .fittedSheet(minHeight: 360)
            .navigationTitle(settings.tr(original == nil ? "Новая операция" : "Редактирование операции"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(settings.tr("Отмена"), role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(settings.tr("Сохранить"), action: save).buttonStyle(.glassProminent)
                }
            }
            .alert(settings.tr("Проверьте данные"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(settings.tr(error ?? "")) }
            .onAppear {
                if accountID.isEmpty { accountID = book.accounts.first?.id ?? "" }
                if let loan = loanForPayment, original == nil { amount = Money.editableString(Ledger.outstanding(loan, in: book)) }
                amountFocused = original == nil
            }
        }
    }

    private var titlePrompt: String {
        if isLoanKind { return settings.tr("Название задолженности") }
        return settings.tr(kind == .income || kind == .expense ? "Описание (необязательно)" : "Описание / контрагент")
    }

    private func save() {
        do {
            guard let account else { throw LedgerError("Выберите существующий счёт") }
            let value = try Money.parseMinor(amount)
            var fx = Money.rateOne
            var entry = Entry(
                id: original?.id ?? UUID().uuidString.lowercased(), kind: kind, account: account.id, amount: value,
                title: title.trimmingCharacters(in: .whitespaces),
                category: category.trimmingCharacters(in: .whitespaces).isEmpty ? settings.tr(kind.label) : category.trimmingCharacters(in: .whitespaces),
                date: ISODate.string(date), booked: bookedDay,
                note: note.trimmingCharacters(in: .whitespaces), tags: tags.trimmingCharacters(in: .whitespaces),
                loan: kind == .repay ? loanID : "",
                due: isLoanKind && (hasDue || isObligation) ? Money.localDate(due) : "")
            if foreign, let currency {
                let quote = try rate.quote(asOf: bookedDay)
                fx = quote.rate
                entry.original = value
                entry.currency = currency
                entry.fx = quote.rate
                entry.fxDate = quote.date
                entry.fxSource = quote.source
            }
            entry.amount = Money.applyRate(value, fx)
            if kind == .transfer {
                guard let target else { throw LedgerError("Проверьте счёт зачисления и сумму перевода") }
                entry.target = target.id
                if account.currency == target.currency {
                    entry.received = entry.amount
                } else {
                    entry.received = try Money.parseMinor(received)
                }
            }
            if isObligation { entry.recognition = "obligation" }
            if isLoanKind {
                entry.counterparty = counterparty.trimmingCharacters(in: .whitespaces)
                entry.personNote = personNote.trimmingCharacters(in: .whitespaces)
                entry.priority = priority.rawValue
            }
            try store.save(entry, replacing: original)
            dismiss()
        } catch {
            self.error = (error as? LedgerError)?.key ?? error.localizedDescription
        }
    }
}

/// Ввод курса: значение, дата, источник (ручной ввод или Frankfurter).
struct RateInput: Equatable {
    var rate = ""
    var date = Date()
    var source = "Manual"

    func quote(asOf: String) throws -> RateQuote {
        let value = try Money.parseMinor(rate, decimals: 6)
        let day = Money.localDate(date)
        guard value > 0, value <= Money.maxAmount, day <= asOf else { throw LedgerError("Проверьте курс и дату курса") }
        return RateQuote(rate: value, date: day, source: source)
    }
}

struct RateSection: View {
    @Environment(AppSettings.self) private var settings
    let from: Currency
    let to: Currency
    let asOf: String
    @Binding var input: RateInput
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        Section {
            LabeledContent(settings.tr("Курс")) {
                TextField("1,0000", text: Binding(get: { input.rate }, set: { input.rate = $0; input.source = "Manual" }))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).monospacedDigit()
            }
            DatePicker(settings.tr("Дата курса"), selection: Binding(get: { input.date }, set: { input.date = $0; input.source = "Manual" }),
                       in: ...(AppSettings.dayParser.date(from: asOf) ?? Date()), displayedComponents: .date)
            Button {
                Task { await load() }
            } label: {
                HStack {
                    Label(settings.tr(loading ? "Загрузка…" : "Получить курс"), systemImage: "arrow.down.circle")
                    Spacer()
                    if loading { ProgressView() }
                }
            }
            .disabled(loading)
        } header: {
            Text(settings.tr("Курс") + " · 1 \(from.rawValue) → \(to.rawValue)")
        } footer: {
            VStack(alignment: .leading) {
                Text((input.source == "Manual" ? settings.tr("Ручной ввод") : input.source) + " · " + settings.date(Money.localDate(input.date)))
                if failed { Text(settings.tr("Курс недоступен. Введите курс вручную или подтвердите сохранённый.")).foregroundStyle(Palette.danger) }
            }
        }
        .onAppear {
            if input.rate.isEmpty, let cached = RateService.cached(from: from, to: to), cached.date <= asOf {
                input = RateInput(rate: Money.editableString(cached.rate, decimals: 6), date: AppSettings.dayParser.date(from: cached.date) ?? Date(), source: cached.source)
            }
        }
    }

    private func load() async {
        loading = true
        failed = false
        defer { loading = false }
        do {
            let q = try await RateService.fetch(from: from, to: to, asOf: asOf)
            input = RateInput(rate: Money.editableString(q.rate, decimals: 6), date: AppSettings.dayParser.date(from: q.date) ?? Date(), source: q.source)
        } catch {
            failed = true
        }
    }
}
