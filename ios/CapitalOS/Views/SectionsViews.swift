import SwiftUI
import CapitalCore

/// Аналитика: капитал, доходы/расходы по месяцам, норма накоплений, расходы по категориям.
struct AnalyticsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state

    var body: some View {
        let summary = Ledger.summarize(store.book, space: state.space)
        let month = String(Money.localDate().prefix(7))
        var byCategory: [String: Int] = [:]
        for e in store.entries(in: state.space) where e.kind == .expense && Ledger.bookedDate(e).hasPrefix(month) {
            byCategory[e.category, default: 0] += Money.applyRate(e.amount, store.book.account(e.account)?.rate ?? Money.rateOne)
        }
        let categories = byCategory.sorted { $0.value > $1.value }

        return NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    NetWorthCard()
                    IncomeExpenseCard()
                    GlassCard {
                        SectionTitle(title: settings.tr("За текущий месяц"))
                        HStack {
                            Text(settings.tr("Норма накоплений"))
                            Spacer()
                            AmountText(text: settings.maskAmounts ? "•••" : summary.savings.map {
                                $0.formatted(.number.precision(.fractionLength(0...1)).locale(settings.locale)) + "%"
                            } ?? "—", font: .title2.weight(.bold), color: Palette.teal)
                        }
                        Text(settings.tr("(Доходы − расходы) / доходы × 100%")).font(.caption).foregroundStyle(.secondary)
                    }
                    GlassCard {
                        SectionTitle(title: settings.tr("Расходы по категориям"))
                        if categories.isEmpty { EmptyHint(text: settings.tr("Расходов в этом месяце пока нет.")) }
                        ForEach(Array(categories.enumerated()), id: \.element.key) { i, item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(item.key.isEmpty ? settings.tr("Без категории") : item.key)
                                    Spacer()
                                    AmountText(text: settings.money(item.value))
                                }
                                GeometryReader { geo in
                                    Capsule().fill(.quaternary)
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(Palette.chart[i % 4])
                                                .frame(width: geo.size.width * CGFloat(item.value) / CGFloat(max(summary.expense, 1)))
                                        }
                                }
                                .frame(height: 6)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarClearance()
            .background(AppBackground())
            .navigationTitle(settings.tr("Аналитика"))
            .toolbar { MainToolbar() }
        }
    }
}

