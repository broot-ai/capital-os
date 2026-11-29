import SwiftUI
import CapitalCore

/// Все операции: поиск, фильтры по типу и счёту, группировка по датам, удаление свайпом.
struct TransactionsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @State private var query = ""
    @State private var kind: EntryKind?
    @State private var pendingDelete: Entry?
    @State private var error: String?
    /// Сколько операций показано: список догружается кнопкой «Показать ещё», а не целиком.
    @State private var limit = TransactionsView.pageSize
    static let pageSize = 30

    private var filtered: [Entry] {
        store.entries(in: state.space).filter { e in
            !e.isObligation
                && (kind == nil || e.kind == kind)
                && (state.accountFilter.isEmpty || e.account == state.accountFilter || e.target == state.accountFilter)
                && (query.isEmpty || [e.title, e.category, e.note, e.tags].joined(separator: " ").localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        @Bindable var state = state
        let all = filtered.enumerated()
            .sorted { (a, b) in
                let da = Ledger.bookedDate(a.element), db = Ledger.bookedDate(b.element)
                return da != db ? da > db : a.offset < b.offset
            }
            .map(\.element)
        let shown = Array(all.prefix(limit))
        let groups = Dictionary(grouping: shown, by: Ledger.bookedDate).sorted { $0.key > $1.key }
        NavigationStack {
            List {
                if !state.accountFilter.isEmpty, let account = store.book.account(state.accountFilter) {
                    Section {
                        HStack {
                            Label(account.name, systemImage: "line.3.horizontal.decrease.circle.fill").foregroundStyle(Palette.accent)
                            Spacer()
                            Button(settings.tr("Все счета")) { state.accountFilter = "" }.buttonStyle(.glass)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                if groups.isEmpty {
                    ContentUnavailableView(settings.tr("Операций по выбранным условиям пока нет."), systemImage: "tray")
                        .listRowBackground(Color.clear)
                }
                ForEach(groups, id: \.key) { day, entries in
                    Section(settings.date(day, .long)) {
                        ForEach(entries) { entry in
                            Button { state.sheet = .detail(entry) } label: { EntryRow(entry: entry, showTime: true) }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing) {
                                    Button(settings.tr("Удалить"), systemImage: "trash", role: .destructive) { pendingDelete = entry }
                                    Button(settings.tr("Изменить"), systemImage: "pencil") { state.sheet = .editEntry(entry) }.tint(Palette.accent)
                                }
                        }
                    }
                }
                if all.count > shown.count {
                    Section {
                        Button {
                            withAnimation(.smooth) { limit += Self.pageSize }
                        } label: {
                            VStack(spacing: 4) {
                                Label(settings.tr("Показать ещё"), systemImage: "chevron.down")
                                    .font(.body.weight(.semibold))
                                Text(settings.tr("Показано") + " \(shown.count) / \(all.count)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.glass)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
            }
            .tabBarClearance()
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(settings.tr("Все операции"))
            .searchable(text: $query, prompt: settings.tr("Найти операцию"))
            .onChange(of: query) { limit = Self.pageSize }
            .onChange(of: kind) { limit = Self.pageSize }
            .onChange(of: state.accountFilter) { limit = Self.pageSize }
            .onChange(of: state.space) { limit = Self.pageSize }
            .toolbar {
                MainToolbar()
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(settings.tr("Тип операции"), selection: $kind) {
                            Text(settings.tr("Все типы")).tag(EntryKind?.none)
                            ForEach(EntryKind.allCases) { Text(settings.tr($0.label)).tag(EntryKind?.some($0)) }
                        }
                        Picker(settings.tr("Фильтр по счёту"), selection: $state.accountFilter) {
                            Text(settings.tr("Все счета")).tag("")
                            ForEach(store.accounts(in: state.space)) { Text($0.name).tag($0.id) }
                        }
                    } label: {
                        Image(systemName: kind == nil && state.accountFilter.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                    }
                }
            }
            .confirmationDialog(settings.tr("Удалить операцию?"), isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                Button(settings.tr("Удалить"), role: .destructive) {
                    if let entry = pendingDelete {
                        do { try store.delete(entry) } catch { self.error = (error as? LedgerError)?.key ?? error.localizedDescription }
                    }
                    pendingDelete = nil
                }
            } message: {
                Text(settings.tr("Остатки по счетам пересчитаются."))
            }
            .alert(settings.tr("Не удалось выполнить действие"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(settings.tr(error ?? "")) }
        }
    }
}

struct EntryRow: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    let entry: Entry
    var showTime = false

    var body: some View {
        let book = store.book
        let symbol = entry.kind == .transfer ? "arrow.left.arrow.right"
            : (entry.category == "Продукты" || entry.category == "Groceries") ? "basket"
            : entry.kind == .income ? "arrow.down.left"
            : entry.kind.isLoan || entry.kind == .repay ? "hand.raised.fingers.spread" : "receipt"
        let color = entry.kind == .income ? Palette.income : entry.kind == .transfer ? Palette.accent : Palette.expense
        let signed = Ledger.signedAmount(entry, in: book)
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(Ledger.title(entry)).font(.body.weight(.medium)).lineLimit(1)
                Text(subtitle(book)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                AmountText(text: (entry.kind == .transfer ? "" : signed > 0 ? "+" : "−")
                           + settings.money(entry.original ?? entry.amount, Ledger.entryCurrency(entry, in: book)),
                           color: entry.kind == .income ? Palette.income : .primary)
                Text(trailingCaption).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .contentShape(.rect)
    }

    private func subtitle(_ book: Book) -> String {
        var parts: [String] = []
        if !entry.title.trimmingCharacters(in: .whitespaces).isEmpty && !entry.category.isEmpty { parts.append(entry.category) }
        parts.append(book.account(entry.account)?.name ?? "")
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Время (в списке по дням) или дата — под суммой, чтобы не обрезалось.
    private var trailingCaption: String {
        if showTime, let d = ISODate.parse(entry.date) { return d.formatted(.dateTime.hour().minute().locale(settings.locale)) }
        return settings.dayMonth(Ledger.bookedDate(entry))
    }
}

/// Карточка операции: все поля, история погашений для займа, изменить/удалить/внести платёж.
struct EntryDetailView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let entry: Entry
    @State private var confirmDelete = false
    @State private var error: String?

    var body: some View {
        let book = store.book
        let current = book.entry(entry.id) ?? entry
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(settings.tr(current.kind.label)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        AmountText(text: settings.money(current.original ?? current.amount, Ledger.entryCurrency(current, in: book)),
                                   font: .system(size: 34, weight: .bold, design: .rounded))
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    ForEach(facts(current, book), id: \.0) { label, value in
                        LabeledContent(settings.tr(label)) { Text(value).multilineTextAlignment(.trailing) }
                    }
                }
                if current.kind.isLoan {
                    Section(settings.tr("История погашений")) {
                        ForEach(book.entries.filter { $0.loan == current.id }) { payment in
                            LabeledContent(settings.dayMonth(Ledger.bookedDate(payment))) {
                                AmountText(text: settings.money(payment.original ?? payment.amount, Ledger.entryCurrency(payment, in: book)))
                            }
                        }
                        LabeledContent(settings.tr("Остаток")) {
                            AmountText(text: settings.money(Ledger.outstanding(current, in: book), Ledger.entryCurrency(current, in: book)))
                        }
                        if Ledger.outstanding(current, in: book) > 0 {
                            Button {
                                state.sheet = .newEntry(kind: .repay, loan: current, obligation: false)
                            } label: { Label(settings.tr("Внести платёж"), systemImage: "plus.circle") }
                        }
                    }
                }
                Section {
                    Button { state.sheet = .editEntry(current) } label: { Label(settings.tr("Изменить"), systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label(settings.tr("Удалить"), systemImage: "trash") }
                }
            }
            .fittedSheet()
            .navigationTitle(Ledger.title(current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(settings.tr("Закрыть")) { dismiss() } } }
            .confirmationDialog(settings.tr("Удалить операцию?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(settings.tr("Удалить"), role: .destructive) {
                    do { try store.delete(current); dismiss() } catch { self.error = (error as? LedgerError)?.key ?? error.localizedDescription }
                }
            } message: { Text("«" + Ledger.title(current) + settings.tr("» будет удалена. Остатки по счетам пересчитаются.")) }
            .alert(settings.tr("Не удалось выполнить действие"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(settings.tr(error ?? "")) }
        }
    }

    private func facts(_ e: Entry, _ book: Book) -> [(String, String)] {
        var rows: [(String, String)] = []
        func add(_ label: String, _ value: String?) { if let value, !value.isEmpty { rows.append((label, value)) } }
        add(e.kind == .borrow ? "Кому я должен" : "Кто мне должен", e.counterparty)
        add("Сведения о человеке или организации", e.personNote)
        add("Приоритет", e.priority.flatMap(Priority.init(rawValue:)).map { settings.tr($0.label) })
        if let fx = e.fx {
            add("Сумма по счёту", settings.money(e.amount, book.account(e.account)?.currency))
            if !settings.maskAmounts {
                let rate = (Double(fx) / 1_000_000).formatted(.number.precision(.fractionLength(0...6)).locale(settings.locale))
                add("Курс операции", rate + " · " + (e.fxSource == "Manual" ? settings.tr("Ручной ввод") : e.fxSource ?? "") + " · " + settings.date(e.fxDate ?? ""))
            }
        }
        add("Категория", e.category)
        add("Счёт", book.account(e.account)?.name)
        add("Дата", ISODate.parse(e.date)?.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(settings.locale)))
        if e.kind == .transfer, let target = book.account(e.target) {
            add("Зачисление", settings.money(e.received, target.currency) + " · " + target.name)
            if !settings.maskAmounts {
                let rate = (Double(e.received) / Double(e.amount)).formatted(.number.precision(.fractionLength(0...6)).locale(settings.locale))
                add("Курс сделки", rate + settings.tr(" · ручной, ") + settings.date(Ledger.bookedDate(e)))
            }
        }
        add("Срок", e.due.isEmpty ? nil : settings.date(e.due))
        add("Комментарий", e.note)
        add("Теги", e.tags)
        return rows
    }
}