/// Долги и займы: итоги, фильтры, группы (просроченные, предстоящие, без срока, погашенные).
struct DebtsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @State private var kind: EntryKind?
    @State private var status: Ledger.DebtStatus?

    var body: some View {
        let book = store.book
        let loans = store.entries(in: state.space).filter { $0.kind.isLoan }
        let total: (EntryKind) -> Int = { k in loans.filter { $0.kind == k }.reduce(0) { $0 + Ledger.outstandingBase($1, in: book) } }
        let iOwe = total(.borrow), owedToMe = total(.lend)
        let today = Money.localDate()
        let filtered = loans
            .filter { (kind == nil || $0.kind == kind) && (status == nil || Ledger.debtStatus($0, in: book) == status) }
            .sorted { ($0.due.isEmpty ? "9999" : $0.due) < ($1.due.isEmpty ? "9999" : $1.due) }
        let groups: [(String, [Entry])] = [
            ("Просроченные задолженности", filtered.filter { Ledger.debtStatus($0, in: book) == .overdue }),
            ("Предстоящие платежи", filtered.filter { !$0.due.isEmpty && $0.due >= today && Ledger.outstanding($0, in: book) > 0 }),
            ("Без срока", filtered.filter { $0.due.isEmpty && Ledger.outstanding($0, in: book) > 0 }),
            ("Погашенные задолженности", filtered.filter { Ledger.outstanding($0, in: book) == 0 }),
        ]

        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            debtTotal("Я должен", iOwe, Palette.danger)
                            debtTotal("Мне должны", owedToMe, Palette.income)
                        }
                    }
                    GlassCard(tint: owedToMe - iOwe >= 0 ? Palette.teal : Palette.danger) {
                        HStack {
                            Text(settings.tr("Чистая долговая позиция")).font(.subheadline.weight(.medium))
                            Spacer()
                            AmountText(text: settings.money(owedToMe - iOwe), font: .title3.weight(.bold))
                        }
                    }
                    HStack {
                        Picker(settings.tr("Тип"), selection: $kind) {
                            Text(settings.tr("Все типы")).tag(EntryKind?.none)
                            Text(settings.tr("Я должен")).tag(EntryKind?.some(.borrow))
                            Text(settings.tr("Мне должны")).tag(EntryKind?.some(.lend))
                        }
                        Picker(settings.tr("Статус"), selection: $status) {
                            Text(settings.tr("Все")).tag(Ledger.DebtStatus?.none)
                            ForEach(Ledger.DebtStatus.allCases, id: \.self) { Text(settings.tr($0.rawValue)).tag(Ledger.DebtStatus?.some($0)) }
                        }
                    }
                    .pickerStyle(.menu)
                    .buttonStyle(.glass)

                    ForEach(groups, id: \.0) { title, list in
                        if !list.isEmpty {
                            GlassCard {
                                SectionTitle(title: settings.tr(title), trailing: "\(list.count)")
                                ForEach(list) { loan in DebtRow(loan: loan) }
                            }
                        }
                    }
                    if filtered.isEmpty {
                        ContentUnavailableView(settings.tr("Нет подходящих задолженностей"), systemImage: "checkmark.seal")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarClearance()
            .background(AppBackground())
            .navigationTitle(settings.tr("Долги и займы"))
            .toolbar {
                MainToolbar()
                ToolbarItem(placement: .topBarTrailing) {
                    Button { state.addEntry(.borrow, obligation: true, hasAccounts: !book.accounts.isEmpty) } label: {
                        Label(settings.tr("Новый долг"), systemImage: "plus")
                    }
                }
            }
        }
    }

    private func debtTotal(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(settings.tr(title)).font(.subheadline).foregroundStyle(.secondary)
            AmountText(text: settings.money(value), font: .title3.weight(.bold), color: color)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lightSurface(radius: 22)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

struct DebtRow: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    let loan: Entry

    var body: some View {
        let book = store.book
        let status = Ledger.debtStatus(loan, in: book)
        let left = Ledger.outstanding(loan, in: book)
        let statusColor: Color = switch status {
        case .overdue: Palette.danger
        case .repaid: Palette.income
        case .partial: Palette.gold
        case .active: Palette.blue
        }
        HStack(spacing: 10) {
            Button { state.sheet = .detail(loan) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Ledger.title(loan)).font(.body.weight(.medium)).lineLimit(1)
                    Text([settings.tr(loan.kind == .borrow ? "Я должен" : "Мне должны"), loan.counterparty ?? "",
                          loan.due.isEmpty ? settings.tr("Без срока") : settings.date(loan.due)]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Text(settings.tr(status.rawValue))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .foregroundStyle(statusColor)
                        .background(statusColor.opacity(0.15), in: .capsule)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            AmountText(text: settings.money(left, Ledger.entryCurrency(loan, in: book)))
            if left > 0 {
                Button { state.addEntry(.repay, loan: loan, hasAccounts: true) } label: { Image(systemName: "plus") }
                    .buttonStyle(.glass)
                    .accessibilityLabel(settings.tr("Внести платёж"))
            }
        }
    }
}

/// Счета и остатки.
struct AccountsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state

    var body: some View {
        let accounts = store.accounts(in: state.space)
        let balances = Ledger.balances(store.book)
        List {
            if accounts.isEmpty { ContentUnavailableView(settings.tr("Добавьте первый счёт."), systemImage: "wallet.bifold") }
            ForEach(store.spaces.filter { state.space.isEmpty || $0 == state.space }, id: \.self) { space in
                Section(space) {
                    ForEach(Array(store.book.accounts.enumerated()).filter { $0.element.space == space }, id: \.element.id) { i, account in
                        Button { state.showAccount(account.id) } label: {
                            AccountRow(account: account, balance: balances[account.id] ?? 0, index: i)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .tabBarClearance()
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(settings.tr("Счета и остатки"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { state.sheet = .newAccount } label: { Label(settings.tr("Новый счёт"), systemImage: "plus") }
            }
        }
    }
}

/// Новый счёт. Валюта и учётный курс фиксируются при создании (как в веб-версии).
struct AccountFormView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var space = ""
    @State private var type = "Банк"
    @State private var currency: Currency = .EUR
    @State private var opening = "0"
    @State private var date = Date()
    @State private var rate = RateInput()
    @State private var error: String?

    static let types = ["Банк", "Кошелёк", "Накопления", "Инвестиции", "Кредитная карта"]

    var body: some View {
        let spaces = Array(Set(["Личные", "Бизнес", "Семья", "Инвестиции"].map(settings.tr) + store.spaces)).sorted()
        NavigationStack {
            Form {
                Section {
                    TextField(settings.tr("Например, основной счёт"), text: $name)
                    HStack {
                        TextField(settings.tr("Пространство"), text: $space)
                        Menu {
                            ForEach(spaces, id: \.self) { s in Button(s) { space = s } }
                        } label: { Image(systemName: "list.bullet.circle") }
                    }
                    Picker(settings.tr("Тип"), selection: $type) {
                        ForEach(Self.types, id: \.self) { Text(settings.tr($0)).tag($0) }
                    }
                } header: { Text(settings.tr("Название счёта")) }
                Section {
                    LabeledContent(settings.tr("Начальный остаток")) {
                        TextField("0", text: $opening).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing).monospacedDigit()
                    }
                    Picker(settings.tr("Валюта"), selection: $currency) {
                        ForEach(Currency.allCases) { Text($0.rawValue).tag($0) }
                    }
                    DatePicker(settings.tr("Дата начального остатка"), selection: $date, in: ...Date(), displayedComponents: .date)
                }
                if currency != .EUR {
                    RateSection(from: currency, to: .EUR, asOf: Money.localDate(date), input: $rate)
                }
            }
            .fittedSheet(minHeight: 360)
            .navigationTitle(settings.tr("Новый счёт"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(settings.tr("Отмена"), role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(settings.tr("Сохранить"), action: save).buttonStyle(.glassProminent) }
            }
            .alert(settings.tr("Проверьте данные"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(settings.tr(error ?? "")) }
            .onAppear { if space.isEmpty { space = settings.tr("Личные") } }
        }
    }

    private func save() {
        do {
            let day = Money.localDate(date)
            let quote = currency == .EUR ? nil : try rate.quote(asOf: day)
            let account = Account(name: name.trimmingCharacters(in: .whitespaces), space: space.trimmingCharacters(in: .whitespaces),
                                  type: settings.tr(type), currency: currency, opening: try Money.parseMinor(opening),
                                  rate: quote?.rate ?? Money.rateOne, date: day, rateSource: quote?.source, rateDate: quote?.date)
            try store.save(account)
            dismiss()
        } catch {
            self.error = (error as? LedgerError)?.key ?? error.localizedDescription
        }
    }
}
